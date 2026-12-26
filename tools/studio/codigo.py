"""O código do jogo visto de fora: classes, quem usa quem, trechos repetidos e sinais."""

import re
from functools import lru_cache

import base

AUTOLOADS_SECAO = re.compile(r"^\[autoload\]\n(.*?)(?=^\[|\Z)", re.S | re.M)
CLASSE = re.compile(r"^class_name\s+(\w+)", re.M)
PALAVRA = re.compile(r"\b[A-Z]\w+\b")
FUNCAO = re.compile(r"^(?:static )?func (\w+)", re.M)
SINAL = re.compile(r"^signal (\w+)", re.M)


@lru_cache(maxsize=None)
def scripts():
    """Os scripts do jogo (src/), em ordem."""
    return tuple(a for a in base.arquivos() if a.startswith("src/") and a.endswith(".gd"))


@lru_cache(maxsize=None)
def autoloads():
    """{nome: caminho} dos singletons do project.godot."""
    achado = AUTOLOADS_SECAO.search(base.ler("project.godot"))
    pares = re.findall(r'^(\w+)="\*?res://([^"]+)"', achado.group(1) if achado else "", re.M)
    return dict(pares)


def sem_textos(codigo):
    """O código sem comentários nem conteúdo de textos: sobra só o que o motor executa."""
    fora = []
    for linha in codigo.split("\n"):
        limpa = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', '""', linha)
        fora.append(limpa.split("#", 1)[0].rstrip())
    return "\n".join(fora)


class Script:
    def __init__(self, caminho):
        self.caminho = caminho
        self.texto = base.ler(caminho)
        self.linhas = self.texto.count("\n") + 1
        achado = CLASSE.search(self.texto)
        self.classe = achado.group(1) if achado else ""
        for nome, alvo in autoloads().items():
            if alvo == caminho:
                self.classe = nome
        self.doc = " ".join(self._doc())

    def _doc(self):
        """O comentário `##` do alto do arquivo: a responsabilidade da classe."""
        bloco = []
        for linha in self.texto.split("\n")[:40]:
            if linha.startswith("##"):
                bloco.append(linha[2:].strip())
            elif bloco:
                break
        return [b for b in bloco if b]

    @property
    def usa(self):
        """Nomes de classes e singletons do jogo que aparecem no código."""
        nomes = set(PALAVRA.findall(sem_textos(self.texto)))
        return (nomes & set(donos_de_classe())) - {self.classe}

    @property
    def sinais(self):
        return SINAL.findall(self.texto)


@lru_cache(maxsize=None)
def indice():
    """{caminho: Script} de todo o jogo."""
    return {c: Script(c) for c in scripts()}


@lru_cache(maxsize=None)
def donos_de_classe():
    """{classe ou singleton: caminho}."""
    mapa = dict(autoloads())
    for c in scripts():
        achado = CLASSE.search(base.ler(c))
        if achado:
            mapa[achado.group(1)] = c
    return mapa


def maiores(limite):
    return sorted(((s.linhas, s.caminho) for s in indice().values() if s.linhas > limite), reverse=True)


# --- Trechos repetidos ---
def repetidos(tamanho=9, caminhos=None):
    """Blocos de `tamanho` linhas de código iguais em lugares diferentes: [(linhas, [(arquivo, linha), ...])].

    Compara sem espaços do começo nem comentários; linhas vazias e as que só fecham blocos não contam.
    """
    vistos = {}
    for caminho in caminhos or scripts():
        limpo = []
        for numero, linha in enumerate(sem_textos_mas_com_aspas(base.ler(caminho)), 1):
            if len(linha) > 3:
                limpo.append((numero, linha))
        for i in range(len(limpo) - tamanho + 1):
            chave = "\n".join(l for _, l in limpo[i:i + tamanho])
            vistos.setdefault(chave, []).append((caminho, limpo[i][0], i))
    blocos = []
    usados = set()
    for lugares in vistos.values():
        if len(lugares) < 2:
            continue
        # um bloco maior que `tamanho` aparece em várias janelas seguidas: fica só a primeira
        marcas = {(c, i) for c, _, i in lugares}
        anterior = {(c, i - 1) for c, i in marcas}
        if anterior & usados == anterior:
            usados |= marcas
            continue
        usados |= marcas
        blocos.append([(c, n) for c, n, _ in lugares])
    return sorted(blocos)


def sem_textos_mas_com_aspas(codigo):
    """Linhas de código sem comentário e sem recuo (os textos ficam: textos diferentes, código diferente)."""
    for linha in codigo.split("\n"):
        partes = re.split(r'("(?:\\.|[^"\\])*")', linha)
        limpa = ""
        for i, p in enumerate(partes):
            if i % 2 == 0 and "#" in p:
                limpa += p.split("#", 1)[0]
                break
            limpa += p
        yield limpa.strip()


# --- Sinais do EventBus ---
def sinais_do_barramento():
    """{sinal: (quem emite, quem escuta)}: arquivos de src/, tests/ e tools/."""
    nomes = SINAL.findall(base.ler("src/core/event_bus.gd"))
    mapa = {n: (set(), set()) for n in nomes}
    for caminho in base.arquivos():
        if not caminho.endswith(".gd"):
            continue
        texto = sem_textos(base.ler(caminho))
        for nome, verbo in re.findall(r"EventBus\.(\w+)\.(emit|connect|disconnect)\b", texto):
            if nome in mapa and verbo != "disconnect":
                mapa[nome][0 if verbo == "emit" else 1].add(caminho)
        if caminho == "src/core/event_bus.gd":
            for nome in re.findall(r"\b(\w+)\.emit\(", texto):
                if nome in mapa:
                    mapa[nome][0].add(caminho)
        for nome in re.findall(r"await EventBus\.(\w+)", texto):
            if nome in mapa:
                mapa[nome][1].add(caminho)
    return mapa


# --- Camadas ---
# (quem, o que não pode conhecer, por quê). Vale para nomes de classe usados no código.
CAMADAS = [
    ("src/world/**", "src/ui/**", "o mundo não conhece a interface: avisa pelo EventBus"),
    ("src/world/**", "src/missions/**", "o mundo não conhece as missões"),
    ("src/core/**", "src/{npc,police,combat,traffic,vehicles,ui}/**", "o núcleo não depende de quem o usa"),
    ("src/world/layout/**", "src/world/builders/**", "o layout é dado puro: quem constrói é que o lê"),
    ("src/**", "src/debug/**", "o jogo não depende dos robôs de teste"),
]


def fora_da_camada():
    """[(arquivo, classe usada, arquivo dela, regra)]."""
    achados = []
    for caminho, script in indice().items():
        for quem, proibido, motivo in CAMADAS:
            if not base.casa(quem, caminho) or base.casa(proibido, caminho):
                continue
            for classe in sorted(script.usa):
                alvo = donos_de_classe()[classe]
                if base.casa(proibido, alvo):
                    achados.append((caminho, classe, alvo, motivo))
    return achados
