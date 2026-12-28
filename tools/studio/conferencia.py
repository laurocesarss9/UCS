"""Conferências do estúdio: o registro, os documentos, os IDs e o código dizem a mesma coisa?

Cada conferência devolve uma lista de (gravidade, onde, mensagem). `erro` reprova; `aviso` é para olhar.
Nada aqui abre o Godot: roda em segundos, em qualquer máquina com Python e git.
"""

import json
import re
from fnmatch import fnmatchcase

import areas
import base
import codigo
import conteudo
import defeitos
import ferramentas
import laboratorio
import mcps
import projetos
import recursos as biblioteca
import registro

SKILLS = ("game-architect", "level-designer", "gameplay-programmer", "npc-ai", "mission-designer", "environment-artist",
          "optimization", "qa-testing", "game-tools-integrator")
SECOES_DA_SKILL = ("Descrição da especialidade", "Quando usar", "Procedimentos de trabalho", "Padrões de qualidade",
                   "Ferramentas recomendadas", "Limitações", "Critérios de conclusão")
DOCUMENTOS = ("GDD.md", "TECHNICAL_DESIGN.md", "WORLD_BIBLE.md", "STORY_BIBLE.md", "MAP_DESIGN.md", "GAMEPLAY_SYSTEMS.md",
              "ASSET_DATABASE.md", "DEVELOPMENT_ROADMAP.md", "CROSS_PLATFORM.md", "TESTING_GUIDE.md", "TOOLS_ECOSYSTEM.md",
              "ASSET_PIPELINE.md", "MCP_INTEGRATIONS.md", "MCP_ARCHITECTURE.md", "CONNECTOR_SECURITY.md", "UCS_DEVELOPMENT_MCP.md")
MAX_LINHAS_SCRIPT = 1200
MAX_LINHAS_CLAUDE = 200
MAX_LINHAS_SKILL = 500

# O que já era assim quando a regra nasceu. Diminuir esta lista é bom; aumentar, só com motivo.
CAMADAS_ACEITAS = {
    ("src/world/layout/plan_layout.gd", "PieceBuilder"), ("src/world/layout/shop_layout.gd", "ShopBuilder"),
    ("src/world/layout/walk_lines.gd", "BusShelter"), ("src/world/layout/yard_layout.gd", "YardProps"),
}
REPETIDOS_ACEITOS = 2


def _existe(caminho):
    return (base.RAIZ / caminho).exists()


# --- Registro de sistemas ---
def sistemas():
    fora = []
    onde = base.SISTEMAS
    mapa = registro.sistemas()
    ids = [s["id"] for s in base.ler_json(base.SISTEMAS)["sistemas"]]
    for i in {i for i in ids if ids.count(i) > 1}:
        fora.append(("erro", onde, f"{i}: ID repetido"))
    for s in mapa.values():
        def falha(mensagem, gravidade="erro"):
            fora.append((gravidade, onde, f"{s['id']}: {mensagem}"))      # noqa: B023
        for campo in ("nome", "estado", "responsavel", "resumo"):
            if not s.get(campo):
                falha(f"falta `{campo}`")
        if s.get("estado") not in registro.ESTADOS:
            falha(f"estado `{s.get('estado')}` não existe (use {', '.join(registro.ESTADOS)})")
        if s.get("responsavel") not in areas.atuais().agentes:
            falha(f"responsável `{s.get('responsavel')}` não é um agente de areas.json")
        if s["estado"] == "pronto" and s.get("falta"):
            falha("está `pronto`, mas tem `falta`: ou é parcial, ou a falta já foi resolvida")
        if s["estado"] != "pronto" and not s.get("falta"):
            falha("não está pronto e não diz o que falta")
        if s["estado"] != "planejado" and not (s.get("testes") or s.get("conferir")):
            falha("não tem teste nem diz como conferir")
        if s["estado"] != "planejado" and s.get("depende"):
            falha("`depende` é só para sistemas planejados: aqui a dependência sai do código")
        for t in s.get("testes", []):
            if t not in registro.etapas():
                falha(f"a etapa `{t}` não existe em {base.BATERIA}")
        for d in s.get("depende", []):
            if d not in mapa:
                falha(f"depende de `{d}`, que não existe")
        for padrao in s.get("codigo", []) + s.get("dados", []):
            if not any(base.casa(padrao, a) for a in base.arquivos()):
                falha(f"`{padrao}` não casa com nenhum arquivo")
        for alvo in s.get("documentos", []):
            problema = _alvo_ruim(alvo, "")
            if problema:
                falha(f"documento `{alvo}`: {problema}")
    donos = registro._donos_de_script()
    for c in codigo.scripts():
        quantos = donos.get(c, [])
        if not quantos:
            fora.append(("erro", c, "script sem sistema: ponha em `codigo` de um sistema de systems.json"))
        elif len(quantos) > 1:
            fora.append(("erro", c, "script em mais de um sistema: " + ", ".join(quantos)))
    usadas = {t for s in mapa.values() for t in s.get("testes", [])}
    for t in registro.etapas():
        if t not in usadas:
            fora.append(("erro", base.BATERIA, f"a etapa `{t}` não é de nenhum sistema"))
    return fora


