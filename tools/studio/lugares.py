"""Os lugares do mapa: procurar, conferir e registrar um novo, sem mexer em mais nada do arquivo.

O dado é o que já existe: a lista `pois` de cada região em data/world (o que o jogo mostra no mapa e a história usa) e, para
as lojas das fachadas, as camadas que `ucs recursos-mapa camadas` tira do próprio jogo. Aqui não há lista nova.
"""

import json
import math
import re

import base
import conteudo

MUNDO = "data/world/rio_fase1.json"                 # o mapa que o jogo abre; ele diz quais são as outras regiões
ICONES = "src/ui/map_icons.gd"
CAMADAS = "build/recursos/base/mapa/camadas"
MORRO = 0.83        # parte do raio do morro que conta como bairro (o jogo decide pela altura: na borda do Sabiá, isto é aproximado)
PERTO = 8.0         # dois lugares a menos disso se atrapalham no mapa (m)
ID = re.compile(r"[a-z][a-z0-9_]{2,39}")
NOME_MAXIMO = 48    # letras; o maior de hoje no mapa tem 27


# --- O que existe ---
def regioes():
    """{arquivo: dados}, na ordem em que o jogo as soma: a primeira é a cidade antiga."""
    dados = base.ler_json(MUNDO)
    fora = {MUNDO: dados}
    for caminho in dados.get("regions", []):
        fora[base.relativo(caminho)] = base.ler_json(base.relativo(caminho))
    return fora


def tipos():
    """{ícone: nome em português}, da legenda do mapa do jogo."""
    return dict(conteudo.constante(base.ler(ICONES), "LEGEND"))


def _no_retangulo(r, x, z):
    return r[0] <= x < r[2] and r[1] <= z < r[3]


def bairros():
    """Os bairros na ordem em que valem: o da região nova passa na frente dos antigos (city_layout.gd)."""
    return [b for dados in reversed(list(regioes().values())) for b in dados.get("districts", [])]


def bairro_em(x, z):
    """O ID do bairro de um ponto, como no jogo; vazio fora de todos."""
    morros = {m["id"]: m for dados in regioes().values() for m in dados.get("hills", [])}
    for b in bairros():
        if b.get("favela"):
            m = morros.get(b["id"])
            if m and math.dist((x, z), m["center"]) < m["radius"] * MORRO:
                return b["id"]
        elif any(_no_retangulo(r, x, z) for r in b.get("rects", [b["rect"]] if "rect" in b else [])):
            return b["id"]
    return ""


def na_agua(x, z):
    """O ponto está no mar ou na baía? Pela linha da margem, sem as ondas da areia (a conta do jogo é a da altura)."""
    for dados in regioes().values():
        praia, baia = dados.get("coast"), dados.get("bay")
        if praia and z > praia["shore_base"] + praia["shore_curve"] * (x / praia["shore_half"]) ** 2:
            return True
        if baia:
            for (z0, x0), (z1, x1) in zip(baia["shore"], baia["shore"][1:]):
                if z0 <= z < z1 and x > x0 + (x1 - x0) * (z - z0) / (z1 - z0):
                    return True
    return False


def lugares():
    """[{id, nome, tipo, x, z, bairro, no_mapa, arquivo}] de todas as regiões."""
    return [{"id": p["id"], "nome": p["name"], "tipo": p.get("icon", ""), "x": p["pos"][0], "z": p["pos"][1],
             "bairro": bairro_em(*p["pos"]), "no_mapa": p.get("map", True), "arquivo": arquivo}
            for arquivo, dados in regioes().items() for p in dados.get("pois", [])]


# --- As lojas das fachadas ---
def _camada(nome):
    """[(propriedades, pontos em x e z do jogo)] de uma camada tirada do jogo; None se ela ainda não foi tirada."""
    arquivo = base.RAIZ / CAMADAS / f"{nome}.geojson"
    if not arquivo.is_file():
        return None
    return [(f["properties"], [(p[0], -p[1]) for p in f["geometry"]["coordinates"][0][:-1]])
            for f in json.loads(arquivo.read_text(encoding="utf-8"))["features"]]


def lojas():
    """[{nome, bairro, x, z}] de cada fachada com letreiro, no meio do prédio; None sem as camadas."""
    lotes, casas = _camada("lotes"), _camada("casas")
    if lotes is None or casas is None:
        return None
    morro = next((b["id"] for b in bairros() if b.get("favela")), "")
    return [{"nome": p["shop"], "bairro": p.get("district") or morro,
             "x": round(sum(a for a, _ in pontos) / len(pontos), 1), "z": round(sum(b for _, b in pontos) / len(pontos), 1)}
            for p, pontos in lotes + casas if p.get("shop")]


