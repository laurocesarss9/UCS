"""A biblioteca de recursos e a esteira que a leva para as três engines.

`library/<categoria>/catalogo.json` tem uma ficha por recurso. O que nasce do código do jogo sai em glTF pelo próprio Godot
(tools/export), o que vem de artista é um arquivo da biblioteca, e os dois passam pelo mesmo caminho:

    base (glTF, frente em +z) → Blender (tools/pipeline/converter.py) → versão da engine → conferência por outro leitor

Tudo fica em build/recursos/, fora do Git: `base/`, e uma pasta por engine com um pacote.json que diz o que há nela.
"""

import json
import re
import shutil
from functools import lru_cache
from pathlib import Path

import base
import conteudo
import esteira
import ferramentas
import pacote

BIBLIOTECA = "library"
LICENCAS = "library/licencas.json"
MEDIDAS = "library/medidas.json"
SAIDA = "build/recursos"
PERFIS = "tools/pipeline/perfis.json"
CATEGORIAS = {      # a ordem em que saem: textura antes de quem a usa
    "texturas": "Texturas", "materiais": "Materiais", "veiculos": "Veículos", "personagens": "Personagens",
    "animacoes": "Animações", "construcoes": "Construções", "interiores": "Interiores", "vegetacao": "Vegetação",
    "objetos_urbanos": "Objetos urbanos", "efeitos_visuais": "Efeitos visuais", "audio": "Áudio",
}
ORIGENS = {
    "codigo": "o jogo a constrói; a receita diz como",
    "autoral": "feita para o UCS, com arquivo-fonte ou gerador no projeto",
    "externo": "de fora, com a licença anotada",
}
ESTADOS = ("final", "provisorio", "planejado")
CAMPOS = ("nome", "descricao", "origem", "fonte", "licenca", "formato", "depende", "engines", "estado")
RECEITAS = {      # `de` → campos que a receita precisa ter
    "veiculo": (), "personagem": (), "manequim": (), "superficie": (), "figurante": ("semente",), "movimento": (),
    "poste": ("type",), "objeto": ("type",), "arvore": ("type",), "peca": ("type",), "predio": ("style", "size", "height"),
    "casa": ("style", "size", "floors"), "loja": ("kind",), "interior": ("lot",), "efeito": ("tipo",), "arquivo": (),
}
FONTES_3D = (".blend", ".glb", ".gltf", ".fbx")
PRIVADO = "library/privado/"      # fora do Git: arquivo cuja licença não deixa ir para o repositório
CALIBRACAO = "calibracao"      # não é ficha: é a peça que se importa primeiro em cada engine
MAPA = "mapa"      # também não: são as células da cidade (mapa.py), e quem as descreve é data/world
RELEVO = "relevo_do_mapa"      # em texturas: o relevo refeito por artista, se houver um. Quem o usa é mapa.py
PONTEIRO = b"version https://git-lfs"      # como começa o arquivo do Git LFS que ainda não foi baixado
NA_BASE = (*CATEGORIAS, CALIBRACAO, MAPA)


# --- As fichas ---
@lru_cache(maxsize=None)
def catalogos():
    return {c: base.ler_json(f"{BIBLIOTECA}/{c}/catalogo.json") for c in CATEGORIAS}


@lru_cache(maxsize=None)
def fichas():
    """{"categoria/id": ficha}, com os campos comuns da categoria já dentro de cada uma."""
    return {f"{c}/{r['id']}": {**livro["padrao"], **r, "categoria": c} for c, livro in catalogos().items() for r in livro["recursos"]}


def achar(ident):
    """As fichas com este ID (o mesmo ID pode existir em duas categorias) ou com este `categoria/id`."""
    achadas = [f for chave, f in fichas().items() if ident in (chave, f["id"])]
    if not achadas:
        parecidas = [c for c, f in fichas().items() if ident.lower() in c or ident.lower() in f["nome"].lower()][:12]
        raise base.Aviso(f"não há recurso `{ident}`." + (" Parecidos: " + ", ".join(parecidas) if parecidas else ""))
    return achadas


