"""As ferramentas do estúdio: quais há nesta máquina, para que cada uma serve e o que já foi provado com ela.

O registro é Documentation/registry/tools.json, e as tabelas de TOOLS_ECOSYSTEM.md saem dele. Procurar uma ferramenta não
instala nem abre nada: olha o PATH, as pastas comuns de instalação, o ambiente do pipeline e as portas locais dos MCPs.
"""

import glob
import os
import re
import shutil
import socket
import subprocess
from functools import lru_cache
from pathlib import Path

import base

ARQUIVO = "Documentation/registry/tools.json"
CLASSES = {
    "essencial": "sem ela a versão não existe, ou o conteúdo não chega às três engines",
    "recomendada": "vale o custo quando a versão dela começar",
    "opcional": "boa, mas o UCS vive sem ela; entra com um motivo escrito",
    "experimental": "instável, sem uso comprovado ou em conflito com o que existe: só fora do jogo",
}
SITUACOES = {
    "testada": "rodou aqui, com o resultado anotado",
    "preparada": "tudo pronto deste lado; falta o programa, a conta ou o aparelho",
    "avaliada": "só estudada",
}
GRUPOS = {
    "base": "Comuns às três versões",
    "godot": "Godot, o protótipo",
    "unreal": "Unreal Engine, a versão de PC",
    "unity": "Unity, a versão de celular",
    "externa": "Programas e serviços de fora",
    "mcp": "Integrações com o Claude Code",
}
ENGINES = {"godot": "Godot", "unreal": "Unreal", "unity": "Unity"}
USOS = {"sim": "dentro da engine", "arquivo": "pelos arquivos que exporta", "terceiros": "por ligação não oficial"}
ASSUNTOS = {
    "animacao": "andar, correr, gesto, captura de movimento",
    "automacao": "o Claude usando outro programa: o projeto, um editor aberto, uma página",
    "camera": "enquadramento e movimento de câmera",
    "celular": "a versão de Android",
    "cidade": "prédios, ruas e mobiliário em quantidade",
    "cinematica": "cenas gravadas",
    "comandos": "teclado, controle e toque",
    "conferencia": "achar erro num recurso antes da engine",
    "conversao": "levar um recurso de um formato para outro",
    "desempenho": "quadros por segundo e custo de cada coisa",
    "dialogo": "falas e escolhas",
    "efeito": "fumaça, faísca, destruição",
    "ia": "comportamento de pessoas",
    "interface": "telas e botões",
    "jogabilidade": "regras e mecânicas",
    "luz": "sol, noite, clima e lâmpadas",
    "mapa": "bairros, relevo e carregamento por pedaços",
    "material": "como a superfície reage à luz",
    "memoria": "caber no aparelho",
    "missao": "história e objetivos",
    "modelo": "malha 3D",
    "organizacao": "guardar arquivos grandes",
    "pc": "a versão de Windows",
    "personagem": "gente: corpo, rosto e roupa",
    "prototipo": "provar uma ideia depressa",
    "som": "efeitos, música, voz e mistura",
    "terreno": "relevo",
    "textura": "imagens que cobrem o modelo",
    "vegetacao": "árvores, mato e jardim",
    "veiculo": "carros, motos e ônibus",
}
CAMPOS = ("nome", "grupo", "classe", "situacao", "versao", "custo", "licenca", "ganho", "uso", "limite", "prova", "serve_para", "fontes")
CAMPOS_DE_MCP = ("origem", "precisa", "permissoes")      # quem deixa o Claude mexer num programa diz também o que alcança


def ambiente():
    """O ambiente do pipeline (Blender como módulo e validador de glTF): um só por máquina, mesmo com várias cópias do jogo."""
    return base.principal() / "build" / "pipeline"


@lru_cache(maxsize=None)
def todas():
    return {f["id"]: f for f in base.ler_json(ARQUIVO)["ferramentas"]}