def aviso_das_camadas():
    """O que dizer sobre as lojas das fachadas: que faltam, que estão velhas ou nada."""
    arquivo = base.RAIZ / CAMADAS / "lotes.geojson"
    if not arquivo.is_file():
        return "as lojas das fachadas saem do jogo e ainda não foram tiradas aqui: `ucs recursos-mapa camadas` (uns 10 s)"
    if any((base.RAIZ / a).stat().st_mtime > arquivo.stat().st_mtime for a in regioes()):
        return "o mapa mudou depois que as lojas das fachadas foram tiradas: `ucs recursos-mapa camadas` atualiza"
    return ""


# --- Procurar ---
def procurar(lista, texto="", tipo="", bairro="", perto=None, raio=0.0):
    """Os da lista que têm todas as palavras, do mais perto para o mais longe quando há um ponto."""
    palavras = base.simples(texto).split()
    achados = []
    for l in lista:
        junto = base.simples(f"{l.get('id', '')} {l['nome']}")
        if not all(p in junto for p in palavras) or (tipo and l.get("tipo", "shop") != tipo) or (bairro and l["bairro"] != bairro):
            continue
        distancia = math.dist(perto, (l["x"], l["z"])) if perto else 0.0
        if not raio or distancia <= raio:
            achados.append({**l, "distancia": distancia})
    return sorted(achados, key=lambda l: l["distancia"]) if perto else achados


# --- Registrar ---
def _numero(n):
    n = round(float(n), 2)
    return int(n) if n == int(n) else n


def ficha(ident, nome, x, z, tipo="", no_mapa=True):
    """O registro como o arquivo do mapa os escreve, na mesma ordem de campos."""
    p = {"id": ident, "name": nome, "pos": [_numero(x), _numero(z)], "icon": tipo}
    return p if no_mapa else {**p, "map": False}


def regiao_em(x, z):
    """O arquivo da região que tem este ponto, ou None fora do mapa."""
    fora = None
    for arquivo, dados in regioes().items():
        if any(_no_retangulo(r, x, z) for r in dados.get("area", [dados["bounds"]])):
            fora = arquivo      # a região nova, que vem depois, vale por cima
    return fora


def conferir_novo(ident, nome, x, z, tipo="", no_mapa=True):
    """(erros, avisos) de um lugar que ainda não existe. Com erro, não se grava."""
    erros, avisos = [], []
    if not ID.fullmatch(ident):
        erros.append(f"id `{ident}`: use de 3 a 40 letras minúsculas sem acento, números e `_`, começando por letra")
    usados = [l for l in conteudo.ler_csv(base.IDS) if l["id"] == ident]
    usados += [{"tipo": "personagem na rua", "nome": n.get("name", ""), "arquivo": a, "estado": "ativo"}
               for a, dados in regioes().items() for n in dados.get("npcs", []) if n["id"] == ident]
    if usados:
        u = usados[0]
        erros.append(f"id `{ident}` já é de {u['tipo']} ({u['nome'] or 'sem nome'}, {u['arquivo']}"
                     + (", aposentado" if u["estado"] == "aposentado" else "") + "): ID é permanente e não se reaproveita")
    if not nome.strip() or nome != " ".join(nome.split()) or len(nome) > NOME_MAXIMO or not nome.isprintable():
        erros.append(f"nome: de 1 a {NOME_MAXIMO} letras, numa linha só, sem espaço sobrando")
    igual = next((l for l in lugares() if base.simples(l["nome"]) == base.simples(nome)), None)
    if igual:
        erros.append(f"já existe um lugar chamado {igual['nome']}: `{igual['id']}`, em x {igual['x']} z {igual['z']}")
    if tipo and tipo not in tipos():
        erros.append(f"tipo `{tipo}` não tem ícone no mapa. Existem: " + ", ".join(f"{t} ({n})" for t, n in tipos().items()))
    if not (math.isfinite(x) and math.isfinite(z)) or not regiao_em(x, z):
        limites = "; ".join(f"x {b[0]} a {b[2]}, z {b[1]} a {b[3]}" for b in (d["bounds"] for d in regioes().values()))
        erros.append(f"x {x} z {z} está fora do mapa ({limites})")
        return erros, avisos
    perto = procurar(lugares(), perto=(x, z), raio=PERTO)
    if perto:
        avisos.append("a " + f"{perto[0]['distancia']:.1f} m de {perto[0]['nome']} (`{perto[0]['id']}`)")
    if na_agua(x, z):
        avisos.append("na água")
    elif not bairro_em(x, z):
        avisos.append("fora de todos os bairros")
    if tipo == "bus":
        avisos.append("parada de ônibus não nasce daqui: ela vem das linhas de data/world/onibus.json, e este seria só um ícone")
    if tipo in ("hospital", "police"):
        avisos.append("é só o ícone: para receber feridos ou presos, o lugar ainda precisa de `care` ou `custody`, como os de hoje")
    lotes = (_camada("lotes") or []) + (_camada("casas") or [])
    dentro = next((p for p, pontos in lotes if _dentro(pontos, x, z)), None)
    if dentro:
        avisos.append("dentro de um prédio" + (f" ({dentro['shop']})" if dentro.get("shop") else "") + ": o ícone aparece, mas não se chega a pé")
    if not lotes:
        avisos.append("não conferi se cai dentro de um prédio: " + aviso_das_camadas())
    return erros, avisos


