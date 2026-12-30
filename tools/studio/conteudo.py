"""O conteúdo que as três engines compartilham: IDs, números de jogabilidade, recursos e arquivos de dados.

Os CSV de Documentation/registry saem daqui (`ucs.py gerar`) a partir do que está no projeto: data/, src/ e assets/.
"""

import ast
import csv
import io
import json
import math
import re
import struct
from functools import lru_cache

import base
import codigo


def ler_csv(caminho):
    """Linhas de um CSV do registro, como dicionários; vazio se ainda não existe."""
    if not (base.RAIZ / caminho).is_file():
        return []
    return list(csv.DictReader(io.StringIO(base.ler(caminho))))


def texto_csv(colunas, linhas):
    saida = io.StringIO()
    escritor = csv.DictWriter(saida, colunas, lineterminator="\n", extrasaction="ignore")
    escritor.writeheader()
    escritor.writerows(linhas)
    return saida.getvalue()


# --- IDs ---
COLUNAS_ID = ("tipo", "id", "nome", "arquivo", "estado")
TIPOS = {
    "capitulo": "Capítulo da campanha", "missao": "Missão", "objetivo": "Objetivo de missão (missao/objetivo)",
    "dialogo": "Diálogo", "fala": "Fala com voz (nome do arquivo de áudio)", "cinematica": "Cinemática",
    "personagem": "Personagem com nome", "flag": "Escolha ou fato guardado na partida", "item": "Item de inventário",
    "evidencia": "Prova de um caso", "caso": "Caso do caderno", "deducao": "Pergunta de um caso",
    "operacao": "Operação da história", "vigia": "Vigia da história", "fuga": "Perseguição da história",
    "chamado": "Tipo de chamado da Central", "equipamento": "Equipamento de mão", "veiculo": "Modelo de veículo",
    "frota": "Veículo do quadro de chaves (fica na partida salva)",
    "oficio": "Ofício de quem trabalha na rua", "mercadoria": "O que se compra no comércio",
    "balcao": "Quem vende: tipo de loja, ofício de rua ou gente da história",
    "roupa": "Roupa à paisana de Ventura (fica na partida salva)", "cabelo": "Corte de cabelo (fica na partida salva)",
    "barba": "Barba (fica na partida salva)", "lugar": "Lugar no mapa", "bairro": "Bairro",
    "linha_onibus": "Linha de ônibus",
}


def _json_de(padrao):
    for caminho in base.arquivos():
        if base.casa(padrao, caminho):
            yield caminho, base.ler_json(caminho)


def _percorrer(valor):
    """Todos os dicionários dentro de um JSON."""
    if isinstance(valor, dict):
        yield valor
        for v in valor.values():
            yield from _percorrer(v)
    elif isinstance(valor, list):
        for v in valor:
            yield from _percorrer(v)


def _flags():
    """{flag: ({valores}, arquivo em que aparece primeiro)}: tudo que a história escreve na partida."""
    achadas = {}

    def anota(nome, valor, caminho):
        valores, _ = achadas.setdefault(nome, (set(), caminho))
        valores.add(json.dumps(valor, ensure_ascii=False).strip('"'))

    for padrao in ("data/missions/*.json", "data/dialogues/*.json", "data/cinematics/*.json",
                   "data/police/{operacoes,vigias,fugas}.json"):
        for caminho, dados in _json_de(padrao):
            for d in _percorrer(dados):
                if isinstance(d.get("set"), dict):
                    for nome, valor in d["set"].items():
                        anota(nome, valor, caminho)
                if d.get("action") == "set_flag":
                    anota(d["flag"], d.get("value", True), caminho)
    for caminho, dados in _json_de("data/police/{operacoes,fugas}.json"):
        for nome, d in dados.items():
            if isinstance(d, dict) and isinstance(d.get("flag"), str):
                achadas.setdefault(d["flag"], (set(), caminho))
    for caminho in codigo.scripts():
        if caminho.startswith("src/debug/"):
            continue
        for nome in re.findall(r'set_flag\("(\w+)"', base.ler(caminho)):
            anota(nome, True, caminho)
    return achadas