def ferramenta(ident):
    if ident not in todas():
        parecidas = [i for i, f in todas().items() if ident.lower() in i or ident.lower() in f["nome"].lower()]
        raise base.Aviso(f"não há ferramenta `{ident}`." + (" Parecidas: " + ", ".join(parecidas) if parecidas else " Todas: " + ", ".join(todas())))
    return todas()[ident]


def recusada(f):
    """Estudada e deixada de fora. A ficha continua, com o motivo em `uso`, para ninguém estudar de novo."""
    return f["uso"].startswith("Não se usa")


def para(assunto, engine=""):
    """As que servem para um assunto: primeiro as essenciais, e entre iguais as já testadas. No fim, as recusadas."""
    if assunto not in ASSUNTOS:
        raise base.Aviso(f"não há assunto `{assunto}`. Assuntos: " + ", ".join(ASSUNTOS))
    if engine and engine not in ENGINES:
        raise base.Aviso(f"não há engine `{engine}`. Use " + ", ".join(ENGINES))
    escolhidas = [f for f in todas().values() if assunto in f["serve_para"] and (not engine or engine in f.get("engines", {}))]
    return sorted(escolhidas, key=lambda f: (recusada(f), list(CLASSES).index(f["classe"]), list(SITUACOES).index(f["situacao"])))


# --- O que há nesta máquina ---
class Achado:
    """`estado`: "sim", "não" ou "" (não há o que procurar: serviço, pacote do projeto, hábito de trabalho)."""

    def __init__(self, estado, onde="", versao=""):
        self.estado, self.onde, self.versao = estado, onde, versao

    def __str__(self):
        if self.estado == "sim":
            return "aqui: " + " ".join(p for p in (self.versao, f"({self.onde})" if self.onde else "") if p)
        return "não está nesta máquina" if self.estado == "não" else self.onde or "nada para procurar"


def achar(f):
    """Procura a ferramenta. Uma parte de outra (Nanite, URP) existe quando a outra existe."""
    pista = f.get("detectar")
    if f.get("parte_de"):
        dona = achar(todas()[f["parte_de"]])
        return Achado(dona.estado, f"vem com {todas()[f['parte_de']]['nome']}")
    if not pista:
        return Achado("", f"liga-se por {f['config']}" if f.get("config") else "")
    if "porta" in pista:
        onde = f"em 127.0.0.1:{pista['porta']}"      # sem resposta não é falta: o programa pode estar só fechado
        return Achado("sim", f"responde {onde}") if _responde(pista["porta"]) else Achado("", f"nada responde {onde}: fechado ou desligado")
    if "ambiente" in pista:
        no_ambiente = _no_ambiente(pista["ambiente"])
        if no_ambiente:
            return Achado("sim", f"no ambiente do pipeline, {base.principal().name}/build/pipeline", no_ambiente)
    candidatos = [os.environ.get(pista.get("variavel", ""), "")] + [shutil.which(c) or "" for c in pista.get("comandos", ())]
    for padrao in pista.get("caminhos", ()):
        candidatos += sorted(glob.glob(os.path.expanduser(padrao)), reverse=True)      # a versão mais nova primeiro
    onde = next((c for c in candidatos if c and Path(c).exists()), "")
    return Achado("sim", onde, _versao(onde, pista.get("versao"))) if onde else Achado("não")


