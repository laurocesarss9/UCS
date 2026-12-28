"""Servidores MCP: quais estão ligados numa pasta, em que estado, e o que o Claude Code faz com cada um sem perguntar.

Quem sabe do estado é o próprio Claude Code (`claude mcp list`): aqui a resposta dele vira português, com o que fazer em
seguida. As permissões saem dos arquivos de configuração dele. Só se lê: nada é ligado, aprovado nem mudado.
No fim, a conferência dos arquivos que vão no Git: nenhuma senha escrita, versão fixa, nada exposto na rede.
"""

import json
import os
import re
import shutil
import subprocess
from fnmatch import fnmatchcase
from pathlib import Path

import base
import ferramentas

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
A_PEDIDO = ".claude/mcp"              # um arquivo por conector que não fica ligado: entra com `claude --mcp-config <arquivo>`
REGRAS = ".claude/settings.json"
DO_PROJETO = "ucs"                    # o único que o `.mcp.json` da raiz liga em toda conversa
SEGREDO = re.compile(r"key|token|secret|senha|password|authorization|credential", re.I)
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


# --- Os arquivos que vão no Git ---
def arquivos():
    """Os que declaram servidores: o da raiz, os que se ligam a pedido e os dos projetos de partida das engines."""
    return [a for a in base.arquivos() if a.rpartition("/")[2] == DECLARADO or (a.startswith(A_PEDIDO + "/") and a.endswith(".json"))]


def _baixado(s):
    """(pacote, versão a que está preso) do que um `npx` ou `uvx` baixa; None se o comando não baixa nada.

    Vindo do Git, só o commit prende: uma etiqueta, como `v1.0.3`, pode passar a apontar para outro código."""
    if Path(str(s.get("command", ""))).stem not in ("npx", "bunx", "uvx", "pipx"):
        return None
    pacote = next((str(a) for a in s.get("args", ()) if not str(a).startswith("-") and a != "run"), "")
    achado = re.search(r"\.git@([0-9a-f]{40})(?:#\S*)?$" if pacote.startswith("git+") else r"\w(?:@|==)(\d+\.\d+[\w.-]*)$", pacote)
    return pacote, achado.group(1) if achado else ""


def problemas(nome, s):
    """O que não pode ir para o Git na declaração de um servidor, em frases curtas."""
    for campo in ("env", "headers"):
        for chave, valor in s.get(campo, {}).items():
            if SEGREDO.search(chave) and not re.fullmatch(r"(\w+ )?\$\{\w+(:-)?\}", str(valor)):
                yield f"{nome}: `{chave}` está escrito no arquivo, que vai no Git: use `${{VARIAVEL}}`"
    argumentos = [str(a) for a in s.get("args", ())]
    for a in argumentos:
        if a.startswith("-") and SEGREDO.search(a):
            yield f"{nome}: `{a.partition('=')[0]}` nos argumentos aparece na lista de processos: passe por `env`, com `${{VARIAVEL}}`"
    baixado = _baixado(s)
    if baixado and not baixado[1]:
        do_git = " (no Git, use o commit)" if baixado[0].startswith("git+") else ""
        yield f"{nome}: `{baixado[0] or 'pacote'}` sem versão fixa{do_git}: baixaria código novo sem ninguém ter lido"
    if "url" in s and not re.match(r"https://|http://(127\.0\.0\.1|localhost)(:\d+)?(/|$)", s["url"]):
        yield f"{nome}: `{s['url']}` não é https nem desta máquina"