# --- Áreas e agentes ---
def frente(texto):
    """O cabeçalho YAML de uma Skill ou agente, no formato simples que usamos: chave: valor e listas com traço."""
    achado = re.match(r"\A---\n(.*?)\n---\n", texto, re.S)
    if not achado:
        return None
    dados, chave = {}, None
    for linha in achado.group(1).split("\n"):
        item = re.match(r"^\s+- (.+)$", linha)
        par = re.match(r"^([\w-]+):\s*(.*)$", linha)
        if item and chave:
            if not isinstance(dados[chave], list):
                dados[chave] = []
            dados[chave].append(item.group(1).strip().strip("\"'"))
        elif par:
            chave = par.group(1)
            dados[chave] = par.group(2).strip().strip("\"'")
        elif linha.startswith("  ") and chave and isinstance(dados[chave], str):
            dados[chave] = (dados[chave].rstrip(">-|") + " " + linha.strip()).strip()
    return dados


def equipe():
    fora = []
    mapa = areas.atuais()
    nomes = set(mapa.agentes) | set(mapa.grupos)
    for r in mapa.regras:
        if r["dono"] not in mapa.agentes:
            fora.append(("erro", base.AREAS, f"{r['caminho']}: dono `{r['dono']}` não existe"))
        for t in r.get("tambem", []):
            if t not in nomes:
                fora.append(("erro", base.AREAS, f"{r['caminho']}: `{t}` não é agente nem grupo"))
        if not any(areas._casa(r["caminho"], a) for a in base.arquivos()) and "/vo/" not in r["caminho"]:
            fora.append(("aviso", base.AREAS, f"a regra `{r['caminho']}` não casa com nenhum arquivo"))
    for nome, dados in mapa.agentes.items():
        caminho = f".claude/agents/{nome}.md"
        if not _existe(caminho):
            fora.append(("erro", caminho, "o agente está em areas.json, mas não tem definição"))
            continue
        cabeca = frente(base.ler(caminho))
        if cabeca is None:
            fora.append(("erro", caminho, "sem cabeçalho entre `---` na primeira linha"))
            continue
        if cabeca.get("name") != nome:
            fora.append(("erro", caminho, f"`name` é `{cabeca.get('name')}`, devia ser `{nome}`"))
        if not 40 <= len(cabeca.get("description", "")) <= 1024:
            fora.append(("erro", caminho, "`description` precisa ter de 40 a 1024 caracteres"))
        if cabeca.get("model", "inherit") != "inherit":
            fora.append(("erro", caminho, "`model` deve ser `inherit`: quem escolhe o modelo é quem usa"))
        if dados["skill"] and dados["skill"] not in cabeca.get("skills", []):
            fora.append(("erro", caminho, f"não carrega a Skill `{dados['skill']}`"))
    for caminho in base.arquivos():
        achado = re.match(r"\.claude/agents/([^/]+)\.md$", caminho)
        if achado and achado.group(1) not in mapa.agentes:
            fora.append(("erro", caminho, "agente que não está em areas.json: sem área definida"))
    for nome in SKILLS:
        fora += _skill(nome)
    fora += _configuracao()
    if _existe("CLAUDE.md"):
        quantas = base.ler("CLAUDE.md").count("\n") + 1
        if quantas > MAX_LINHAS_CLAUDE:
            fora.append(("erro", "CLAUDE.md", f"tem {quantas} linhas; o limite é {MAX_LINHAS_CLAUDE} (entra em toda conversa)"))
    else:
        fora.append(("erro", "CLAUDE.md", "não existe"))
    return fora


