"""O pacote do UCS, lido e planejado. Aqui não entra nada da Unreal: roda em qualquer Python 3.9 ou mais novo.

Quem escreve o pacote é a base do jogo (`ucs recursos-exportar` e `ucs recursos-mapa`). Medida, posição e giro já vêm nos
eixos e na unidade da Unreal: x para a frente, y para a direita, z para cima, em centímetros, com o giro crescendo para a
direita visto de cima. Por isso aqui não há conta de eixo: se alguma peça sair virada, o defeito está em outro lugar.
"""

import hashlib
import json
import math
import struct
from pathlib import Path

RAIZ = "/Game/UCS"
ESTATICO, ESQUELETO, SO_COLISAO = "unido", ("esqueleto_rigido", "pessoa"), "so_colisao"
VIDRO = "_vidro"
FOLGA = 1.0                 # cm que a caixa pode variar sem ser defeito
FOLGA_RELATIVA = 0.002      # ou 0,2% da medida, o que for maior: um prédio arredonda mais que uma placa


class Erro(Exception):
    """Problema que se explica em uma linha, para quem está importando."""


def ler_glb(arquivo):
    """({malha: {"materiais": [nomes], "colisoes": quantas peças de colisão são dela}}, [materiais do arquivo, na ordem])."""
    cru = Path(arquivo).read_bytes()
    if cru[:4] != b"glTF":
        raise Erro(f"{arquivo} não é um GLB")
    d = json.loads(cru[20:20 + struct.unpack("<I", cru[12:16])[0]])
    nomes = [m["name"] for m in d.get("materials", [])]
    malhas = {}
    for no in d["nodes"]:
        if "mesh" in no and not no["name"].startswith("UCX_"):
            malhas[no["name"]] = {"materiais": [nomes[p["material"]] for p in d["meshes"][no["mesh"]]["primitives"]], "colisoes": 0}
    for no in d["nodes"]:
        dona = no["name"][4:].rpartition("_")[0]
        if no["name"].startswith("UCX_") and dona in malhas:
            malhas[dona]["colisoes"] += 1
    return malhas, nomes


def cor_linear(texto):
    """`#RRGGBB` ou `#RRGGBBAA`, em sRGB, para os quatro números lineares que o material usa."""
    c = [int(texto.lstrip("#")[i:i + 2], 16) / 255.0 for i in range(0, len(texto.lstrip("#")), 2)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c[:3]] + (c[3:] or [1.0])


def cabe(achada, esperada):
    """As duas caixas ([min], [max]) são a mesma? Devolve a maior diferença, em cm, ou None quando cabe na folga."""
    pior = 0.0
    for k in range(3):
        folga = max(FOLGA, (esperada[1][k] - esperada[0][k]) * FOLGA_RELATIVA)
        for a, b in ((achada[0][k], esperada[0][k]), (achada[1][k], esperada[1][k])):
            if abs(a - b) > folga:
                pior = max(pior, abs(a - b))
    return pior or None


def girar(p, graus):
    """Um ponto girado em volta do eixo vertical, no sentido da Unreal (de x para y)."""
    s, c = math.sin(math.radians(graus)), math.cos(math.radians(graus))
    return [p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2]]