def _dentro(pontos, x, z):
    """O ponto está no polígono? (conta de quantas bordas ficam à direita dele)"""
    dentro, j = False, len(pontos) - 1
    for i, (xi, zi) in enumerate(pontos):
        xj, zj = pontos[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi:
            dentro = not dentro
        j = i
    return dentro


def _lista(texto, chave):
    """Onde começa e onde acaba o miolo de `"chave": [...]`, sem contar colchete que está entre aspas."""
    achado = re.search(r'^[ \t]*"%s"[ \t]*:[ \t]*\[' % re.escape(chave), texto, re.M)
    if not achado:
        raise base.Aviso(f"não achei a lista `{chave}` no arquivo do mapa")
    fundo, entre_aspas, i = 1, False, achado.end()
    while i < len(texto):
        c = texto[i]
        if entre_aspas:
            if c == "\\":
                i += 1
            elif c == '"':
                entre_aspas = False
        elif c == '"':
            entre_aspas = True
        elif c in "[{":
            fundo += 1
        elif c in "]}":
            fundo -= 1
            if not fundo:
                return achado.end(), i
        i += 1
    raise base.Aviso(f"a lista `{chave}` do arquivo do mapa não fecha")


def inserir(texto, novo, chave="pois"):
    """O texto do mapa com um registro a mais no fim da lista: uma linha nova e uma vírgula, e nenhum outro caractere muda."""
    comeco, fim = _lista(texto, chave)
    miolo = texto[comeco:fim]
    cheio = miolo.rstrip()
    recuo = re.search(r"\n([ \t]+)\S", miolo)
    linha = "\n" + (recuo.group(1) if recuo else "    ") + json.dumps(novo, ensure_ascii=False)
    depois = texto[comeco + len(cheio):] if cheio else "\n  " + texto[fim:]
    pronto = texto[:comeco] + cheio + ("," if cheio else "") + linha + depois
    antes, agora = json.loads(texto), json.loads(pronto)
    if agora[chave] != antes[chave] + [novo] or {**agora, chave: 0} != {**antes, chave: 0}:
        raise base.Aviso("a linha nova mudaria mais do que devia: nada foi gravado")
    return pronto


def registrar(ident, nome, x, z, tipo="", no_mapa=True):
    """Põe o lugar no arquivo da região. Devolve (arquivo, número da linha, cópia do arquivo como estava)."""
    tranca = base.trancar(base.saida() / "mapa.tranca")
    if tranca is None:
        raise base.Aviso("outro processo está gravando no mapa: tente de novo")
    try:
        erros, _ = conferir_novo(ident, nome, x, z, tipo, no_mapa)
        if erros:
            raise base.Aviso("; ".join(erros))
        arquivo = regiao_em(x, z)
        novo = ficha(ident, nome, x, z, tipo, no_mapa)
        texto = inserir(base.ler(arquivo), novo)
        copia = base.trocar(arquivo, texto)
        return arquivo, linha_de(texto, novo), copia
    finally:
        tranca.close()


def linha_de(texto, novo):
    return texto[:texto.index(json.dumps(novo, ensure_ascii=False))].count("\n") + 1