def _skill(nome):
    fora = []
    caminho = f".claude/skills/{nome}/SKILL.md"
    if not _existe(caminho):
        return [("erro", caminho, "não existe")]
    texto = base.ler(caminho)
    cabeca = frente(texto)
    if cabeca is None:
        return [("erro", caminho, "sem cabeçalho entre `---` na primeira linha")]
    if cabeca.get("name") != nome:
        fora.append(("erro", caminho, f"`name` é `{cabeca.get('name')}`, devia ser `{nome}`"))
    descricao = cabeca.get("description", "")
    if not 80 <= len(descricao) <= 1024 or "<" in descricao or ">" in descricao:
        fora.append(("erro", caminho, "`description` precisa ter de 80 a 1024 caracteres, sem < nem >"))
    titulos = re.findall(r"^## (.+)$", texto, re.M)
    if tuple(titulos) != SECOES_DA_SKILL:
        fora.append(("erro", caminho, "as seções devem ser, nesta ordem: " + "; ".join(SECOES_DA_SKILL)))
    if texto.count("\n") > MAX_LINHAS_SKILL:
        fora.append(("erro", caminho, f"passa de {MAX_LINHAS_SKILL} linhas: leve o detalhe para references/"))
    return fora


def _configuracao():
    caminho = ".claude/settings.json"
    if not _existe(caminho):
        return [("erro", caminho, "não existe: sem ele o cadeado das áreas não funciona")]
    fora = []
    dados = base.ler_json(caminho)
    ganchos = json.dumps(dados.get("hooks", {}).get("PreToolUse", []))
    if "guarda.py" not in ganchos:
        fora.append(("erro", caminho, "o cadeado (tools/studio/guarda.py) não está ligado em hooks.PreToolUse"))
    if dados.get("worktree", {}).get("baseRef") != "head":
        fora.append(("erro", caminho, "worktree.baseRef deve ser `head`: senão o agente isolado parte da main, sem o trabalho atual"))
    if dados.get("agent"):
        fora.append(("erro", caminho, "`agent` fixo troca as instruções de toda conversa: o Diretor é chamado quando se quer"))
    return fora + _servidor_vigiado(caminho, dados)


def _servidor_vigiado(caminho, dados):
    """As ferramentas do servidor MCP que escrevem no projeto passam pelo cadeado e nunca vêm liberadas no arquivo."""
    import servicos      # noqa: PLC0415 (ele importa este módulo: na hora do uso os dois já estão prontos)
    vigia = [g.get("matcher", "") for g in dados.get("hooks", {}).get("PreToolUse", []) if "guarda.py" in json.dumps(g)]
    fora = []
    for nome in (f"mcp__{mcps.DO_PROJETO}__{n}" for n, f in servicos.TODAS.items() if f.muda):
        if not any(re.search(m, nome) for m in vigia):
            fora.append(("erro", caminho, f"`{nome}` escreve no projeto e o cadeado não a vê: ponha-a no `matcher` dele"))
        for regra in dados.get("permissions", {}).get("allow", ()):
            if fnmatchcase(nome, regra) or regra == f"mcp__{mcps.DO_PROJETO}":
                fora.append(("erro", caminho, f"`{regra}` libera sem perguntar `{nome}`, que escreve no projeto"))
    return fora


# --- Conteúdo compartilhado ---
PREFIXOS = {"missao": r"m\d\d_\w+", "dialogo": r"dlg_\w+", "cinematica": r"cin_\w+", "evidencia": r"ev_\w+",
            "fala": r"m\d\d_[a-z]+_\d{3}[a-z]?|[a-z]\w*", "objetivo": r"m\d\d_\w+/\w+"}


