"""Servidores MCP: quais estão ligados numa pasta, em que estado, e o que o Claude Code faz com cada um sem perguntar.

Quem sabe do estado é o próprio Claude Code (`claude mcp list`): aqui a resposta dele vira português, com o que fazer em
seguida. As permissões saem dos arquivos de configuração dele. Só se lê: nada é ligado, aprovado nem mudado.
"""

import json
import os
import re
import shutil
import subprocess
from fnmatch import fnmatchcase
from pathlib import Path

import base

# (como o Claude Code escreve, o que quer dizer, o que fazer)
ESTADOS = (
    ("Connected", "ligado e respondendo", ""),
    ("Needs authentication", "falta entrar na conta", "claude mcp login {nome}"),
    ("Pending approval", "espera a aprovação de quem usa a máquina", "abra o `claude` nesta pasta e aceite, se confia nele"),
    ("Not checked", "não verificado: a pasta ainda não é de confiança", "abra o `claude` nesta pasta e diga se confia nela"),
    ("Failed to connect", "não respondeu", "o programa está aberto, nesta máquina e na mesma porta?"),
    ("Rejected", "recusado antes", "`claude mcp reset-project-choices` volta a perguntar"),
    ("Disabled", "desligado nesta pasta", "ligue de novo em /mcp"),
    ("Blocked by enterprise", "proibido pela organização", "fale com quem administra a conta"),
    ("Refused by network", "barrado pela rede", "o endereço precisa ser liberado por quem cuida da rede"),
    ("connects on first use", "guardado: liga no primeiro uso", ""),
    ("Not configured", "falta configurar", "claude mcp get {nome}"),
)
DECLARADO = ".mcp.json"
PORTEIRA = "call_tool"                # no servidor da Unreal, tudo o que não é olhar a lista passa por esta ferramenta
ACOES = ("deny", "ask", "allow")      # a ordem em que o Claude Code decide: a primeira regra que casa vale
MODOS = {
    "bypassPermissions": "não pergunta nada",
    "auto": "um classificador decide, sem perguntar",
    "dontAsk": "nega tudo o que perguntaria",
}


class Servidor:
    def __init__(self, nome, endereco="", estado="", fazer=""):
        self.nome, self.endereco, self.estado, self.fazer = nome, endereco, estado, fazer


# --- O estado ---
def ligados(pasta=base.RAIZ):
    """Os servidores que o Claude Code vê naquela pasta. Sem o programa `claude`, só os que a pasta declara."""
    programa = shutil.which("claude")
    if not programa:
        return [Servidor(n, e, "declarado; sem o programa `claude` não dá para saber mais", "dentro de uma sessão, use /mcp")
                for n, e in declarados(pasta).items()]
    try:
        r = subprocess.run([programa, "mcp", "list"], cwd=pasta, capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=90, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError) as erro:
        raise base.Aviso(f"`claude mcp list` não terminou: {erro}") from erro
    return [traduzir(l.strip()) for l in r.stdout.split("\n") if re.match(r"\s*[\w.@:/ -]+?: \S", l)]


def traduzir(linha):
    """Uma linha de `claude mcp list` (`nome: endereço - estado`). Estado que não se conhece sai como veio."""
    nome, resto = linha.split(": ", 1)
    for texto, estado, fazer in ESTADOS:
        onde = resto.rfind(texto)
        if onde > 0:
            motivo = resto[onde + len(texto):].strip(" —") if texto == "Failed to connect" else ""
            return Servidor(nome, re.sub(r"\s+-\s+\W*$", "", resto[:onde]), estado, fazer.format(nome=nome) + (f" ({motivo})" if motivo else ""))
    endereco, _, estado = resto.rpartition(" - ")
    return Servidor(nome, endereco or resto, estado, "")


def declarados(pasta):
    """{nome: endereço ou comando} do `.mcp.json` da pasta."""
    servidores = _ler(Path(pasta) / DECLARADO).get("mcpServers", {})
    return {n: s.get("url") or " ".join([s.get("command", ""), *s.get("args", ())]).strip() for n, s in servidores.items()}


# --- As permissões ---
def configuracoes(pasta):
    """[(de quem é, conteúdo)] dos arquivos de configuração que existem, do que manda mais para o que manda menos."""
    casa = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    organizacao = ("/etc/claude-code", "/Library/Application Support/ClaudeCode", "C:/Program Files/ClaudeCode")
    lugares = [("da organização", Path(p) / "managed-settings.json") for p in organizacao]
    lugares += [("só desta máquina", Path(pasta) / ".claude/settings.local.json"), ("do projeto", Path(pasta) / ".claude/settings.json"),
                ("da pessoa", casa / "settings.json")]
    return [(de, _ler(arquivo)) for de, arquivo in lugares if arquivo.is_file()]