def ids_do_projeto():
    """[(tipo, id, nome, arquivo)] de tudo que tem identificador nos dados."""
    fora = []

    def soma(tipo, ident, nome, arquivo):
        fora.append((tipo, str(ident), " ".join(str(nome or "").split()), arquivo))

    for c, d in _json_de("data/narrative/chapters.json"):
        for x in d["chapters"]:
            soma("capitulo", x["id"], x["title"], c)
    for c, d in _json_de("data/missions/*.json"):
        soma("missao", d["id"], d["title"], c)
        for x in d["objectives"]:
            soma("objetivo", f"{d['id']}/{x['id']}", x.get("text", ""), c)
    for c, d in _json_de("data/dialogues/*.json"):
        for ident, x in d["dialogues"].items():
            soma("dialogo", ident, "", c)
            for fala in x["lines"].values():
                if fala.get("vo"):
                    soma("fala", fala["vo"], fala.get("speaker", ""), c)
    for c, d in _json_de("data/cinematics/*.json"):
        for ident in d["cinematics"]:
            soma("cinematica", ident, "", c)
    for c, d in _json_de("data/narrative/characters.json"):
        for ident, x in d["characters"].items():
            soma("personagem", ident, x.get("full_name") or x.get("name"), c)
    for ident, (valores, c) in sorted(_flags().items()):
        soma("flag", ident, "; ".join(sorted(valores)), c)
    for c, d in _json_de("data/items.json"):
        for ident, x in d["items"].items():
            soma("evidencia" if x.get("category") == "evidencia" else "item", ident, x["name"], c)
    for c, d in _json_de("data/narrative/analise.json"):
        for x in d["casos"]:
            soma("caso", x["id"], x["titulo"], c)
        for x in d["deducoes"]:
            soma("deducao", x["id"], x["pergunta"], c)
    for tipo, c, chave in (("operacao", "operacoes", None), ("vigia", "vigias", None), ("fuga", "fugas", None),
                           ("chamado", "chamados", "tipos"), ("equipamento", "equipamentos", "equipamentos")):
        for caminho, d in _json_de(f"data/police/{c}.json"):
            for ident, x in (d[chave] if chave else d).items():
                if not ident.startswith("_"):
                    soma(tipo, ident, x.get("titulo") or x.get("nome") or "", caminho)
    for c, d in _json_de("data/vehicles/modelos.json"):
        for ident, x in d.items():
            if not ident.startswith("_"):
                soma("veiculo", ident, x["name"], c)
    for c, d in _json_de("data/vehicles/garagem.json"):
        for x in d["frota"]:
            soma("frota", x["id"], x["nome"], c)
    for c, d in _json_de("data/economy/comercio.json"):
        for ident, x in d["itens"].items():
            soma("mercadoria", ident, x["nome"], c)
        for ident, x in d["balcoes"].items():
            soma("balcao", ident, x["pedir"], c)
    for c, d in _json_de("data/economy/roupa.json"):
        for tipo, chave in (("roupa", "roupas"), ("cabelo", "cabelos"), ("barba", "barbas")):
            for x in d[chave]:
                soma(tipo, x["id"], x["nome"], c)
    for c, d in _json_de("data/narrative/oficios.json"):
        for ident, x in d["oficios"].items():
            titulo = x["titulo"]
            soma("oficio", ident, titulo if isinstance(titulo, str) else " / ".join(dict.fromkeys(
                titulo.values() if isinstance(titulo, dict) else titulo)), c)
    for c, d in _json_de("data/world/*.json"):
        for x in d.get("districts", []) if isinstance(d, dict) else []:
            soma("bairro", x["id"], x["name"], c)
        for x in d.get("pois", []) if isinstance(d, dict) else []:
            soma("lugar", x["id"], x["name"], c)
        for x in d.get("linhas", []) if isinstance(d, dict) else []:
            soma("linha_onibus", x["id"], x["nome"], c)
    return fora