def ids():
    fora, vistos = [], set()
    for tipo, ident, _, arquivo in conteudo.ids_do_projeto():
        if (tipo, ident) in vistos:
            fora.append(("erro", arquivo, f"{tipo} `{ident}`: ID repetido"))
        vistos.add((tipo, ident))
        if not re.fullmatch(PREFIXOS.get(tipo, r"[a-z0-9_]+"), ident):
            fora.append(("erro", arquivo, f"{tipo} `{ident}`: fora do padrão de nome (minúsculas, sem acento, com _)"))
    antigos = {(l["tipo"], l["id"]): l for l in conteudo.ler_csv(base.IDS)}
    for chave, l in antigos.items():
        if l["estado"] == "aposentado" and chave in vistos:
            fora.append(("erro", base.IDS, f"{chave[0]} `{chave[1]}`: ID aposentado não volta (partidas salvas e outras engines ainda o "
                         "conhecem com o sentido antigo)"))
        if l["estado"] == "ativo" and chave not in vistos:
            fora.append(("erro", base.IDS, f"{chave[0]} `{chave[1]}` sumiu dos dados: foi renomeado? Se a saída for de propósito, "
                         "rode `ucs.py gerar` para aposentar o ID"))
    fora += _em_dia(base.IDS, conteudo.gerar_ids)
    return fora


def _em_dia(caminho, gerador):
    try:
        novo = gerador()
    except base.Aviso as erro:
        return [("erro", caminho, str(erro))]
    if not _existe(caminho) or base.ler(caminho) != novo:
        return [("erro", caminho, "desatualizado: rode `python3 tools/studio/ucs.py gerar`")]
    return []


def numeros():
    fora = []
    linhas = conteudo.ler_csv(base.VALORES)
    ids_ = [l["id"] for l in linhas]
    for i in {i for i in ids_ if ids_.count(i) > 1}:
        fora.append(("erro", base.VALORES, f"{i}: ID repetido"))
    for l in linhas:
        if l["sistema"] not in registro.sistemas():
            fora.append(("erro", base.VALORES, f"{l['id']}: sistema `{l['sistema']}` não existe"))
        if not l["descricao"]:
            fora.append(("erro", base.VALORES, f"{l['id']}: sem descrição"))
    return fora + _em_dia(base.VALORES, conteudo.gerar_valores)


def recursos():
    fora = []
    for l in conteudo.ler_csv(base.RECURSOS):
        if "?" in (l["tipo"], l["origem"], l["licenca"], l["estado"]):
            fora.append(("erro", base.RECURSOS, f"{l['arquivo']}: diga de onde veio e com que licença (colunas origem e licenca)"))
        elif l["estado"] not in conteudo.ESTADOS_RECURSO:
            fora.append(("erro", base.RECURSOS, f"{l['arquivo']}: estado `{l['estado']}` não existe (use {', '.join(conteudo.ESTADOS_RECURSO)})"))
    fora += _em_dia(base.RECURSOS, conteudo.gerar_recursos)
    linhas = conteudo.ler_csv(base.CONTEUDO)
    for l in linhas:
        if l["portabilidade"] not in conteudo.PORTABILIDADES:
            fora.append(("erro", base.CONTEUDO, f"{l['arquivo']}: portabilidade `{l['portabilidade']}` não existe"))
        if l["sistema"] not in registro.sistemas():
            fora.append(("erro", base.CONTEUDO, f"{l['arquivo']}: sistema `{l['sistema']}` não existe"))
        if not any(base.casa(l["arquivo"], a) for a in base.arquivos()):
            fora.append(("erro", base.CONTEUDO, f"{l['arquivo']}: não existe"))
    for a in base.arquivos():
        if a.startswith("data/") and a.endswith(".json"):
            if not any(base.casa(l["arquivo"], a) for l in linhas):
                fora.append(("erro", a, f"arquivo de dados fora de {base.CONTEUDO}: as outras engines não saberão dele"))
            if not registro.sistemas_de(a):
                fora.append(("erro", a, "arquivo de dados que não é de nenhum sistema"))
    return fora