def licencas():
    return base.ler_json(LICENCAS)["licencas"]


@lru_cache(maxsize=None)
def medidas():
    """{"categoria/id": o que o último modelo exportado media}. Quem escreve é a exportação."""
    return base.ler_json(MEDIDAS)["medidas"] if (base.RAIZ / MEDIDAS).is_file() else {}


def _usa(linha):
    """Os materiais e o adesivo que o modelo exportado usa de verdade, como a ficha os escreve em `depende`."""
    if linha["categoria"] == "animacoes":
        return ["personagens/manequim"]
    nomes = sorted({m for p in linha["pecas"] for m in p["materiais"]} - {"colisao"})
    return [f"materiais/{n}" for n in nomes if f"materiais/{n}" in fichas()] + ([f"texturas/adesivo_{linha['id']}"] if "veiculo_adesivo" in nomes else [])


def _guardar_medidas(categorias, ids):
    """Leva para a biblioteca o que a base recém-exportada mede: é o que deixa a conferência trabalhar sem abrir o jogo."""
    todas = {k: v for k, v in medidas().items() if k in fichas()}
    for c in categorias:
        for i, r in manifesto(c).items() if c in perfis()["tipos"] and c in CATEGORIAS else ():
            if (not ids or i in ids) and f"{c}/{i}" in fichas():
                m = {"tamanho": [round(b - a, 2) for a, b in zip(r["min"], r["max"])], "triangulos": [r["triangulos"][n] for n in sorted(r["triangulos"])],
                     "colisao": r["colisao"], "usa": _usa(r)}
                if "segundos" in r:
                    m = {"segundos": r["segundos"], "velocidade": r["velocidade"], "usa": m["usa"]}
                todas[f"{c}/{i}"] = m
    linhas = [f"    {json.dumps(k)}: {json.dumps(todas[k], ensure_ascii=False)}" for k in sorted(todas)]
    texto = '{\n  "sobre": "Medidas dos modelos exportados, em metros. Escrito por ucs recursos-exportar: não edite à mão.",\n  "medidas": {\n'
    base.gravar(MEDIDAS, texto + ",\n".join(linhas) + "\n  }\n}\n")
    medidas.cache_clear()


def gravar_catalogo(categoria, livro):
    """Uma ficha por linha: a diferença entre duas versões mostra só o recurso que mudou."""
    t = lambda v: json.dumps(v, ensure_ascii=False)      # noqa: E731
    topo = [f"  {t(k)}: {t(v)}," for k, v in livro.items() if k != "recursos"]
    base.gravar(f"{BIBLIOTECA}/{categoria}/catalogo.json",
                "\n".join(["{", *topo, '  "recursos": [', ",\n".join("    " + t(r) for r in livro["recursos"]), "  ]", "}"]) + "\n")
    catalogos.cache_clear()
    fichas.cache_clear()


