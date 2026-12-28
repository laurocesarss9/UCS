"""Lê GLB e FBX só o bastante para dizer o que uma engine encontraria dentro: malhas, medidas, materiais, colisões, ossos e
duração. Os ensaios da Unreal e da Unity usam isto no lugar do editor. Feito à parte do importador de propósito: se um dos
dois ler errado, o ensaio mostra a diferença."""

import json
import struct
import zlib
from collections import Counter
from pathlib import Path

SEGUNDO_FBX = 46186158000                   # a unidade de tempo do formato


class Malha:
    def __init__(self, nome):
        self.nome, self.materiais, self.pontos, self.triangulos, self.colisoes = nome, [], [], 0, 0
        self.por_material = {}              # material → triângulos (só no FBX)

    @property
    def caixa(self):
        return [[f(p[k] for p in self.pontos) for k in range(3)] for f in (min, max)]


def glb(arquivo):
    """{nome: Malha}, já em centímetros e nos eixos da Unreal: (x, y, z) do glTF vira (x, z, y) × 100."""
    cru = Path(arquivo).read_bytes()
    tamanho = struct.unpack("<I", cru[12:16])[0]
    d, dados = json.loads(cru[20:20 + tamanho]), cru[28 + tamanho:]

    def pontos(indice):
        a = d["accessors"][indice]
        v = d["bufferViews"][a["bufferView"]]
        if a["componentType"] != 5126:
            raise ValueError(f"{arquivo}: posição que não é float")
        inicio, passo = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 12)
        return [struct.unpack_from("<3f", dados, inicio + i * passo) for i in range(a["count"])]

    achadas, colisoes = {}, []
    for no in d["nodes"]:
        if "mesh" not in no:
            continue
        if set(no) & {"rotation", "scale", "matrix"} or len(d["scenes"][0]["nodes"]) != len(d["nodes"]):
            raise ValueError(f"{arquivo}: nó com giro, escala ou pai; o pacote promete que não há")
        if no["name"].startswith("UCX_"):
            colisoes.append(no["name"])
            continue
        m, lugar = Malha(no["name"]), no.get("translation", (0.0, 0.0, 0.0))
        for p in d["meshes"][no["mesh"]]["primitives"]:
            m.materiais.append(d["materials"][p["material"]]["name"])
            m.pontos += [((x + lugar[0]) * 100.0, (z + lugar[2]) * 100.0, (y + lugar[1]) * 100.0) for x, y, z in pontos(p["attributes"]["POSITION"])]
            m.triangulos += d["accessors"][p["indices"]]["count"] // 3
        achadas[m.nome] = m
    for nome in colisoes:
        achadas[nome[4:].rpartition("_")[0]].colisoes += 1
    return achadas


def _registros(cru, onde, fim, largo):
    """Os registros de um FBX binário: (nome, propriedades, filhos)."""
    forma, cabeca = ("<QQQB", 25) if largo else ("<IIIB", 13)
    fora = []
    while onde < fim:
        termina, quantas, _, nome = struct.unpack_from(forma, cru, onde)
        if termina == 0:
            break
        onde += cabeca
        titulo = cru[onde:onde + nome].decode("ascii")
        onde += nome
        props = []
        for _ in range(quantas):
            tipo = chr(cru[onde])
            onde += 1
            if tipo in "YCIFDLB":
                f = {"Y": "<h", "C": "<?", "B": "<?", "I": "<i", "F": "<f", "D": "<d", "L": "<q"}[tipo]
                props.append(struct.unpack_from(f, cru, onde)[0])
                onde += struct.calcsize(f)
            elif tipo in "SR":
                n = struct.unpack_from("<I", cru, onde)[0]
                props.append(cru[onde + 4:onde + 4 + n])
                onde += 4 + n
            else:
                n, comprimido, bytes_ = struct.unpack_from("<III", cru, onde)
                bloco = cru[onde + 12:onde + 12 + bytes_]
                props.append((tipo, n, zlib.decompress(bloco) if comprimido else bloco))
                onde += 12 + bytes_
        fora.append((titulo, props, _registros(cru, onde, termina, largo) if onde < termina else []))
        onde = termina
    return fora


def _filhos(registros, nome):
    return [r for r in registros if r[0] == nome]


