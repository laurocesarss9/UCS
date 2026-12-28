"""Sistemas, requisitos do GDD, tarefas do roadmap e etapas da bateria: o que o estúdio sabe do projeto."""

import re
from functools import lru_cache

import base
import codigo

ESTADOS = ("pronto", "parcial", "planejado")
ESTADOS_TAREFA = ("feito", "em andamento", "a fazer", "aguarda decisão", "adiado")
ABERTAS = ("em andamento", "a fazer", "aguarda decisão", "adiado")

LINHA = re.compile(r"^\|(.+)\|\s*$")
ID_REQUISITO = re.compile(r"^[A-Z]{2,3}-\d{2}$")
ID_TAREFA = re.compile(r"^(?:F\d+(?:\.\d+[a-z]?)?|[A-Z]{2,3}-\d{2})$")
ETAPA = re.compile(r"^(?:LIMITE=\d+ )?(teste|robo|junto|passo)\s+(\S+)\s+(.*)$", re.M)


@lru_cache(maxsize=None)
def sistemas():
    """{id: sistema}, na ordem do arquivo."""
    lista = base.ler_json(base.SISTEMAS)["sistemas"]
    return {s["id"]: s for s in lista}


@lru_cache(maxsize=None)
def _donos_de_script():
    """{script: [ids]}. O caminho escrito por inteiro vale mais que o curinga."""
    exatos, largos = {}, {}
    for s in sistemas().values():
        for padrao in s.get("codigo", []):
            if base.tem_curinga(padrao):
                for c in codigo.scripts():
                    if base.casa(padrao, c):
                        largos.setdefault(c, []).append(s["id"])
            else:
                exatos.setdefault(padrao, []).append(s["id"])
    return {**largos, **exatos}


def sistemas_de(caminho):
    """Os sistemas a que um arquivo pertence: o do código, ou os que o têm entre os dados e os testes."""
    if caminho.endswith(".uid"):
        caminho = caminho[:-4]
    ids = list(_donos_de_script().get(caminho, []))
    if not ids:
        for s in sistemas().values():
            if any(base.casa(p, caminho) for p in s.get("dados", [])):
                ids.append(s["id"])
    return ids


@lru_cache(maxsize=None)
def dependencias():
    """{sistema: {sistema de que depende: [classes usadas]}}, tirado do código (mais o que está declarado)."""
    mapa = {i: {} for i in sistemas()}
    for caminho, script in codigo.indice().items():
        for dono in _donos_de_script().get(caminho, []):
            for classe in sorted(script.usa):
                for alvo in _donos_de_script().get(codigo.donos_de_classe()[classe], []):
                    if alvo != dono:
                        mapa[dono].setdefault(alvo, set()).add(classe)
    for s in sistemas().values():
        for alvo in s.get("depende", []):
            mapa[s["id"]].setdefault(alvo, set())
    return {i: {a: sorted(c) for a, c in m.items()} for i, m in mapa.items()}


def dependentes(ident):
    """Quem usa este sistema: o que pode quebrar quando ele muda."""
    return {i: m[ident] for i, m in dependencias().items() if ident in m}


# --- Bateria ---
@lru_cache(maxsize=None)
def etapas():
    """{etapa: (tipo, argumentos)} de tests/run_all.sh, na ordem em que rodam."""
    return {nome: (tipo, resto.strip()) for tipo, nome, resto in ETAPA.findall(base.ler(base.BATERIA))}


def etapas_de(caminho):
    """Etapas ligadas a um arquivo: as dos sistemas dele ou, num arquivo de teste, as que o rodam."""
    nomes = []
    achado = re.match(r"tests/(\w+?)_test\.", caminho)
    if achado:
        nomes = [n for n, (tipo, resto) in etapas().items() if tipo == "teste" and resto.split()[:1] == [achado.group(1)]]
    for ident in sistemas_de(caminho):
        nomes += sistemas()[ident].get("testes", [])
    return [n for n in etapas() if n in set(nomes)]