def conferir():
    """Ficha completa, licença que permite o uso, fonte que existe, dependência que existe, e nada do jogo sem ficha."""
    fora = []
    permitidas = licencas()
    engines = set(ferramentas.ENGINES)
    for categoria, livro in catalogos().items():
        arquivo = f"{BIBLIOTECA}/{categoria}/catalogo.json"
        vistos = set()

        def falha(ident, mensagem):
            fora.append(("erro", arquivo, f"{ident}: {mensagem}"))      # noqa: B023
        if livro.get("categoria") != categoria:
            falha("categoria", f"diz `{livro.get('categoria')}`")
        for r in livro["recursos"]:
            ident, f = r.get("id", "?"), {**livro["padrao"], **r, "categoria": categoria}
            if not re.fullmatch(r"[a-z][a-z0-9_]*", ident):
                falha(ident, "ID só com minúsculas, número e `_`")
            if ident in vistos:
                falha(ident, "ID repetido")
            vistos.add(ident)
            faltam = [c for c in CAMPOS if c not in f or (f[c] in ("", None))]
            if faltam:
                falha(ident, "falta " + ", ".join(f"`{c}`" for c in faltam))
                continue
            if f["origem"] not in ORIGENS:
                falha(ident, f"origem `{f['origem']}` não existe (use {', '.join(ORIGENS)})")
            if f["estado"] not in ESTADOS:
                falha(ident, f"estado `{f['estado']}` não existe (use {', '.join(ESTADOS)})")
            if not set(f["engines"]) <= engines or not f["engines"]:
                falha(ident, f"engines {f['engines']} (use {', '.join(sorted(engines))})")
            fora += [("erro", arquivo, f"{ident}: {m}") for m in _da_licenca(f, permitidas)]
            if f["origem"] != "externo" and not (base.RAIZ / f["fonte"]).exists():
                falha(ident, f"a fonte `{f['fonte']}` não existe")
            for d in f["depende"]:
                if d not in fichas():
                    falha(ident, f"depende de `{d}`, que não tem ficha")
            fora += [("erro", arquivo, f"{ident}: {m}") for m in _da_medida(f)]
            fora += [("erro", arquivo, f"{ident}: {m}") for m in _da_receita(f)]
    planilha_ = base.RAIZ / base.PLANILHA
    if not planilha_.is_file() or planilha_.read_text(encoding="utf-8") != planilha():
        fora.append(("erro", base.PLANILHA, "está atrás das fichas: ucs gerar"))
    return fora + list(_contra_o_jogo())


def _da_licenca(f, permitidas):
    l = permitidas.get(f["licenca"])
    if not l:
        yield f"licença `{f['licenca']}` não está em {LICENCAS}"
        return
    if not l["uso_comercial"]:
        yield f"a licença {l['nome']} não permite vender o jogo"
    sobra = [e for e in f["engines"] if e not in l["engines"]]
    if sobra:
        yield f"a licença {l['nome']} não permite {', '.join(sobra)}" + (": " + l["limite"] if l["limite"] else "")
    if f["origem"] == "externo":
        if not f["fonte"].startswith("https://"):
            yield "recurso de fora precisa do endereço de onde veio, em `fonte`"
        if l["credito"] and not f.get("credito"):
            yield f"a licença {l['nome']} pede crédito: preencha `credito`"
        arquivo = f.get("receita", {}).get("arquivo", "")
        if arquivo and not l["fonte_no_repositorio"] and arquivo in base.arquivos():
            yield f"a licença {l['nome']} não deixa o arquivo solto ficar no repositório: {arquivo}"


def _da_medida(f):
    """O modelo foi exportado depois de entrar na biblioteca, e usa o que a ficha diz?"""
    if f["categoria"] not in perfis()["tipos"] or f["estado"] == "planejado":
        return
    m = medidas().get(f"{f['categoria']}/{f['id']}")
    if not m:
        yield f"ainda não passou pela esteira: ucs recursos-exportar {f['id']}"
    elif set(m["usa"]) != set(f["depende"]):
        yield f"`depende` diz {sorted(f['depende'])} e o modelo usa {sorted(m['usa'])}"


def _da_receita(f):
    receita = f.get("receita")
    if not receita:
        if f["categoria"] not in ("materiais",) and f["estado"] != "planejado":
            yield "falta a `receita` (de onde o arquivo sai)"
        return
    if receita.get("de") not in RECEITAS:
        yield f"receita de `{receita.get('de')}` não existe"
        return
    for campo in RECEITAS[receita["de"]]:
        if campo not in receita:
            yield f"a receita de `{receita['de']}` precisa de `{campo}`"
    if receita.get("arquivo") and not receita["arquivo"].startswith(PRIVADO) and not (base.RAIZ / receita["arquivo"]).is_file():
        yield f"o arquivo `{receita['arquivo']}` não existe"


