#!/usr/bin/env python3
"""Cadeado das áreas: cada agente especializado só mexe no que é dele.

O Claude Code chama este script antes de cada Edit, Write, NotebookEdit, Bash e ferramenta do servidor MCP do projeto
(.claude/settings.json) e manda no stdin o que vai ser feito e por qual agente. Aqui só há dois resultados: silêncio
(segue o fluxo normal de permissões) ou a recusa, com o motivo e o que fazer.

- Conversa principal e agentes que não são do estúdio (`ucs-*`): sem trava.
- Agente do estúdio fora da área dele (Documentation/registry/areas.json): recusa, a não ser com autorização.
- No terminal, o cadeado reconhece o que escreve em arquivo de um jeito evidente (>, tee, sed -i, cp, mv, rm...)
  e os comandos de git que são de quem integra. Não é um cofre: a segunda conferência é `ucs.py areas`, que olha
  o que de fato mudou antes de juntar o trabalho.
- Servidor MCP: a mesma regra, pelo arquivo que a ferramenta diz que vai mudar, também por `ucs.py chamar`. E, dentro de
  uma worktree, ninguém o usa: ele atende a cópia em que a conversa abriu, e leria e escreveria no lugar errado.
- Se o próprio cadeado falhar, deixa passar e avisa: uma falha dele não pode parar o trabalho.
"""

import json
import os
import re
import shlex
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import areas  # noqa: E402
import base  # noqa: E402

COPIA = re.compile(r"^\.claude/worktrees/[^/]+/(.*)$", re.S)
HEREDOC = re.compile(r"<<-?\s*(['\"]?)(\w+)\1([^\n]*)\n.*?^\s*\2\s*$", re.S | re.M)
SEPARADORES = {";", "&&", "||", "|", "&", "(", ")", "|&", "\n"}
# Comandos em que todo argumento (menos opções) é arquivo que muda; em cp e afins, só o último.
MUDAM_TODOS = {"rm", "touch", "truncate", "tee", "shred", "unlink"}
MUDAM_O_ULTIMO = {"cp", "install", "ln", "rsync"}
SO_QUEM_INTEGRA = {"push", "merge", "rebase", "reset", "clean", "stash", "cherry-pick", "revert", "switch", "tag"}
SERVIDOR = "mcp__ucs__"      # como o Claude Code chama as ferramentas do servidor `ucs` do .mcp.json


def projeto(caminho, pasta):
    """O caminho dentro do projeto, na cópia principal ou numa worktree; None se for de fora dele."""
    caminho = caminho.replace("\\", "/") if os.name == "nt" else caminho
    if not os.path.isabs(caminho):
        caminho = os.path.join(pasta, caminho)
    caminho = os.path.normpath(caminho)
    raiz = os.environ.get("CLAUDE_PROJECT_DIR") or str(base.RAIZ)
    for r in {os.path.normpath(raiz), os.path.realpath(raiz), str(base.RAIZ)}:
        if caminho == r:
            return ""
        if caminho.startswith(r + os.sep):
            dentro = caminho[len(r) + 1:].replace(os.sep, "/")
            copia = COPIA.match(dentro)
            return copia.group(1) if copia else dentro
    # worktree em outro lugar do disco: sobe até achar o registro
    acima = caminho
    while True:
        pai = os.path.dirname(acima)
        if pai == acima:
            return None
        acima = pai
        if os.path.isfile(os.path.join(acima, base.AREAS)):
            return os.path.relpath(caminho, acima).replace(os.sep, "/")


def raiz_do_git(pasta):
    """A pasta de cima que tem o `.git`; vazio fora de um repositório."""
    acima = os.path.normpath(pasta)
    while not os.path.exists(os.path.join(acima, ".git")):
        pai = os.path.dirname(acima)
        if pai == acima:
            return ""
        acima = pai
    return acima


def numa_copia(pasta):
    """Está numa worktree, onde o agente trabalha isolado e grava os próprios commits?"""
    raiz = raiz_do_git(pasta)
    return bool(raiz) and os.path.isfile(os.path.join(raiz, ".git"))


def noutra_copia(pasta):
    """Está numa cópia do projeto que não é esta, a que o servidor MCP atende?"""
    raiz = raiz_do_git(pasta)
    return bool(raiz) and os.path.isfile(os.path.join(raiz, base.AREAS)) and os.path.realpath(raiz) != os.path.realpath(base.RAIZ)