# --- Tabelas dos documentos ---
def linhas_de_tabela(texto):
    """[(número da linha, [células])] de todas as tabelas em Markdown."""
    fora = []
    for numero, linha in enumerate(texto.split("\n"), 1):
        achado = LINHA.match(linha)
        if achado:
            celulas = [c.strip().replace("\\|", "|") for c in re.split(r"(?<!\\)\|", achado.group(1))]
            fora.append((numero, celulas))
    return fora


def lista(celula):
    """`a`, `b` → ["a", "b"]; um traço quer dizer nenhum."""
    return [p.strip().strip("`") for p in celula.split(",") if p.strip().strip("`") not in ("", "—", "-")]


@lru_cache(maxsize=None)
def requisitos():
    """{ID: {texto, sistemas, estado, falta, linha}} da tabela do GDD."""
    fora = {}
    if base.GDD not in base.arquivos():
        return fora
    for numero, c in linhas_de_tabela(base.ler(base.GDD)):
        if ID_REQUISITO.match(c[0].strip("`")) and len(c) >= 5:
            fora.setdefault(c[0].strip("`"), []).append(
                {"id": c[0].strip("`"), "texto": c[1], "sistemas": lista(c[2]), "estado": c[3], "falta": c[4], "linha": numero})
    return fora


COLUNAS_TAREFA = ("id", "tarefa", "estado", "depende", "sistemas", "requisitos", "responsavel")


@lru_cache(maxsize=None)
def tarefas():
    """[{id, tarefa, estado, depende, sistemas, requisitos, responsavel, linha}] na ordem de prioridade."""
    fora = []
    if base.ROADMAP not in base.arquivos():
        return fora
    for numero, c in linhas_de_tabela(base.ler(base.ROADMAP)):
        if len(c) == len(COLUNAS_TAREFA) and ID_TAREFA.match(c[0].strip("`")):
            t = dict(zip(COLUNAS_TAREFA, c))
            t["id"] = t["id"].strip("`")
            for k in ("depende", "sistemas", "requisitos", "responsavel"):
                t[k] = lista(t[k])
            t["linha"] = numero
            fora.append(t)
    return fora


def versao():
    """Como o jogo se identifica hoje."""
    return next((l.split('"')[1] for l in base.ler("project.godot").split("\n") if l.startswith("config/version")), "?")


def fases():
    """[[fase, versão, situação]] da tabela "Onde estamos" do roadmap."""
    return [c for _, c in linhas_de_tabela(secao(base.ler(base.ROADMAP), "1.")) if re.match(r"\d+\. ", c[0])]


def tarefa(ident):
    for t in tarefas():
        if t["id"].lower() == ident.lower():
            return t
    return None


def bloqueios(t):
    """As dependências desta tarefa que ainda não estão feitas."""
    feitas = {x["id"] for x in tarefas() if x["estado"] == "feito"}
    return [d for d in t["depende"] if d not in feitas]


def proximas():
    """Tarefas que podem começar agora: as em andamento e as livres de dependência, na ordem do roadmap."""
    abertas = [t for t in tarefas() if t["estado"] in ("em andamento", "a fazer") and not bloqueios(t)]
    return sorted(abertas, key=lambda t: t["estado"] != "em andamento")


def secao(texto, comeco):
    """A seção de um documento cujo título começa com `comeco` (até o próximo título do mesmo nível)."""
    linhas = texto.split("\n")
    for i, linha in enumerate(linhas):
        achado = re.match(r"^(#+) (.*)$", linha)
        if achado and achado.group(2).startswith(comeco):
            nivel = len(achado.group(1))
            fim = i + 1
            while fim < len(linhas) and not re.match(r"^#{1,%d} " % nivel, linhas[fim]):
                fim += 1
            return "\n".join(linhas[i:fim]).strip()
    return ""