# --- Para ler: a planilha e a tabela do documento ---
COLUNAS = ("id", "categoria", "nome", "descricao", "origem", "fonte", "licenca", "formato", "depende", "engines", "estado", "medida", "triangulos")


def _medida(m):
    if not m:
        return ""
    return f"{m['segundos']} s" if "segundos" in m else " x ".join(map(str, m["tamanho"])) + " m"


def planilha():
    """A biblioteca inteira numa tabela, uma linha por recurso, na ordem dos catálogos."""
    linhas = []
    for chave, f in fichas().items():
        m = medidas().get(chave, {})
        linhas.append({**{c: f.get(c, "") for c in COLUNAS}, "depende": " ".join(f["depende"]), "engines": " ".join(f["engines"]),
                       "medida": _medida(m), "triangulos": " ".join(map(str, m.get("triangulos", [])))})
    return conteudo.texto_csv(COLUNAS, linhas)


def linhas_das_categorias():
    """Para o documento: quantos há, de onde vêm, em que estado estão e quanto pesa o nível completo."""
    fora = []
    for c, nome in CATEGORIAS.items():
        dela = {k: f for k, f in fichas().items() if f["categoria"] == c}
        conta = lambda campo, valores: ", ".join(f"{n} {v}" for v in valores if (n := sum(f[campo] == v for f in dela.values())))      # noqa: B023, E731
        pesos = [medidas()[k]["triangulos"][0] for k in dela if medidas().get(k, {}).get("triangulos")]
        fora.append((nome, f"`{c}`", len(dela), conta("origem", ORIGENS), conta("estado", ESTADOS), f"{min(pesos)} a {max(pesos)}" if pesos else "—"))
    return fora


def _contra_o_jogo():
    """O que o jogo usa e não tem ficha, e a ficha que promete o que o jogo não tem."""
    def ids(categoria, *receitas):
        return {f["id"] for f in fichas().values() if f["categoria"] == categoria and (not receitas or f.get("receita", {}).get("de") in receitas)}
    superficies = set(re.findall(r'"((?:fachada|piso|telhado|parede|laje|tijolo)\w*)"', base.ler("tools/export/surface_table.gd")))
    pares = [
        ("veiculos", "data/vehicles/modelos.json", {l["id"] for l in conteudo.ler_csv(base.IDS) if l["tipo"] == "veiculo"}, ids("veiculos", "veiculo")),
        ("personagens", "data/narrative/characters.json",
         {i for i, p in base.ler_json("data/narrative/characters.json")["characters"].items() if "appearance" in p}, ids("personagens", "personagem")),
        ("audio", "assets/audio/", {Path(a).stem for a in base.arquivos() if a.startswith("assets/audio/") and a.endswith(".ogg")},
         {Path(f["receita"]["arquivo"]).stem for f in fichas().values() if f["categoria"] == "audio" and f["origem"] != "externo"}),
        ("texturas", "tools/export/surface_table.gd", superficies, ids("texturas", "superficie")),
        ("texturas", "assets/vehicles/", {Path(a).stem for a in base.arquivos() if a.startswith("assets/vehicles/") and a.endswith(".png")},
         {Path(f["fonte"]).stem for f in fichas().values() if f["categoria"] == "texturas" and f["fonte"].startswith("assets/vehicles/")}),
    ]
    for categoria, onde, no_jogo, na_biblioteca in pares:
        for i in sorted(no_jogo - na_biblioteca):
            yield ("erro", f"{BIBLIOTECA}/{categoria}/catalogo.json", f"{i} está em {onde} e não tem ficha")
        for i in sorted(na_biblioteca - no_jogo):
            yield ("erro", f"{BIBLIOTECA}/{categoria}/catalogo.json", f"{i} tem ficha e não está em {onde}")