def gerar_ids():
    """O CSV de IDs. Um ID que sumiu dos dados não sai da lista: fica como aposentado, para não ser usado de novo."""
    atuais = {(t, i): dict(zip(COLUNAS_ID, (t, i, n, a, "ativo"))) for t, i, n, a in ids_do_projeto()}
    for antigo in ler_csv(base.IDS):
        chave = (antigo["tipo"], antigo["id"])
        if chave not in atuais:
            atuais[chave] = {**antigo, "estado": "aposentado"}
        elif not atuais[chave]["nome"]:      # sem nome nos dados (um diálogo, por exemplo): fica o escrito à mão
            atuais[chave]["nome"] = antigo["nome"]
    ordem = {t: n for n, t in enumerate(TIPOS)}
    linhas = sorted(atuais.values(), key=lambda l: (ordem.get(l["tipo"], 99), l["estado"] != "ativo"))
    return texto_csv(COLUNAS_ID, linhas)


# --- Números de jogabilidade ---
COLUNAS_VALOR = ("id", "sistema", "valor", "unidade", "descricao", "fonte")
_CONST = r"^\s*(?:static )?(?:const|var) %s\b\s*(?::[^=\n]*)?=\s*"


class _Conta(ast.NodeVisitor):
    """Faz a conta de uma constante escrita em GDScript simples: números, listas, dicionários e vetores."""

    def __init__(self, texto_do_arquivo):
        self.arquivo = texto_do_arquivo

    def generic_visit(self, no):
        raise base.Aviso(f"não sei ler esta constante: {ast.dump(no)[:80]}")

    def visit_Expression(self, no):
        return self.visit(no.body)

    def visit_Constant(self, no):
        return no.value

    def visit_Name(self, no):
        return constante(self.arquivo, no.id)

    def visit_List(self, no):
        return [self.visit(e) for e in no.elts]

    visit_Tuple = visit_List

    def visit_Dict(self, no):
        return {self.visit(k) if not isinstance(k, ast.Attribute) else k.attr: self.visit(v) for k, v in zip(no.keys, no.values)}

    def visit_UnaryOp(self, no):
        v = self.visit(no.operand)
        return -v if isinstance(no.op, ast.USub) else v

    def visit_BinOp(self, no):
        a, b = self.visit(no.left), self.visit(no.right)
        return {ast.Add: lambda: a + b, ast.Sub: lambda: a - b, ast.Mult: lambda: a * b, ast.Div: lambda: a / b,
                ast.BitOr: lambda: a | b}[type(no.op)]()

    def visit_Call(self, no):
        nome = getattr(no.func, "id", "")
        partes = [self.visit(a) for a in no.args]
        if nome == "deg_to_rad":
            return partes[0]      # o registro guarda em graus
        if nome in ("Vector2", "Vector2i", "Vector3", "Vector3i", "Color", "PackedFloat32Array"):
            return partes
        return self.generic_visit(no)

    def visit_Attribute(self, no):
        if no.attr == "INF":
            return math.inf
        return self.generic_visit(no)


def _ate_fechar(texto):
    """O começo de `texto` até o fim da expressão (colchetes equilibrados), sem comentários."""
    fora, nivel, i, aspas = [], 0, 0, False
    while i < len(texto):
        c = texto[i]
        if aspas:
            fora.append(c)
            if c == "\\":
                i += 1
                fora.append(texto[i])
            elif c == '"':
                aspas = False
        elif c == '"':
            aspas = True
            fora.append(c)
        elif c == "#":
            while i < len(texto) and texto[i] != "\n":
                i += 1
            continue
        elif c == "\n" and nivel == 0:
            break
        else:
            nivel += (c in "([{") - (c in ")]}")
            fora.append(" " if c == "\n" else c)
        i += 1
    return "".join(fora).strip()


@lru_cache(maxsize=None)
def constante(texto, nome):
    achado = re.search(_CONST % re.escape(nome), texto, re.M)
    if not achado:
        raise base.Aviso(f"constante {nome} não encontrada")
    expressao = _ate_fechar(texto[achado.end():])
    expressao = re.sub(r"\btrue\b", "True", re.sub(r"\bfalse\b", "False", re.sub(r"\bnull\b", "None", expressao)))
    return _Conta(texto).visit(ast.parse(expressao, mode="eval"))