def comandos(texto):
    """Os comandos simples de uma linha de shell: [(argumentos, [arquivos que recebem saída])]."""
    texto = HEREDOC.sub(lambda m: m.group(3) + "\n", texto)
    leitor = shlex.shlex(texto.replace("\\\n", " ").replace("\n", " ; "), posix=True, punctuation_chars=True)
    leitor.whitespace_split = True
    leitor.commenters = ""
    argumentos, saidas, prontos = [], [], []
    espera = False
    for parte in leitor:
        if parte in SEPARADORES or (parte and set(parte) <= set(";&|()") and parte not in (">&", "&>")):
            prontos.append((argumentos, saidas))
            argumentos, saidas, espera = [], [], False
        elif espera:
            if not parte.isdigit() and parte != "-":
                saidas.append(parte)
            espera = False
        elif parte and set(parte) <= set("<>&|") and ">" in parte:
            if argumentos and argumentos[-1].isdigit():      # o 2 de `2>`
                argumentos.pop()
            espera = True
        elif parte and set(parte) <= set("<"):
            espera = False
        else:
            argumentos.append(parte)
    prontos.append((argumentos, saidas))
    return [(a, s) for a, s in prontos if a or s]


def _sem_envelope(argumentos):
    """Tira o que vem antes do comando de verdade: VAR=valor, sudo, timeout 60, env, nohup, time."""
    a = list(argumentos)
    while a:
        if re.match(r"^\w+=", a[0]) or a[0] in ("sudo", "nohup", "time", "env", "command", "exec", "nice"):
            a.pop(0)
        elif a[0] == "timeout":
            a.pop(0)
            while a and (a[0].startswith("-") or re.match(r"^\d+(\.\d+)?[smhd]?$", a[0])):
                a.pop(0)
        else:
            break
    return a


def escritos(texto, pasta):
    """Arquivos que um comando de terminal escreve de um jeito evidente, com a pasta em que cada um está."""
    achados = []
    for argumentos, saidas in comandos(texto):
        achados += [(s, pasta) for s in saidas]
        a = _sem_envelope(argumentos)
        if not a:
            continue
        nome, resto = os.path.basename(a[0]), a[1:]
        soltos = [r for r in resto if not r.startswith("-")]
        if nome == "cd":
            if soltos and "$" not in soltos[0]:
                pasta = os.path.normpath(os.path.join(pasta, os.path.expanduser(soltos[0])))
        elif nome == "sed" and any(r == "--in-place" or re.match(r"^-[a-zA-Z]*i", r) for r in resto):
            tem_roteiro = any(r in ("-e", "-f") or r.startswith("--expression") for r in resto)
            achados += [(s, pasta) for s in soltos[0 if tem_roteiro else 1:]]
        elif nome == "perl" and any(re.match(r"^-[a-zA-Z]*i", r) for r in resto):
            achados += [(s, pasta) for s in soltos[1:]]
        elif nome in MUDAM_TODOS:
            achados += [(s, pasta) for s in soltos]
        elif nome == "mv" or (nome == "git" and resto[:1] in (["mv"], ["rm"])):
            achados += [(s, pasta) for s in soltos[1 if nome == "git" else 0:]]
        elif nome in MUDAM_O_ULTIMO and len(soltos) > 1:
            achados.append((soltos[-1], pasta))
        elif nome == "git" and resto[:1] in (["checkout"], ["restore"]) and "--" in resto:
            achados += [(s, pasta) for s in resto[resto.index("--") + 1:]]
        elif nome == "dd":
            achados += [(s[3:], pasta) for s in resto if s.startswith("of=")]
    return [(c, p) for c, p in achados if c and "$" not in c and "`" not in c and not c.startswith("/dev/")]