# --- As pastas ---
def pasta(*partes):
    """build/recursos/…, criada na hora e escondida da importação do Godot."""
    raiz = base.RAIZ / SAIDA
    raiz.mkdir(parents=True, exist_ok=True)
    (raiz / ".gdignore").touch()
    alvo = raiz.joinpath(*partes)
    alvo.mkdir(parents=True, exist_ok=True)
    return alvo


def perfis():
    return base.ler_json(PERFIS)


def manifesto(categoria):
    arquivo = base.RAIZ / SAIDA / "base" / categoria / "manifesto.json"
    return {r["id"]: r for r in json.loads(arquivo.read_text(encoding="utf-8"))["recursos"]} if arquivo.is_file() else {}


# --- A esteira ---
def _das_categorias(categorias, ids):
    """O que exportar, na ordem certa. Pedir só IDs escolhe as categorias deles."""
    todas = [*CATEGORIAS, CALIBRACAO]
    for c in categorias:
        if c not in todas:
            raise base.Aviso(f"não há categoria `{c}`. Existem: " + ", ".join(todas))
    if ids:
        donas = {f["categoria"] for i in ids if i != CALIBRACAO for f in achar(i)} | ({CALIBRACAO} & set(ids))
        return [c for c in todas if c in donas and (not categorias or c in categorias)]
    return [c for c in todas if not categorias or c in categorias]


def _no_jogo(medidas):
    """A caixa do manifesto está no glTF, com a frente em +z; no jogo a frente é −z: meia volta."""
    a, b = medidas["min"], medidas["max"]
    return {"min": [-b[0], a[1], -b[2]], "max": [-a[0], b[1], -a[2]]}


def na_engine(engine, p, frente=""):
    """Onde um ponto do jogo cai em cada engine: a mesma conta de tools/export/check_resources.gd (from_game)."""
    x, y, z = p
    if engine == "unity":
        return [x, y, -z]
    if engine == "unreal":
        return [100.0 * c for c in ((-x, -z, y) if frente == "y" else (-z, x, y))]
    return [x, y, z]


def trabalhos(categorias, ids, engines):
    """[(engine, medidas da base, trabalho do conversor)] do que há em build/recursos/base."""
    regras, fora = perfis(), []
    raiz = pasta()
    for engine in engines:
        for categoria in categorias:
            tipo = regras["tipos"].get(categoria)
            for ident, medidas in manifesto(categoria).items() if tipo else ():
                if ids and ident not in ids:
                    continue
                ficha = fichas().get(f"{categoria}/{ident}", {})
                if ficha and engine not in ficha["engines"]:
                    continue
                for modo in regras["engines"][engine]["malhas"].get(tipo, ()):
                    if modo["preparo"] == "so_colisao" and "malha_de_colisao" not in medidas:
                        continue
                    t = {k: v for k, v in modo.items() if k != "arquivo"}
                    t.update(id=ident, entrada=str(raiz / "base" / medidas["arquivo"]), credito=ficha.get("credito", "UCS: Rio Underworld"),
                             saida=str(raiz / engine / categoria / modo["arquivo"].format(id=ident)))
                    fora.append((engine, medidas, t))
    return fora


def _nivel(nome):
    achado = re.search(r"_LOD(\d)$", nome)
    return int(achado.group(1)) if achado else 0


# --- O que vem de fora ---
def _separar(categorias, ids):
    """(categorias que o Godot exporta, fichas cuja fonte é um arquivo 3D: Blender, Fab, Mixamo, Houdini)."""
    pedidas = [f for f in fichas().values() if f["categoria"] in categorias and (not ids or f["id"] in ids) and f["estado"] != "planejado"]
    de_fora = [f for f in pedidas if Path(f.get("receita", {}).get("arquivo", "")).suffix.lower() in FONTES_3D]
    do_jogo = {f["categoria"] for f in pedidas if f not in de_fora} | {CALIBRACAO}
    return [c for c in categorias if c in do_jogo and (c in perfis()["tipos"] or c == "texturas")], de_fora