# --- GDD e roadmap ---
def planejamento():
    fora = []
    mapa, donos = registro.sistemas(), areas.atuais().agentes
    todos = registro.requisitos()
    if not todos:
        fora.append(("erro", base.GDD, "sem tabela de requisitos"))
    for ident, linhas in todos.items():
        if len(linhas) > 1:
            fora.append(("erro", base.GDD, f"{ident}: requisito repetido"))
        r = linhas[0]
        if r["estado"] not in registro.ESTADOS:
            fora.append(("erro", base.GDD, f"{ident}: estado `{r['estado']}` não existe"))
        estados = []
        for s in r["sistemas"]:
            if s not in mapa:
                fora.append(("erro", base.GDD, f"{ident}: sistema `{s}` não existe"))
            else:
                estados.append(mapa[s]["estado"])
        if not r["sistemas"]:
            fora.append(("erro", base.GDD, f"{ident}: nenhum sistema responde por ele"))
        if r["estado"] == "pronto" and any(e != "pronto" for e in estados):
            fora.append(("erro", base.GDD, f"{ident}: está `pronto`, mas depende de sistema que não está"))
        if r["estado"] == "planejado" and estados and all(e == "pronto" for e in estados):
            fora.append(("erro", base.GDD, f"{ident}: está `planejado`, mas todos os sistemas dele estão prontos"))
        if (r["estado"] == "pronto") != (r["falta"] in ("", "—", "-")):
            fora.append(("erro", base.GDD, f"{ident}: `Falta` só fica vazia (—) quando o requisito está pronto"))
    lista = registro.tarefas()
    texto = base.ler(base.ROADMAP) if _existe(base.ROADMAP) else ""
    ids_ = [t["id"] for t in lista]
    if not lista:
        fora.append(("erro", base.ROADMAP, "sem tabela de tarefas"))
    for t in lista:
        def falha(mensagem, gravidade="erro"):
            fora.append((gravidade, f"{base.ROADMAP}:{t['linha']}", f"{t['id']}: {mensagem}"))      # noqa: B023
        if ids_.count(t["id"]) > 1:
            falha("ID repetido")
        if t["estado"] not in registro.ESTADOS_TAREFA:
            falha(f"estado `{t['estado']}` não existe (use {', '.join(registro.ESTADOS_TAREFA)})")
        for d in t["depende"]:
            if d not in ids_:
                falha(f"depende de `{d}`, que não está no roadmap")
        for s in t["sistemas"]:
            if s not in mapa:
                falha(f"sistema `{s}` não existe")
        for r in t["requisitos"]:
            if r not in todos:
                falha(f"requisito `{r}` não está no GDD")
        for a in t["responsavel"]:
            if a not in donos:
                falha(f"responsável `{a}` não é um agente")
        if t["estado"] in ("em andamento", "a fazer"):
            if not t["responsavel"]:
                falha("sem responsável")
            detalhe = registro.secao(texto, f"{t['id']} ")
            if "Pronto quando" not in detalhe:
                falha("falta a seção com os critérios (`### " + t["id"] + " — …`, com **Pronto quando**)")
        if t["estado"] == "feito":
            for s in t["sistemas"]:
                if s in mapa and mapa[s]["estado"] == "planejado":
                    falha(f"está `feito`, mas o sistema `{s}` ainda está como planejado")
    fora += _ciclos(lista)
    abertas = [t for t in lista if t["estado"] in registro.ABERTAS]
    cobertos = {r for t in abertas for r in t["requisitos"]}
    cuidados = {s for t in abertas for s in t["sistemas"]}
    for ident, linhas in todos.items():
        if linhas[0]["estado"] != "pronto" and ident not in cobertos:
            fora.append(("erro", base.ROADMAP, f"o requisito {ident} não está pronto e nenhuma tarefa aberta cuida dele"))
    for s in mapa.values():
        if s["estado"] != "pronto" and s["id"] not in cuidados:
            fora.append(("erro", base.ROADMAP, f"o sistema `{s['id']}` não está pronto e nenhuma tarefa aberta cuida dele"))
    return fora


def _ciclos(lista):
    depende = {t["id"]: t["depende"] for t in lista}
    fora = []
    for inicio in depende:
        vistos, fila = set(), list(depende[inicio])
        while fila:
            atual = fila.pop()
            if atual == inicio:
                fora.append(("erro", base.ROADMAP, f"{inicio}: depende dela mesma, por um círculo"))
                break
            if atual not in vistos:
                vistos.add(atual)
                fila += depende.get(atual, [])
    return fora