def _valores(registro, nome):
    for r in _filhos(registro[2], "Properties70"):
        for p in _filhos(r[2], "P"):
            if p[1][0].decode() == nome:
                return p[1][4:]
    return None


def fbx(arquivo):
    """{"malhas": {nome: Malha}, "ossos": [nomes], "segundos": duração, "unidade": cm por unidade, "eixos": (cima, frente, lado),
    "nos": [(nome, tipo)], "lugares": {nome: (pai ou "", posição, giro, escala)}}"""
    cru = Path(arquivo).read_bytes()
    if not cru.startswith(b"Kaydara FBX Binary"):
        raise ValueError(f"{arquivo}: não é FBX binário")
    versao = struct.unpack_from("<I", cru, 23)[0]
    tudo = _registros(cru, 27, len(cru) - 160, versao >= 7500)
    geral = _filhos(tudo, "GlobalSettings")[0]
    objetos = _filhos(tudo, "Objects")[0][2]
    ligas = [r[1][1:3] for r in _filhos(_filhos(tudo, "Connections")[0][2], "C")]
    modelos = {r[1][0]: (r[1][1].split(b"\0\1")[0].decode(), r[1][2].decode(), r) for r in _filhos(objetos, "Model")}
    materiais = {r[1][0]: r[1][1].split(b"\0\1")[0].decode() for r in _filhos(objetos, "Material")}
    geometrias = {r[1][0]: r for r in _filhos(objetos, "Geometry")}
    unidade = _valores(geral, "UnitScaleFactor")[0]
    fora = {"malhas": {}, "ossos": [m[0] for m in modelos.values() if m[1] in ("LimbNode", "Root")], "segundos": 0.0, "unidade": unidade,
            "eixos": tuple((_valores(geral, f"{e}Axis")[0], _valores(geral, f"{e}AxisSign")[0]) for e in ("Up", "Front", "Coord")),
            "nos": [(m[0], m[1]) for m in modelos.values()], "lugares": {}}
    pais = {de: para for de, para in ligas if de in modelos and para in modelos}
    for numero, (nome, _, registro) in modelos.items():
        lugar = (tuple(_valores(registro, f"Lcl {o}") or (padrao,) * 3) for o, padrao in (("Translation", 0.0), ("Rotation", 0.0), ("Scaling", 1.0)))
        fora["lugares"][nome] = (modelos[pais[numero]][0] if numero in pais else "", *lugar)
    for de, para in ligas:
        if de in geometrias and para in modelos:
            m = Malha(modelos[para][0])
            tipo, n, bloco = _filhos(geometrias[de][2], "Vertices")[0][1][0]
            v = struct.unpack(f"<{n}{tipo}", bloco)
            escala = [e * unidade for e in (_valores(modelos[para][2], "Lcl Scaling") or (1.0, 1.0, 1.0))]
            m.pontos, m.giro = [tuple(v[i + k] * escala[k] for k in range(3)) for i in range(0, n, 3)], _valores(modelos[para][2], "Lcl Rotation")
            tipo, n, bloco = _filhos(geometrias[de][2], "PolygonVertexIndex")[0][1][0]
            m.triangulos = sum(1 for i in struct.unpack(f"<{n}{tipo}", bloco) if i < 0)
            m.materiais = [materiais[a] for a, b in ligas if b == para and a in materiais]
            for camada in _filhos(geometrias[de][2], "LayerElementMaterial"):
                tipo, n, bloco = _filhos(camada[2], "Materials")[0][1][0]
                quais = struct.unpack(f"<{n}{tipo}", bloco)
                quantos = Counter(quais) if _filhos(camada[2], "MappingInformationType")[0][1][0] == b"ByPolygon" else {quais[0]: m.triangulos}
                m.por_material = {m.materiais[i]: quantos[i] for i in sorted(quantos)}
            fora["malhas"][m.nome] = m
    for pilha in _filhos(objetos, "AnimationStack"):
        inicio, fim = (_valores(pilha, k) or (0,) for k in ("LocalStart", "LocalStop"))
        fora["segundos"] = max(fora["segundos"], (fim[0] - inicio[0]) / SEGUNDO_FBX)
    return fora