def regras(pasta):
    """[(ação, regra, de quem é o arquivo)] do que fala de MCP. As de todos os arquivos se somam."""
    achadas = [(acao, regra, de) for de, c in configuracoes(pasta) for acao in ACOES
               for regra in c.get("permissions", {}).get(acao, ()) if regra.startswith("mcp__")]
    return sorted(achadas, key=lambda r: ACOES.index(r[0]))


def ignorada(acao, regra):
    """Para permitir, a regra tem de trazer o nome do servidor inteiro e nenhuma condição; fora disso, o Claude Code a pula."""
    servidor = regra.rpartition("__")[0] if regra.count("__") > 1 else regra
    return acao == "allow" and ("(" in regra or "*" in servidor)


def permissao(nome, todas):
    """O que acontece quando o Claude vai usar aquele servidor, em uma frase."""
    alcance = {a: [(r, _alcance(r, nome)) for acao, r, _ in todas if acao == a and not ignorada(a, r)] for a in ACOES}
    inteira = {a: any(quanto == "tudo" for _, quanto in alcance[a]) for a in ACOES}
    parte = {a: [r.split("__", 2)[-1] for r, quanto in alcance[a] if quanto == "parte"] for a in ACOES}
    if inteira["deny"]:
        return "proibido"
    menos = [("proibidas: " + ", ".join(parte["deny"])) if parte["deny"] else ""]
    if inteira["ask"]:
        return "; ".join(["pergunta a cada uso", *filter(None, menos)])
    if inteira["allow"]:
        menos += [("pergunta em: " + ", ".join(parte["ask"])) if parte["ask"] else ""]
        return "; ".join(["LIBERADO INTEIRO, sem perguntar", *filter(None, menos)])
    livres = [f for f in parte["allow"] if not any(fnmatchcase(f, r) for r in parte["deny"] + parte["ask"])]
    menos += [("liberadas: " + ", ".join(livres)) if livres else ""]
    return "; ".join(["pergunta a cada uso", *filter(None, menos)])


def _alcance(regra, nome):
    """Quanto do servidor a regra pega: "tudo", "parte" ou nada. No nome, o que não é letra, número, `-` ou `_` vira `_`."""
    meu = "mcp__" + re.sub(r"[^A-Za-z0-9_-]", "_", nome)
    alvo, condicao = regra.partition("(")[::2]
    if alvo in (meu, meu + "__*"):
        return "parte" if condicao else "tudo"
    if alvo.startswith(meu + "__"):
        return "parte"
    if "*" in alvo and fnmatchcase(meu + "__qualquer", alvo):
        return "parte" if condicao else "tudo"
    return "parte" if "*" in alvo and fnmatchcase(meu, alvo.rpartition("__")[0]) else ""


def avisos(pasta):
    """O que nas configurações muda a pergunta de todos os servidores, ou não faz o que parece."""
    ditos = []
    for de, c in configuracoes(pasta):
        modo = c.get("permissions", {}).get("defaultMode")
        if modo in MODOS and (modo == "dontAsk" or de not in ("do projeto", "só desta máquina")):
            ditos.append(f"modo padrão `{modo}` ({de}): {MODOS[modo]}")
        if c.get("enableAllProjectMcpServers"):
            ditos.append(f"numa pasta de confiança, todo servidor de `{DECLARADO}` entra sem perguntar ({de})")
        for chave, texto in (("enabledMcpjsonServers", "aprovados de antemão, se a pasta for de confiança"), ("disabledMcpjsonServers", "recusados de antemão")):
            if c.get(chave):
                ditos.append(f"{texto} ({de}): " + ", ".join(c[chave]))
    ditos += [f"a regra `{regra}` ({de}) libera quase tudo: pela `{PORTEIRA}` se lê, se apaga e se roda código no editor"
              for acao, regra, de in regras(pasta) if acao == "allow" and regra.endswith("__" + PORTEIRA)]
    ditos += [f"a regra `{regra}` ({de}) não vale para permitir: escreva o servidor inteiro, `mcp__<servidor>__*`, sem parênteses"
              for acao, regra, de in regras(pasta) if ignorada(acao, regra)]
    return ditos


def _ler(arquivo):
    if not arquivo.is_file():
        return {}
    try:
        lido = json.loads(arquivo.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as erro:
        raise base.Aviso(f"{arquivo}: não dá para ler ({erro})") from erro
    return lido if isinstance(lido, dict) else {}