def conferir():
    """Para `ucs conferir ferramentas`: cada arquivo limpo, só o servidor do projeto na raiz, e cada conector com a sua ficha."""
    fora = []
    com_arquivo = {f["config"]: f for f in ferramentas.todas().values() if f.get("config")}
    perguntam = _ler(base.RAIZ / REGRAS).get("permissions", {}).get("ask", ())
    for caminho in arquivos():
        servidores = _ler(base.RAIZ / caminho).get("mcpServers", {})
        for nome, s in servidores.items():
            fora += [("erro", caminho, p) for p in problemas(nome, s)]
            if caminho == DECLARADO and nome != DO_PROJETO:
                fora.append(("erro", caminho, f"{nome}: ligado aqui, pesaria em toda conversa: ponha em {A_PEDIDO}/{nome}.json"))
            versao = (_baixado(s) or ("", ""))[1]
            versao = versao[:7] if len(versao) == 40 else versao      # na ficha, um commit vai com as sete primeiras letras
            if caminho in com_arquivo and versao not in com_arquivo[caminho]["versao"]:
                fora.append(("erro", caminho, f"{nome}: liga a versão {versao}, e a ficha em {ferramentas.ARQUIVO} diz {com_arquivo[caminho]['versao']}"))
            for regra in (f"mcp__{nome}__{f}" for f in com_arquivo.get(caminho, {}).get("roda_codigo", ())):
                if regra not in perguntam:
                    fora.append(("erro", REGRAS, f"`{regra}` roda qualquer código na máquina: ponha-a em `ask`"))
        if caminho not in com_arquivo:
            fora.append(("erro", caminho, f"nenhuma ficha de {ferramentas.ARQUIVO} aponta para ele em `config`"))
    for caminho in com_arquivo:
        if not (base.RAIZ / caminho).is_file():
            fora.append(("erro", ferramentas.ARQUIVO, f"{com_arquivo[caminho]['id']}: `{caminho}` não existe"))
    return fora


# --- As tabelas dos documentos ---
def linhas_do_servidor():
    """As ferramentas do servidor do projeto: o que faz cada uma, o que ela muda e se o Claude Code pergunta antes."""
    import servicos      # só aqui: ele puxa quase todos os módulos do estúdio
    regra = {r: acao for acao in reversed(ACOES) for r in _ler(base.RAIZ / REGRAS).get("permissions", {}).get(acao, ())}
    pergunta = {"allow": "não", "ask": "sempre", "deny": "proibida"}
    muda = {True: "nada", False: "o projeto", None: "só `build/`"}
    return [(f"`{n}`", f.descricao, ", ".join(f"`{c}`" for c in f.campos) or "—", muda[True if f.so_le else False if f.muda else None],
             pergunta.get(regra.get(f"mcp__{DO_PROJETO}__{n}"), "sim")) for n, f in servicos.TODAS.items()]


def linhas_dos_conectores():
    """Um conector por linha: para que serve, em que pé está e como entra numa conversa."""
    def entra(f):
        if ferramentas.recusada(f):
            return "não entra"
        if f.get("config") == DECLARADO:
            return "em toda conversa nesta pasta"
        if f.get("config", "").startswith(A_PEDIDO):
            return f"a pedido: `claude --mcp-config {f['config']}`"
        return "na pasta do projeto da engine" if f.get("depende") and f["depende"][0] in ("unreal", "unity") else "a pedido, com o programa aberto"
    return [(f"**{f['nome']}**", f["ganho"], "de fora" if ferramentas.recusada(f) else f["situacao"], entra(f)) for f in ferramentas._do_grupo("mcp")]


def _fontes(enderecos):
    """Os endereços como links curtos: o nome do site e, se ele se repete, também a página."""
    sites = [re.sub(r"^https://(www[.])?", "", u).partition("/")[0] for u in enderecos]
    return ", ".join(f"[{s if sites.count(s) == 1 else s + ': ' + u.rstrip('/').rpartition('/')[2]}]({u})" for s, u in zip(sites, enderecos))


def fichas():
    """Tudo o que o registro sabe de cada conector, uma tabela por conector."""
    texto = []
    for f in ferramentas._do_grupo("mcp"):
        fontes = _fontes(f["fontes"])
        linhas = [("Para quê", f["ganho"]), ("Versão", f["versao"]), ("Origem", f"{f['origem']}. Fontes: {fontes}"), ("Licença e custo", f"{f['licenca']}; {f['custo']}"),
                  ("Precisa de", f["precisa"]), ("O que alcança", f["permissoes"]), ("Como ligar e usar", f["uso"]), ("Limite", f["limite"]),
                  ("Situação", f"**{'de fora' if ferramentas.recusada(f) else f['situacao']}**. {f['prova']}")]
        corpo = "".join(f"| **{t}** | {str(v).replace('|', chr(92) + '|')} |\n" for t, v in linhas)
        texto.append(f"### {f['nome']}\n\n| Ficha | `{f['id']}` |\n|---|---|\n{corpo}")
    return "\n".join(texto)