# --- Documentos ---
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)")
CAMINHO = re.compile(r"`((?:src|data|tests|tools|docs|Documentation|shaders|assets|scenes|library|engines|\.claude)/[^`\s]*)`( \(novo\))?")
COMANDO = re.compile(r"(?:`ucs|ucs\.py) ([a-z][a-z-]*)([^`\n]*)")
DE_FORA = (".claude/worktrees", ".claude/autorizacoes.json", ".claude/settings.local.json", "assets/audio/vo", "assets/models", "library/privado")


def ancora(titulo):
    """O nome que o GitHub dá a um título."""
    limpo = re.sub(r"[`*]", "", titulo.strip().lower())
    return re.sub(r"[^\w\- ]", "", limpo).replace(" ", "-")


def ancoras(caminho):
    vistas, fora = {}, set()
    dentro = False
    for linha in base.ler(caminho).split("\n"):
        if linha.startswith("```"):
            dentro = not dentro
        achado = None if dentro else re.match(r"^#{1,6} (.+?)\s*$", linha)
        if achado:
            nome = ancora(achado.group(1))
            vez = vistas.get(nome, 0)
            vistas[nome] = vez + 1
            fora.add(nome if vez == 0 else f"{nome}-{vez}")
    return fora


def _alvo_ruim(alvo, pasta):
    """Por que um link ou referência não leva a lugar nenhum; vazio se leva."""
    caminho, _, parte = alvo.partition("#")
    destino = (pasta + "/" + caminho if pasta and caminho else caminho)
    destino = base.relativo(destino) if destino else None
    if caminho and (destino is None or not _existe(destino)):
        return "não existe"
    if parte and destino and destino.endswith(".md") and parte not in ancoras(destino):
        return f"não há título para `#{parte}`"
    return ""


def documentos():
    fora = []
    for nome in DOCUMENTOS:
        if not _existe(f"Documentation/{nome}"):
            fora.append(("erro", f"Documentation/{nome}", "não existe"))
    lista = conteudo.documentos() + [c for c in base.arquivos() if c.startswith("docs/") and c.endswith(".md")]
    for caminho in lista:
        texto = base.ler(caminho)
        pasta = caminho.rpartition("/")[0]
        sem_codigo = re.sub(r"^```.*?^```", lambda m: "\n" * m.group(0).count("\n"), texto, flags=re.S | re.M)
        for numero, linha in enumerate(sem_codigo.split("\n"), 1):
            onde = f"{caminho}:{numero}"
            for alvo in LINK.findall(linha):
                if re.match(r"^[a-z]+:", alvo):
                    continue
                if alvo.startswith("#"):
                    if alvo[1:] not in ancoras(caminho):
                        fora.append(("erro", onde, f"link para `{alvo}`, que não existe neste arquivo"))
                    continue
                problema = _alvo_ruim(alvo, pasta)
                if problema:
                    fora.append(("erro", onde, f"link para `{alvo}`: {problema}"))
            for alvo, novo in CAMINHO.findall(linha):
                existe = _caminho_existe(alvo)
                if novo and existe:
                    fora.append(("erro", onde, f"`{alvo}` já existe: tire o `(novo)`"))
                elif not existe and not novo:
                    fora.append(("erro", onde, f"cita `{alvo}`, que não existe (se ainda vai ser criado, escreva `(novo)` depois)"))
        if "<!-- gerado:" in texto:
            try:
                if conteudo.com_trechos(texto) != texto:
                    fora.append(("erro", caminho, "trecho gerado desatualizado: rode `python3 tools/studio/ucs.py gerar`"))
            except base.Aviso as erro:
                fora.append(("erro", caminho, str(erro)))
    return fora