def arquivo_da_ficha(f):
    """O arquivo-fonte de uma ficha, se ele estiver mesmo nesta máquina."""
    arquivo = base.RAIZ / f["receita"]["arquivo"]
    if not arquivo.is_file():
        raise base.Aviso(f"{f['categoria']}/{f['id']}: {f['receita']['arquivo']} não está nesta máquina")
    with open(arquivo, "rb") as aberto:
        if aberto.read(len(PONTEIRO)) == PONTEIRO:
            raise base.Aviso(f"{f['categoria']}/{f['id']}: {f['receita']['arquivo']} ainda está no Git LFS. Rode `git lfs pull`")
    return arquivo


def _adotar(lista):
    """Leva cada arquivo de fora para a base, com manifesto e materiais. Devolve as falhas."""
    falhas, trabalhos_ = [], []
    raiz = pasta("base")
    for f in lista:
        try:
            trabalhos_.append((f, trabalho_de_fora(f, arquivo_da_ficha(f), raiz)))
        except base.Aviso as erro:
            falhas.append(str(erro))
    if any(t["preparo"] == "movimento_de_fora" and not Path(t["manequim"]).is_file() for _, t in trabalhos_):
        esteira.exportar_base(raiz, ["personagens"], ["manequim"])
    for (f, t), feito in zip(trabalhos_, esteira.converter([t for _, t in trabalhos_])):
        if "erro" in feito:
            falhas.append(f"{f['categoria']}/{f['id']}: {feito['erro']}")
        else:
            _na_base(f, t, feito)
    return falhas


def trabalho_de_fora(f, arquivo, raiz):
    """O pedido ao conversor para trazer um arquivo 3D para a base."""
    t = {"id": f["id"], "entrada": str(arquivo), "saida": str(raiz / f["categoria"] / f"{f['id']}.glb"), "credito": f.get("credito", ""),
         "ossos": base.ler_json("tools/pipeline/ossos.json")["ossos"]}
    if f["categoria"] == "animacoes":
        return {**t, "preparo": "movimento_de_fora", "esqueleto": f["receita"].get("esqueleto", "mixamo"), "no_lugar": f["receita"].get("no_lugar", True),
                "manequim": str(raiz / "personagens" / "manequim.glb")}
    junto = arquivo.parent / "texturas"
    return {**t, "preparo": "adotar_pessoa" if f["categoria"] == "personagens" else "adotar", "texturas": str(junto) if junto.is_dir() else "",
            "materiais_da_biblioteca": [m["id"] for m in fichas().values() if m["categoria"] == "materiais"]}


def para_editar(ident):
    """Um .blend do recurso como ele é hoje, com as texturas dentro, para um artista melhorar. Devolve (arquivo, ficha)."""
    f = next((f for f in achar(ident) if f["categoria"] in perfis()["tipos"]), None)
    if not f:
        raise base.Aviso(f"`{ident}` não é modelo nem movimento: não há o que abrir no Blender")
    if exportar([f["categoria"]], [f["id"]], so_base=True):
        raise base.Aviso(f"a base de `{ident}` não saiu")
    destino = pasta("blend") / f"{f['id']}.blend"
    entrada = pasta("base") / manifesto(f["categoria"])[f["id"]]["arquivo"]
    feito = esteira.converter([{"id": f["id"], "entrada": str(entrada), "saida": str(destino), "preparo": "para_editar"}])[0]
    if "erro" in feito:
        raise base.Aviso(feito["erro"])
    return destino, f