def terminal(agente, texto, pasta):
    """Motivo da recusa de um comando, ou None."""
    copia = numa_copia(pasta)
    for argumentos, _ in comandos(texto):
        a = _sem_envelope(argumentos)
        if not a:
            continue
        nome, resto = os.path.basename(a[0]), a[1:]
        if nome == "git":
            soltos = [r for r in resto if not r.startswith("-")]
            verbo = soltos[0] if soltos else ""
            if resto[:1] == ["-C"]:
                verbo = soltos[1] if len(soltos) > 1 else ""
            if agente != areas.DIRETOR and verbo in SO_QUEM_INTEGRA:
                return (f"`git {verbo}` é de quem integra o trabalho (a conversa principal ou o UCS Director). "
                        "Entregue o que fez no relatório final, com a lista de arquivos.")
            if agente != areas.DIRETOR and verbo == "commit" and not copia:
                return ("Nesta pasta quem grava commits é quem integra. Deixe as mudanças no lugar e diga no relatório "
                        "que arquivos mudou. (Numa worktree, com `isolation: worktree`, o commit é seu.)")
        if agente != areas.DIRETOR and any(r.endswith("ucs.py") for r in a) and {"autorizar", "revogar"} & set(a):
            return "Autorização é decisão do UCS Director ou da conversa principal. Peça no relatório: arquivo e motivo."
        if "chamar" in a[:-1] and any(r.endswith("ucs.py") for r in a):
            onde = a.index("chamar") + 1
            motivo = pelo_servidor(agente, a[onde], dict(p.partition("=")[::2] for p in a[onde + 1:]))
            if motivo:
                return motivo
    return None


def pelo_servidor(agente, ferramenta, dados):
    """Motivo da recusa de uma ferramenta do servidor MCP, ou None: vale o dono do arquivo que ela vai mudar."""
    import servicos      # só aqui: o cadeado corre antes de todo comando, e este módulo puxa quase todos os outros
    f = servicos.TODAS.get(ferramenta)
    return recusa(agente, f.muda(dados)) if f and f.muda else None


def recusa(agente, caminho):
    """Motivo da recusa de um arquivo do projeto, ou None se o agente pode mexer nele."""
    if not caminho or caminho.startswith(".git/"):
        return None
    mapa = areas.atuais()
    if caminho == areas.AUTORIZACOES:
        return "As autorizações só mudam por `python3 tools/studio/ucs.py autorizar` ou `revogar`."
    if mapa.pode(agente, caminho) or areas.autorizado(agente, caminho):
        return None
    dono = mapa.dono(caminho)
    if agente == areas.DIRETOR:
        return (f"{caminho} é da área de {dono}. Passe a tarefa a {dono} ou, se for o caso de você mesmo mexer, registre o "
                f"motivo: python3 tools/studio/ucs.py autorizar {areas.DIRETOR} {caminho} --motivo \"...\"")
    return (f"{caminho} é da área de {dono}, não de {agente}. Não contorne: termine o que é seu e diga no relatório que "
            f"mudança este arquivo precisa e por quê. O UCS Director passa a {dono} ou autoriza você.")


def decidir(entrada):
    agente = str(entrada.get("agent_type") or "")
    pasta = entrada.get("cwd") or os.getcwd()
    dados = entrada.get("tool_input") or {}
    do_servidor = str(entrada.get("tool_name") or "").partition(SERVIDOR)[2]
    if do_servidor and noutra_copia(pasta):
        return ("o servidor MCP atende a pasta em que a conversa abriu, não esta worktree: leria e escreveria no lugar errado. "
                f"Aqui, a mesma ferramenta pelo terminal: python3 tools/studio/ucs.py chamar {do_servidor} campo=valor")
    if not agente.startswith("ucs-"):
        return None
    if do_servidor:
        return pelo_servidor(agente, do_servidor, dados)
    if entrada.get("tool_name") == "Bash":
        texto = str(dados.get("command") or "")
        motivo = terminal(agente, texto, pasta)
        if motivo:
            return motivo
        for caminho, onde in escritos(texto, pasta):
            motivo = recusa(agente, projeto(caminho, onde))
            if motivo:
                return motivo
        return None
    caminho = dados.get("file_path") or dados.get("notebook_path")
    return recusa(agente, projeto(str(caminho), pasta)) if caminho else None


def main():
    try:
        motivo = decidir(json.load(sys.stdin.buffer))      # em bytes: no Windows, a entrada de texto não seria lida como UTF-8
    except Exception as erro:      # o cadeado nunca para o trabalho por um defeito dele
        print(f"guarda.py: {type(erro).__name__}: {erro} (seguindo sem conferir)", file=sys.stderr)
        return 0
    if motivo:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": "[áreas do UCS] " + motivo}}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