def valor_da_fonte(fonte):
    """`src/x.gd:CONST`, `src/x.gd:CONST.chave.0` ou `data/x.json:chave.chave` → o valor que está lá agora."""
    caminho, _, trilha = fonte.partition(":")
    passos = trilha.split(".")
    if caminho.endswith(".json"):
        atual = base.ler_json(caminho)
    else:
        atual = constante(base.ler(caminho), passos.pop(0))
    for p in passos:
        try:
            atual = atual[int(p)] if isinstance(atual, list) else atual[p]
        except (KeyError, IndexError, ValueError, TypeError) as erro:
            raise base.Aviso(f"{fonte}: não achei `{p}`") from erro
    return atual


def escrever_valor(v):
    if isinstance(v, bool):
        return "sim" if v else "não"
    if isinstance(v, (int, float)):
        return f"{round(v, 4):g}" if abs(v) < 100000 else str(int(v))
    if isinstance(v, list):
        return "; ".join(escrever_valor(x) for x in v)
    if isinstance(v, dict):
        return "; ".join(f"{k} {escrever_valor(x)}" for k, x in v.items()) or "nada"
    return str(v)


def gerar_valores():
    linhas = ler_csv(base.VALORES)
    for l in linhas:
        l["valor"] = escrever_valor(valor_da_fonte(l["fonte"]))
    return texto_csv(COLUNAS_VALOR, linhas)


# --- Recursos (sons, imagens, fontes, sombreadores) ---
COLUNAS_RECURSO = ("arquivo", "tipo", "kb", "medida", "origem", "licenca", "estado", "observacao")
# De onde vem e com que licença, por pasta. Um recurso de fora do projeto precisa de linha própria no CSV.
ORIGENS = [
    ("assets/audio/vo/**", "voz", "gravação própria", "do projeto", "final"),
    ("assets/audio/*.ogg", "som", "tools/audio/gen_audio.py", "do projeto", "final"),
    ("assets/vehicles/*.png", "textura", "tools/vehicles/gen_liveries.py", "do projeto", "final"),
    ("assets/fonts/Barlow*.woff2", "fonte", "The Barlow Project Authors (github.com/jpt/barlow)", "SIL OFL 1.1 (assets/fonts/OFL-Barlow.txt)", "final"),
    ("assets/fonts/OFL-*.txt", "licença", "texto da licença da fonte", "—", "final"),
    ("shaders/*.{gdshader,gdshaderinc}", "sombreador", "escrito no projeto", "do projeto", "só na versão Godot"),
    ("icon.svg", "imagem", "desenhado no projeto", "do projeto", "final"),
]


def medida(caminho):
    """Duração e taxa de um OGG, tamanho de um PNG, linhas de um sombreador."""
    if caminho.endswith(".png"):
        cabeca = (base.RAIZ / caminho).read_bytes()[:24]
        return "%d×%d px" % struct.unpack(">II", cabeca[16:24])
    if caminho.endswith(".ogg"):
        bruto = (base.RAIZ / caminho).read_bytes()
        i = bruto.find(b"\x01vorbis")
        if i < 0:
            return "?"
        canais, taxa = struct.unpack("<BI", bruto[i + 11:i + 16])
        fim = bruto.rfind(b"OggS")
        amostras = struct.unpack("<q", bruto[fim + 6:fim + 14])[0]
        return f"{amostras / taxa:.2f} s, {taxa} Hz, {'estéreo' if canais == 2 else 'mono'}"
    if caminho.endswith((".gdshader", ".gdshaderinc")):
        return f"{base.ler(caminho).count(chr(10))} linhas"
    return ""


ESTADOS_RECURSO = ("final", "provisorio", "aprovar", "só na versão Godot")


def gerar_recursos():
    """Inventário de tudo que está em assets/ e shaders/. As colunas escritas à mão (origem em diante) ficam."""
    antigos = {l["arquivo"]: l for l in ler_csv(base.RECURSOS)}
    linhas = []
    for c in base.arquivos():
        if not (c.startswith(("assets/", "shaders/")) or c == "icon.svg") or c.endswith((".import", ".uid")):
            continue
        linha = {"arquivo": c, "tipo": "?", "origem": "?", "licenca": "?", "estado": "?", "observacao": ""}
        for padrao, tipo, origem, licenca, estado in ORIGENS:
            if base.casa(padrao, c):
                linha.update(tipo=tipo, origem=origem, licenca=licenca, estado=estado)
                break
        for k in ("tipo", "origem", "licenca", "estado", "observacao"):
            if antigos.get(c, {}).get(k) not in (None, "", "?"):
                linha[k] = antigos[c][k]
        linha["kb"] = f"{(base.RAIZ / c).stat().st_size / 1024:.1f}"
        linha["medida"] = medida(c)
        linhas.append(linha)
    return texto_csv(COLUNAS_RECURSO, linhas)