def nova_ficha(categoria, ident, **campos):
    """Acrescenta uma ficha ao catálogo, para um arquivo de fora. Devolve o que ainda falta nela."""
    if categoria not in CATEGORIAS:
        raise base.Aviso(f"não há categoria `{categoria}`. Existem: " + ", ".join(CATEGORIAS))
    livro = catalogos()[categoria]
    if any(r["id"] == ident for r in livro["recursos"]):
        raise base.Aviso(f"`{categoria}/{ident}` já existe: ID não se repete nem se reaproveita")
    arquivo = campos.pop("arquivo") or f"{BIBLIOTECA}/{categoria}/fontes/{ident}.blend"
    if campos.get("origem") and campos["origem"] not in ORIGENS:
        raise base.Aviso(f"não há origem `{campos['origem']}`. Existem: " + ", ".join(ORIGENS))
    ficha = {"id": ident, "nome": "", "descricao": "", "origem": "externo", "fonte": "", "licenca": "", "formato": Path(arquivo).suffix[1:],
             "depende": ["personagens/manequim"] if categoria == "animacoes" else [], "estado": "provisorio", "receita": {"de": "arquivo", "arquivo": arquivo}}
    livro["recursos"].append({**ficha, **{k: v for k, v in campos.items() if v}})
    gravar_catalogo(categoria, livro)
    return [m for _, _, m in conferir() if m.startswith(ident + ":")]


def _na_base(f, t, feito):
    """Acrescenta o recurso ao manifesto e aos materiais da categoria, na mesma forma dos que nascem do código."""
    destino, d = pasta("base", f["categoria"]), feito["descricao"]
    visiveis = [p for p in d["pecas"] if p["materiais"] != ["colisao"]]
    niveis = sorted({_nivel(p["nome"]) for p in visiveis})
    linha = {"id": f["id"], "categoria": f["categoria"], "pecas": visiveis,
             "triangulos": {str(n): sum(p["triangulos"] for p in visiveis if _nivel(p["nome"]) == n) for n in niveis},
             "colisao": len(d["pecas"]) - len(visiveis), "min": d["min"], "max": d["max"], "arquivo": f"{f['categoria']}/{f['id']}.glb"}
    if t["preparo"] == "movimento_de_fora":
        linha.update(segundos=round(feito["quadros"] / 30, 3), quadros=feito["quadros"], velocidade=f["receita"].get("velocidade", 0.0),
                     ciclo=bool(f["receita"].get("ciclo", False)))
    texturas = Path(t["texturas"]) if t.get("texturas") else None
    for m in d["materiais"]:
        junto = {tipo: f"{m['nome']}_{tipo}.png" for tipo in pacote.TIPOS_DE_MAPA if texturas and (texturas / f"{m['nome']}_{tipo}.png").is_file()}
        for nome in junto.values():
            shutil.copyfile(texturas / nome, pasta("base", f["categoria"], "texturas") / nome)
        if junto:
            m["texturas"] = junto
    _juntar(destino / "manifesto.json", "recursos", [linha], lambda r: r["id"], {"categoria": f["categoria"]})
    proprios = [m for m in d["materiais"] if f"materiais/{m['nome']}" not in fichas()]
    _juntar(destino / "materiais.json", "materiais", proprios, lambda m: (m["nome"], m.get("recurso", "")), {"categoria": f["categoria"]})