def comandos():
    """Todo `ucs <comando> --opção` citado em documento, guia, Skill ou agente existe, com aquela opção."""
    import ucs      # noqa: PLC0415 (o ucs importa este módulo: na hora do uso os dois já estão prontos)
    sabe = ucs.leitor()._subparsers._group_actions[0].choices
    fora = []
    for caminho in conteudo.documentos() + [c for c in base.arquivos() if c.startswith("docs/") and c.endswith(".md")]:
        for numero, linha in enumerate(base.ler(caminho).split("\n"), 1):
            for comando, resto in COMANDO.findall(linha):
                if comando not in sabe:
                    fora.append(("erro", f"{caminho}:{numero}", f"cita o comando `ucs {comando}`, que não existe"))
                    continue
                opcoes = re.findall(r"(?<!\S)--[a-z][a-z-]*", resto.partition(" #")[0])
                for o in opcoes if comando not in ucs.LIVRES else ():
                    if o not in sabe[comando]._option_string_actions:
                        fora.append(("erro", f"{caminho}:{numero}", f"`ucs {comando}` não tem a opção `{o}`"))
    return fora


def _caminho_existe(alvo):
    """Arquivo, pasta, padrão com `*` ou ferramenta citada sem a extensão (`tools/build_world`)."""
    limpo = re.sub(r"(:[\w.]+|#.*)$", "", alvo).rstrip("/.,;")
    if limpo.startswith(DE_FORA) or "…" in limpo or "/fontes" in limpo:      # `fontes/` só nasce com o primeiro arquivo de artista
        return True
    limpo = re.sub(r"<[^>]*>", "*", limpo)
    if _existe(limpo):
        return True
    return any(areas._casa(limpo + fim, a) for a in base.arquivos() for fim in ("", "/**", ".*"))


# --- Código ---
def estrutura():
    fora = []
    for c, s in codigo.indice().items():
        if not s.doc:
            fora.append(("erro", c, "sem comentário `##` no alto dizendo pelo que a classe responde"))
        if s.linhas > MAX_LINHAS_SCRIPT:
            fora.append(("erro", c, f"tem {s.linhas} linhas; o limite é {MAX_LINHAS_SCRIPT}: separe uma responsabilidade"))
        elif s.linhas > MAX_LINHAS_SCRIPT * 0.9:
            fora.append(("aviso", c, f"tem {s.linhas} linhas, perto do limite de {MAX_LINHAS_SCRIPT}"))
    for caminho, classe, alvo, motivo in codigo.fora_da_camada():
        if (caminho, classe) not in CAMADAS_ACEITAS:
            fora.append(("erro", caminho, f"usa {classe} ({alvo}): {motivo}"))
    blocos = codigo.repetidos()
    if len(blocos) > REPETIDOS_ACEITOS:
        for b in blocos:
            fora.append(("aviso", b[0][0] + f":{b[0][1]}", "trecho igual em " + ", ".join(f"{c}:{n}" for c, n in b[1:])))
        fora.append(("erro", "src/", f"{len(blocos)} trechos repetidos (o aceito é {REPETIDOS_ACEITOS}): reaproveite em vez de copiar"))
    for sinal, (emite, escuta) in codigo.sinais_do_barramento().items():
        if not emite and escuta:
            fora.append(("erro", "src/core/event_bus.gd", f"`{sinal}`: há quem escute, mas ninguém emite"))
        elif not emite:
            fora.append(("aviso", "src/core/event_bus.gd", f"`{sinal}`: ninguém emite nem escuta"))
        elif not escuta:
            fora.append(("aviso", "src/core/event_bus.gd", f"`{sinal}`: ninguém escuta"))
    return fora


TODAS = {
    "sistemas": ("Registro de sistemas", sistemas),
    "equipe": ("Áreas, agentes e Skills", equipe),
    "ids": ("IDs do conteúdo", ids),
    "numeros": ("Números de jogabilidade", numeros),
    "recursos": ("Recursos e arquivos de dados", recursos),
    "ferramentas": ("Registro de ferramentas e conectores", lambda: ferramentas.conferir() + mcps.conferir() + laboratorio.conferir() + projetos.conferir()),
    "defeitos": ("Registro de defeitos", defeitos.conferir),
    "biblioteca": ("Biblioteca de recursos", biblioteca.conferir),
    "planejamento": ("GDD e roadmap", planejamento),
    "documentos": ("Links, caminhos e trechos gerados", documentos),
    "comandos": ("Comandos citados nos documentos", comandos),
    "codigo": ("Estrutura do código", estrutura),
}


def rodar(nomes=None):
    """{nome: [(gravidade, onde, mensagem)]}."""
    return {n: TODAS[n][1]() for n in (nomes or TODAS)}