def _versao(programa, opcao):
    if not opcao:
        return ""
    try:
        r = subprocess.run([programa, opcao], capture_output=True, text=True, timeout=30, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return ""
    achado = re.search(r"\d+(?:\.\d+)+[\w.-]*", r.stdout + r.stderr)
    return achado.group(0) if achado else ""


def _no_ambiente(item):
    """A versão de um item do ambiente do pipeline; vazio se não está instalado."""
    if item == "bpy":
        for dados in ambiente().glob("venv/[Ll]ib/**/site-packages/bpy-*.dist-info"):
            return dados.name[4:-10]
        return ""
    pacote = ambiente() / item / "package.json"
    if not pacote.is_file():
        return ""
    achado = re.search(r'"version":\s*"([^"]+)"', pacote.read_text(encoding="utf-8"))
    return achado.group(1) if achado else "?"


def _responde(porta):
    try:
        with socket.create_connection(("127.0.0.1", porta), timeout=0.4):
            return True
    except OSError:
        return False



# --- Conferência ---
def conferir():
    fora, vistos = [], set()
    dados = base.ler_json(ARQUIVO)
    ids = {f.get("id") for f in dados["ferramentas"]}
    for f in dados["ferramentas"]:
        ident = f.get("id", "?")

        def falha(mensagem):
            fora.append(("erro", ARQUIVO, f"{ident}: {mensagem}"))      # noqa: B023
        if ident in vistos:
            falha("ID repetido")
        vistos.add(ident)
        for campo in CAMPOS + (CAMPOS_DE_MCP if f.get("grupo") == "mcp" else ()):
            if not f.get(campo):
                falha(f"falta `{campo}`")
        for campo, lista in (("grupo", GRUPOS), ("classe", CLASSES), ("situacao", SITUACOES)):
            if f.get(campo) not in lista:
                falha(f"{campo} `{f.get(campo)}` não existe (use {', '.join(lista)})")
        for a in f.get("serve_para", ()):
            if a not in ASSUNTOS:
                falha(f"assunto `{a}` não existe")
        for e, uso in f.get("engines", {}).items():
            if e not in ENGINES or uso not in USOS:
                falha(f"engines: `{e}: {uso}` não existe")
        for i in [f.get("parte_de")] * ("parte_de" in f) + f.get("depende", []):
            if i not in ids:
                falha(f"depende de `{i}`, que não está no registro")
        for fonte in f.get("fontes", ()):
            if not fonte.startswith("https://"):
                falha(f"fonte `{fonte}` não é um endereço https")
    if not re.fullmatch(r"\d{4}-\d\d-\d\d", dados.get("conferido_em", "")):
        fora.append(("erro", ARQUIVO, "`conferido_em` precisa ser uma data: preço e versão envelhecem"))
    for a in ASSUNTOS:
        if not any(a in f.get("serve_para", ()) for f in dados["ferramentas"]):
            fora.append(("aviso", ARQUIVO, f"nenhuma ferramenta serve para `{a}`"))
    return fora


# --- As tabelas do documento ---
def linhas_da_matriz(grupo):
    """Compatibilidade, custo e licença: uma linha por ferramenta do grupo."""
    return [(f["nome"], *(f.get("engines", {}).get(e, "—") for e in ENGINES), f["versao"], f["custo"], f["licenca"], f["classe"], f["situacao"])
            for f in _do_grupo(grupo)]


def linhas_de_proveito(grupo):
    return [(f["nome"], f["ganho"], f["limite"], f["prova"]) for f in _do_grupo(grupo)]


def linhas_de_uso(grupo):
    return [(f"**{f['nome']}**", f["uso"]) for f in _do_grupo(grupo)]


def linhas_das_classes():
    ordem = list(GRUPOS)
    return [(f"**{c}** ({len(l)})", d, ", ".join(f["nome"] for f in sorted(l, key=lambda f: ordem.index(f["grupo"]))))
            for c, d in CLASSES.items() for l in [[f for f in todas().values() if f["classe"] == c]]]


def linhas_dos_assuntos():
    """Por assunto, o que `ucs ferramentas --para` recomenda, na ordem, sem as experimentais nem as recusadas."""
    return [(f"`{a}`", d, ", ".join(f["nome"] for f in para(a) if f["classe"] != "experimental" and not recusada(f)) or "—")
            for a, d in ASSUNTOS.items()]


def _do_grupo(grupo):
    if grupo not in GRUPOS:
        raise base.Aviso(f"grupo de ferramentas desconhecido: {grupo}")
    ordem = list(CLASSES)
    return sorted((f for f in todas().values() if f["grupo"] == grupo), key=lambda f: ordem.index(f["classe"]))