# --- Arquivos de dados ---
COLUNAS_CONTEUDO = ("arquivo", "sistema", "conteudo", "portabilidade", "observacao")
PORTABILIDADES = {
    "total": "Qualquer engine lê como está.",
    "converter": "Vale nas três, com posições, ângulos ou cores convertidos.",
    "parcial": "Uma parte vale nas três; o resto é receita do gerador da versão Godot.",
    "godot": "Só a versão Godot usa: as outras recebem o resultado (malha, imagem) já pronto.",
}


# --- Trechos gerados dentro dos documentos ---
MARCA = re.compile(r"(<!-- gerado: ([a-z_]+)((?: [^\s>]+)*) -->\n)(.*?)(<!-- fim -->)", re.S)


def _tabela_md(cabecalho, linhas):
    fora = ["| " + " | ".join(cabecalho) + " |", "|" + "---|" * len(cabecalho)]
    fora += ["| " + " | ".join(str(c).replace("|", "\\|") for c in l) + " |" for l in linhas]
    return "\n".join(fora) + "\n"


def trecho(tipo, argumentos):
    """O texto de um trecho gerado. Quem chama: `ucs.py gerar` (escreve) e `ucs.py conferir` (compara)."""
    import registro
    if tipo == "valores":
        linhas = [l for l in ler_csv(base.VALORES) if any(l["id"].startswith(a) for a in argumentos)]
        return _tabela_md(("O quê", "Valor", "ID", "Fonte"),
                          [(l["descricao"], f"{l['valor']} {l['unidade']}".strip(), f"`{l['id']}`", f"`{l['fonte']}`") for l in linhas])
    if tipo == "sistemas":
        linhas = [s for s in registro.sistemas().values() if any(s["id"].startswith(a) for a in argumentos)]
        return _tabela_md(("Sistema", "Estado", "O que faz", "Cuida"),
                          [(f"`{s['id']}` {s['nome']}", s["estado"], s["resumo"], s["responsavel"]) for s in linhas])
    if tipo == "faltas":
        linhas = [s for s in registro.sistemas().values() if s["estado"] != "pronto"]
        return _tabela_md(("Sistema", "Estado", "O que falta"), [(f"`{s['id']}` {s['nome']}", s["estado"], s["falta"]) for s in linhas])
    if tipo == "ids":
        linhas = [l for l in ler_csv(base.IDS) if l["tipo"] == argumentos[0] and l["estado"] == "ativo"]
        return _tabela_md(("ID", "Nome"), [(f"`{l['id']}`", l["nome"]) for l in linhas])
    if tipo == "contagem_ids":
        linhas = ler_csv(base.IDS)
        return _tabela_md(("Tipo", "O que é", "Quantos"), [
            (f"`{t}`", d, sum(1 for l in linhas if l["tipo"] == t and l["estado"] == "ativo")) for t, d in TIPOS.items()])
    if tipo == "catalogo_veiculos":
        numero = lambda n, casas=0: "—" if n is None else f"{n:,.{casas}f}".translate(str.maketrans(",.", ".,"))      # noqa: E731
        return _tabela_md(("Modelo", "ID", "Massa (kg)", "0–50 km/h (s)", "0–100 km/h (s)", "Máxima (km/h)", "Freada de 50 (m)"), [
            (f"{m['name']} ({m['type']})", f"`{i}`", numero(m["mechanics"]["mass"]), numero(m["tested"]["to_50"], 1), numero(m["tested"].get("to_100"), 1),
             numero(m["tested"]["top"]), numero(m["tested"]["stop_50"], 1)) for i, m in base.ler_json("data/vehicles/modelos.json").items()])
    if tipo == "conteudo":
        return _tabela_md(("Arquivo", "O que tem", "Portabilidade", "Observação"),
                          [(f"`{l['arquivo']}`", l["conteudo"], l["portabilidade"], l["observacao"]) for l in ler_csv(base.CONTEUDO)])
    if tipo == "recursos":
        grupos = {}
        for l in ler_csv(base.RECURSOS):
            g = grupos.setdefault((l["tipo"], l["origem"], l["licenca"], l["estado"]), [0, 0.0])
            g[0] += 1
            g[1] += float(l["kb"])
        return _tabela_md(("Tipo", "Quantos", "Tamanho", "Origem", "Licença", "Estado"),
                          [(t, n, f"{kb:.0f} KB" if kb < 1024 else f"{kb / 1024:.1f} MB", o, li, e) for (t, o, li, e), (n, kb) in grupos.items()])
    if tipo == "agentes":
        import areas
        a = areas.atuais()
        return _tabela_md(("Agente", "Skill", "Responsabilidade"),
                          [(f"`{n}`", f"`{d['skill']}`" if d["skill"] else "—", d["papel"]) for n, d in a.agentes.items()])
    if tipo == "aparelhos":
        import desempenho
        return _tabela_md(("Classe", "Referência", "Perfil", "Tela", "Quadros por segundo", "Memória do jogo", "Memória de vídeo",
                           "Desenhos por quadro", "Triângulos por quadro", "Abrir"), desempenho.linhas_das_classes())
    if tipo == "biblioteca":
        import recursos
        return _tabela_md(("Categoria", "Pasta", "Recursos", "Origem", "Estado", "Triângulos (nível completo)"), recursos.linhas_das_categorias())
    if tipo.startswith("mcp_"):
        import mcps
        if tipo == "mcp_ferramentas":
            return _tabela_md(("Ferramenta", "O que faz", "Campos", "Muda", "Pergunta antes"), mcps.linhas_do_servidor())
        if tipo == "mcp_conectores":
            return _tabela_md(("Conector", "Para quê", "Situação", "Como entra"), mcps.linhas_dos_conectores())
        if tipo == "mcp_fichas":
            return mcps.fichas()
    if tipo.startswith("ferramentas_"):
        import ferramentas
        if tipo == "ferramentas_matriz":
            return _tabela_md(("Ferramenta", *ferramentas.ENGINES.values(), "Versão", "Custo", "Licença", "Classe", "Situação"),
                              ferramentas.linhas_da_matriz(argumentos[0]))
        if tipo == "ferramentas_proveito":
            return _tabela_md(("Ferramenta", "O que dá ao UCS", "O que limita", "O que já foi provado"),
                              ferramentas.linhas_de_proveito(argumentos[0]))
        if tipo == "ferramentas_uso":
            return _tabela_md(("Ferramenta", "Como se usa no UCS"), ferramentas.linhas_de_uso(argumentos[0]))
        if tipo == "ferramentas_classes":
            return _tabela_md(("Classe", "Quer dizer", "Quais"), ferramentas.linhas_das_classes())
        if tipo == "ferramentas_assuntos":
            return _tabela_md(("Assunto", "O que é", "Comece por"), ferramentas.linhas_dos_assuntos())
    raise base.Aviso(f"trecho gerado desconhecido: {tipo}")


def documentos():
    return [c for c in base.arquivos() if c.endswith(".md") and (c.startswith(("Documentation/", ".claude/", "library/", "engines/")) or c in ("CLAUDE.md", "README.md"))]


def com_trechos(texto):
    return MARCA.sub(lambda m: m.group(1) + trecho(m.group(2), m.group(3).split()) + m.group(5), texto)


def gerar():
    """Refaz tudo que sai do projeto. Devolve os arquivos que mudaram."""
    import recursos
    mudou = []
    for caminho, feito in ((base.IDS, gerar_ids), (base.VALORES, gerar_valores), (base.RECURSOS, gerar_recursos), (base.PLANILHA, recursos.planilha)):
        if base.gravar(caminho, feito()):
            mudou.append(caminho)
    base.arquivos.cache_clear()
    for caminho in documentos():
        texto = base.ler(caminho)
        if "<!-- gerado:" in texto and base.gravar(caminho, com_trechos(texto)):
            mudou.append(caminho)
    return mudou