class Pacote:
    def __init__(self, pasta):
        self.pasta = Path(pasta)
        self.dados = self._ler("pacote.json", "ucs recursos-exportar todos --engines unreal")
        self.recursos = {r["id"]: r for r in self.dados["recursos"]}
        self.materiais = self.dados["materiais"]
        self.texturas = {t["nome"]: t for t in self.dados["texturas"]}
        self.audio = {s["id"]: s for s in self.dados["audio"]}

    def _ler(self, nome, comando):
        arquivo = self.pasta / nome
        if not arquivo.is_file():
            raise Erro(f"não achei {arquivo}. Na pasta da base do jogo: {comando}")
        d = json.loads(arquivo.read_text(encoding="utf-8"))
        if d.get("engine") != "unreal":
            raise Erro(f"{arquivo} é o pacote da {d.get('engine')}, não o da Unreal")
        return d

    @property
    def mapa(self):
        if not hasattr(self, "_mapa"):
            self._mapa = self._ler("mapa.json", "ucs recursos-mapa --engines unreal")
        return self._mapa

    # --- o que importar ---
    def escolher(self, pedidos):
        """Os recursos pedidos por ID ou por categoria, na ordem do pacote; sem pedido, todos. Gente e movimento dependem do
        esqueleto do `manequim`, que por isso vem antes."""
        if not pedidos:
            certos = list(self.recursos.values())
        else:
            conhecidos = set(self.recursos) | {r["categoria"] for r in self.recursos.values()}
            errados = [p for p in pedidos if p not in conhecidos]
            if errados:
                raise Erro("não há no pacote: " + ", ".join(errados))
            certos = [r for r in self.recursos.values() if r["id"] in pedidos or r["categoria"] in pedidos]
        if any(r["tipo"] in ("pessoa", "movimento") for r in certos):
            manequim = self.recursos.get("manequim")
            if manequim is None:
                raise Erro("o pacote tem gente, mas não tem o `manequim`, de onde sai o esqueleto")
            certos = [manequim] + [r for r in certos if r is not manequim]
        return certos

    def destino(self, recurso):
        return f"{RAIZ}/{recurso['categoria']}"

    def materiais_de(self, recursos):
        return sorted({m for r in recursos for m in r["materiais"].values() if m in self.materiais})

    def texturas_de(self, materiais):
        return sorted({t for m in materiais for t in self.materiais[m]["texturas"].values()})

    def sem_filtro(self):
        """As paletas: cada cor é um quadradinho, e misturar com o vizinho mancha a peça."""
        return {t for m in self.materiais.values() if m["sem_filtro"] for t in m["texturas"].values()}

    def assinatura(self, *arquivos, extra=""):
        """Muda quando o arquivo ou o que se faz com ele muda: é por ela que a segunda importação pula o que está igual."""
        h = hashlib.sha1(extra.encode("utf-8"))
        for a in arquivos:
            h.update((self.pasta / a).read_bytes())
        return h.hexdigest()

    # --- a cidade ---
    def lotes(self, centro=None, raio=0.0):
        """O mapa separado no que se desenha junto e no que precisa ser um ator.

        Devolve {"instancias": {(id, cor): [(pos, giro, escala)]}, "atores": [(id, colocação)], "textos": [...],
        "escondidos": [...]}. Peça com nome próprio (`id`) é ator, para a missão achar, e a que se vê de longe (guindaste, navio)
        também, para não sumir com a célula; carro da história fica escondido.
        """
        fora = {"instancias": {}, "atores": [], "textos": [], "escondidos": []}
        for ident, lista in self.mapa["colocacoes"].items():
            for c in lista:
                if not self.perto(c["pos"], centro, raio):
                    continue
                if c.get("escondido"):
                    fora["escondidos"].append((ident, c))
                    continue
                if "id" in c or self.recursos[ident].get("sempre_carregado"):
                    fora["atores"].append((ident, c))
                else:
                    fora["instancias"].setdefault((ident, c.get("cor", "")), []).append((c["pos"], c["giro"], c.get("escala", 1.0)))
                fora["textos"] += self.textos(self.recursos[ident], c)
        for c in self.celulas(centro, raio):                    # as fachadas: a parede vem na célula, e o nome da loja, daqui
            fora["textos"] += self.textos(self.recursos[c["id"]], {"pos": c["pos"], "giro": 0.0})
        return fora

    def celulas(self, centro=None, raio=0.0):
        meia = self.mapa["celula"] * 0.75       # o canto da célula conta, não só o meio
        return [c for c in self.mapa["celulas"] if c["id"] in self.recursos and self.perto(c["pos"], centro, raio + meia if centro else 0.0)]

    def textos(self, recurso, c):
        """O que está escrito numa peça, já no lugar dela no mapa: o texto da colocação, se ela trouxe um, ou o de fábrica."""
        fora = []
        for l in recurso.get("letreiros", ()):
            escala = c.get("escala", 1.0)
            p = girar([v * escala for v in l["pos"]], c["giro"])
            fora.append({"texto": str(c.get(l.get("campo", ""), l["texto"])).upper(), "cor": l["cor"], "largura": l["largura"] * 100.0 * escala,
                         "altura": l["altura"] * 100.0 * escala, "pos": [a + b for a, b in zip(p, c["pos"])],
                         "giro": math.degrees(math.atan2(l["olha"][1], l["olha"][0])) + c["giro"]})
        return fora

    @staticmethod
    def perto(p, centro, raio):
        return centro is None or math.hypot(p[0] - centro[0], p[1] - centro[1]) <= raio

    @staticmethod
    def do_jogo(x, z):
        """Um ponto dito como na base do jogo (x leste, z sul, em metros), em centímetros da Unreal."""
        return [-100.0 * z, 100.0 * x]