def _juntar(arquivo, chave, novos, quem, vazio):
    dados = json.loads(arquivo.read_text(encoding="utf-8")) if arquivo.is_file() else {**vazio, chave: []}
    todos = {quem(x): x for x in dados[chave]} | {quem(x): x for x in novos}
    dados[chave] = [todos[k] for k in sorted(todos)] if chave == "recursos" else list(todos.values())
    arquivo.write_text(json.dumps(dados, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")


def _para_conferir(engine, medidas, t, feito):
    """O que o arquivo gravado tem de ter, pelos números da base, e não pelos de quem gravou."""
    if t["preparo"] == "so_colisao":
        colisao = medidas["malha_de_colisao"]
        return {"arquivo": t["saida"], "engine": engine, **_no_jogo(colisao), "malhas": feito["malhas"], "triangulos": colisao["triangulos"],
                "materiais": ["colisao"]}
    niveis = t.get("niveis", [0] if t["preparo"] in ("unido", "esqueleto_rigido") else None)
    contas = [n for i, n in medidas["triangulos"].items() if niveis is None or int(i) in niveis]
    pecas = [] if t.get("sem_malha") else [p for p in medidas["pecas"] if niveis is None or _nivel(p["nome"]) in niveis]
    linha = {"arquivo": t["saida"], "engine": engine, "frente": t.get("frente", ""), **_no_jogo(medidas), "malhas": feito["malhas"],
             "triangulos": 0 if t.get("sem_malha") else sum(contas), "ossos": feito["ossos"],
             "materiais": sorted({m for p in pecas for m in p["materiais"]} - {"colisao"})}
    if t.get("animacoes"):
        linha["base"] = t["entrada"]
    return linha


def exportar(categorias=(), ids=(), engines=(), so_base=False):
    """Base, versões e conferência. Devolve quantas falhas houve."""
    engines = list(engines) or list(ferramentas.ENGINES)
    for e in engines:
        if e not in ferramentas.ENGINES:
            raise base.Aviso(f"não há engine `{e}`. Use " + ", ".join(ferramentas.ENGINES))
    ids = set(ids)
    if RELEVO in ids:
        raise base.Aviso("o relevo sai com a cidade em volta: `ucs recursos-mapa relevo`")
    escolhidas = _das_categorias(categorias, ids)
    tempo = esteira.cronometro()
    do_godot, de_fora = _separar(escolhidas, ids)
    if do_godot:
        esteira.exportar_base(pasta("base"), do_godot, sorted(ids))
        print(f"base pronta: {', '.join(do_godot)} ({tempo()})", flush=True)
    falhas = _adotar(de_fora)
    if de_fora:
        print(f"{len(de_fora) - len(falhas)} de {len(de_fora)} arquivo(s) de fora na base ({tempo()})", flush=True)
    _guardar_medidas(escolhidas, ids)
    if so_base:
        return _mostrar_falhas(falhas)
    falhas += versoes(escolhidas, ids, engines, tempo)
    for engine in engines:
        print(f"{engine}: {pacote.montar(engine)} ({tempo()})", flush=True)
    return _mostrar_falhas(falhas)


def versoes(categorias, ids, engines, tempo):
    """Da base para cada engine, com a conferência de quem não gravou. Devolve as falhas."""
    lista = trabalhos(categorias, ids, engines)
    feitos = esteira.converter([t for _, _, t in lista])
    falhas = [f"{_curto(f['saida'])}: {f['erro']}" for f in feitos if "erro" in f]
    paradas = list(falhas)
    print(f"{len(feitos) - len(paradas)} modelo(s) gravado(s) para {', '.join(engines)} ({tempo()})", flush=True)
    certos = [(e, m, t, f) for (e, m, t), f in zip(lista, feitos) if "erro" not in f]
    erros = esteira.conferir_medidas([_para_conferir(*c) for c in certos])
    falhas += [f"{_curto(a)}: {e}" for a, e in erros.items()]
    print(f"medidas conferidas pelo leitor do Godot: {len(certos) - len(erros)} certas, {len(erros)} com erro ({tempo()})", flush=True)
    vistos = esteira.validar_gltf([t["saida"] for _, _, t, _ in certos if t["saida"].endswith(".glb")])
    if vistos is None:
        print("validador da Khronos: não está instalado (ucs instalar-pipeline)")
    else:
        ruins = [v for v in vistos if v["erros"]]
        falhas += [f"{_curto(v['arquivo'])}: {v['mensagens'][0]['codigo']} {v['mensagens'][0]['texto']}" for v in ruins]
        print(f"validador da Khronos: {len(vistos) - len(ruins)} certos, {len(ruins)} com erro ({tempo()})", flush=True)
    return falhas


def _mostrar_falhas(falhas):
    for f in falhas:
        print("  " + base.cor("[falha]", "31"), f)
    return len(falhas)


def _curto(caminho):
    return Path(caminho).relative_to(base.RAIZ / SAIDA).as_posix()
