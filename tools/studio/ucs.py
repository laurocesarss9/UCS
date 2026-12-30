#!/usr/bin/env python3
"""ucs.py — a mesa de trabalho do estúdio: o que existe, o que falta, de quem é e se está certo.

Planejar
  situacao                        painel do projeto: estados, tarefas livres, pendências, alertas
  tarefa <ID>                     ordem de serviço de uma tarefa do roadmap (arquivos, donos, testes, critérios)
  buscar <palavras>               já existe? procura em sistemas, classes, IDs, GDD, roadmap e documentos
  sistema <id>                    código, dados, testes, documentos, de quem depende e quem o usa
  dono <arquivo...>               de que agente é cada arquivo, e quem mais pode mexer
  impacto <arquivo|sistema...>    o que pode quebrar e o que testar
Conferir
  conferir [assunto...]           registro, equipe, IDs, números, recursos, GDD e roadmap, documentos, código
  gerar                           refaz os CSV do registro e os trechos gerados dos documentos
  areas [--agente X] [--desde R]  o que mudou está na área de quem mudou?
  testes [--desde R] [--todas]    as etapas da bateria ligadas ao que mudou (--rodar: roda essas etapas)
  portao [--desde R]              os sete critérios de qualidade sobre o que mudou (--rapido, --completo)
Ferramentas de fora
  ferramentas [id]                o que há nesta máquina, para que serve, quanto custa e o que já foi provado
              [--para <assunto>]  qual usar para um trabalho (--engine godot|unreal|unity)
  ferramentas --mcp [--pasta P]   servidores MCP ligados numa pasta, estado de cada um e o que pode sem perguntar
  instalar-pipeline               o Blender como módulo do Python e o validador de glTF, em build/pipeline/ (cerca de 1 GB)
  laboratorio [id...|todos]       os plugins da Godot, cada um num projeto separado do jogo, com um teste de uso
              [--foto|--no-jogo]  com desenho e fotos | também dentro de uma cópia do jogo: os scripts ainda compilam?
Recursos (library/ é o catálogo; os arquivos de cada engine saem em build/recursos/)
  recursos [id]                   a biblioteca por categoria, ou a ficha de um recurso: origem, licença, medidas, arquivos
  recursos-exportar [id...]       gera e confere as versões (--categorias veiculos, --engines unity, --base só o glTF)
  recursos-blend <id>             um .blend do recurso, com texturas, para melhorar no Blender
  recursos-novo <categoria> <id>  ficha de um arquivo (--arquivo, --nome, --descricao, --origem, --fonte, --licenca, --credito)
  recursos-mapa [parte...]        a cidade montada: relevo, colocacoes, camadas e celulas (--engines unity, --ids base_0_0)
                [--ler <arquivo>] pontos, linhas e áreas desenhados no QGIS, em coordenadas do jogo
                [--blend=X,Z]     um .blend da cidade em volta do ponto, com tudo no lugar (--raio 90)
  recursos-fmod                   os sons em WAV e a tabela dos eventos que se criam no FMOD Studio
  recursos-testar                 a esteira inteira com arquivos de exemplo, os que servem e os que têm de ser recusados
O servidor MCP do projeto (servidor.py, ligado no .mcp.json), pelo terminal
  chamar [ferramenta] [campo=valor...]  a mesma ferramenta e a mesma resposta, sem MCP; sem nome, a lista delas
Unreal e Unity (o modelo de cada projeto mora em engines/)
  projeto <unreal|unity> <pasta>  cria o projeto e leva o pacote para ele; de novo, atualiza só os scripts e o pacote
  projeto-ensaiar [engine]        os scripts do modelo com o pacote de verdade, sem precisar do editor
                  [--documentacao 5.9]  só a Unreal: o que o modelo usa existe nesta versão? Pergunta à referência da Epic
Autorizar (Diretor ou conversa principal)
  autorizar <agente> <arquivo> --motivo "..." [--horas 8]        revogar [agente] [arquivo]
Godot (no máximo três jogos ao mesmo tempo; registros e fotos em build/estudio/)
  importar | compilar             depois de criar ou mover arquivo | todos os scripts
  teste <nome> [_caso...]         um teste, ou só alguns casos (`teste dados` valida os dados)
  etapa <expressão...>            etapas da bateria pelo nome: etapa 'motos_.*' dados
  bateria                         a bateria inteira (cerca de 50 minutos em quatro núcleos)
  robo [--missao=... --plano=...] o robô joga
  foto <nome> [...]               fotos de conferência (--render gl_compatibility, --pasta P)
  medir <nome> [--perfil baixo]   medição de um sistema (gente, trânsito, polícia, veículo), com a máquina só para ela
  avaliar [--aparelho pc_minimo]  a volta inteira do teste de desempenho, como naquele aparelho (--cenas orla feira,
                                  --segundos 8, --jogo <versão exportada>)
  desempenho [arquivo] [outro]    o relatório contra a meta do aparelho, e onde mexer; dois arquivos: o que mudou
  instalar-godot                  baixa o Godot oficial da versão certa (Linux)
"""

import argparse
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import areas  # noqa: E402
import base  # noqa: E402
import codigo  # noqa: E402
import conferencia  # noqa: E402
import conteudo  # noqa: E402
import defeitos  # noqa: E402
import ferramentas  # noqa: E402
import laboratorio  # noqa: E402
import mcps  # noqa: E402
import portao  # noqa: E402
import projetos  # noqa: E402
import recursos  # noqa: E402
import registro  # noqa: E402
import servicos  # noqa: E402

USO = "python3 tools/studio/ucs.py"
LIVRES = ("teste", "robo", "foto", "medir")      # o que eles não conhecem vai para a cena do jogo


# --- Planejar ---
def situacao(_):
    quantos, linhas = portao.tamanho_do_projeto()
    print(base.cor("UCS: Rio Underworld", "1"), registro.versao())
    try:
        print("ramo", base.git("rev-parse", "--abbrev-ref", "HEAD").strip(), "·", base.git("log", "-1", "--format=%h %s (%cs)").strip())
        soltos = base.alterados()
        print(f"{len(soltos)} arquivo(s) mudado(s) sem commit" if soltos else "nada sem commit")
    except base.Aviso:
        print("(sem git)")
    print(f"{quantos} scripts, {linhas} linhas; {len(registro.etapas())} etapas na bateria")

    base.titulo("Sistemas")
    por_estado = {e: [s for s in registro.sistemas().values() if s["estado"] == e] for e in registro.ESTADOS}
    print("  " + ", ".join(f"{len(l)} {e}" for e, l in por_estado.items()))
    base.tabela([(s["id"], s["estado"], s["falta"]) for e in registro.ESTADOS[1:] for s in por_estado[e]])

    base.titulo("Requisitos do GDD")
    grupos = {}
    for ident, l in registro.requisitos().items():
        g = grupos.setdefault(ident.split("-")[0], dict.fromkeys(registro.ESTADOS, 0))
        g[l[0]["estado"]] = g.get(l[0]["estado"], 0) + 1
    base.tabela([(g, " · ".join(f"{n} {e}" for e, n in d.items() if n)) for g, d in grupos.items()])

    base.titulo("Pode começar agora (na ordem do roadmap)")
    base.tabela([(t["id"], t["estado"], ", ".join(t["responsavel"]), t["tarefa"]) for t in registro.proximas()[:8]] or [("nada", "")])
    espera = [t for t in registro.tarefas() if t["estado"] == "aguarda decisão"]
    if espera:
        base.titulo("Espera uma decisão de quem dirige o projeto")
        base.tabela([(t["id"], t["tarefa"]) for t in espera])
    presas = [(t["id"], "espera " + ", ".join(registro.bloqueios(t)), t["tarefa"]) for t in registro.tarefas()
              if t["estado"] == "a fazer" and registro.bloqueios(t)]
    if presas:
        base.titulo("Presas a outra tarefa")
        base.tabela(presas[:10])

    quebrados = defeitos.abertos()
    if quebrados:
        base.titulo("Defeitos abertos, do mais grave para o menos")
        base.tabela([(d["id"], d["gravidade"], d["sistema"], d["o_que"]) for d in quebrados[:10]])

    base.titulo("Conferência")
    for nome, achados in conferencia.rodar().items():
        erros = sum(1 for a in achados if a[0] == "erro")
        avisos = len(achados) - erros
        if erros or avisos:
            print(f"  {conferencia.TODAS[nome][0]}: {erros} erro(s), {avisos} aviso(s)  → {USO} conferir {nome}")
        else:
            print(f"  {conferencia.TODAS[nome][0]}: certo")
    vivas = areas.autorizacoes()
    if vivas:
        base.titulo("Autorizações abertas")
        base.tabela([(a["agente"], a["arquivo"], f"até {a['ate']}", a["motivo"]) for a in vivas])
    return 0


def tarefa(o):
    t = registro.tarefa(o.id)
    if not t:
        raise base.Aviso(f"não há tarefa `{o.id}`. Abertas: " + ", ".join(x["id"] for x in registro.tarefas() if x["estado"] != "feito"))
    print(base.cor(f"{t['id']} — {t['tarefa']}", "1"), f"({t['estado']})")
    presa = registro.bloqueios(t)
    if presa:
        print("  Ainda não pode começar: espera " + ", ".join(presa))
    texto = registro.secao(base.ler(base.ROADMAP), f"{t['id']} ")
    if texto:
        print("\n" + texto)
    if t["requisitos"]:
        base.titulo("Requisitos do GDD")
        base.tabela([(r, registro.requisitos()[r][0]["estado"], registro.requisitos()[r][0]["texto"]) for r in t["requisitos"] if r in registro.requisitos()])
    for ident in t["sistemas"]:
        if ident in registro.sistemas():
            _mostrar_sistema(registro.sistemas()[ident])
    base.titulo("Quem faz")
    for a in t["responsavel"]:
        d = areas.atuais().agentes.get(a, {})
        print(f"  {a}: Skill {d.get('skill') or '—'}; {d.get('papel', '')}")
    base.titulo("Antes de escrever código")
    print(f"  {USO} buscar <palavra da tarefa>      já existe algo parecido?")
    print("  Regras que não mudam: docs do sistema primeiro; mudança pontual; mecânica pronta só muda com autorização de quem dirige o projeto.")
    base.titulo("Para fechar")
    print(f"  {USO} portao   ·   {USO} gerar   ·   {USO} conferir   ·   atualizar systems.json, GDD, roadmap e docs/PROGRESSO.md")
    return 0


def _mostrar_sistema(s):
    base.titulo(f"{s['id']} — {s['nome']} ({s['estado']}, {s['responsavel']})")
    print("  " + s["resumo"])
    if s.get("falta"):
        print("  Falta: " + s["falta"])
    for campo, rotulo in (("codigo", "Código"), ("dados", "Dados"), ("testes", "Etapas"), ("documentos", "Leia")):
        if s.get(campo):
            print(f"  {rotulo}: " + ", ".join(s[campo]))
    if s.get("conferir"):
        print("  À mão: " + s["conferir"])


def sistema(o):
    mapa = registro.sistemas()
    if o.id not in mapa:
        parecidos = [i for i in mapa if o.id.lower() in i or o.id.lower() in mapa[i]["nome"].lower()]
        raise base.Aviso(f"não há sistema `{o.id}`." + (" Parecidos: " + ", ".join(parecidos) if parecidos else " Todos: " + ", ".join(mapa)))
    _mostrar_sistema(mapa[o.id])
    usa, usado = registro.dependencias()[o.id], registro.dependentes(o.id)
    base.titulo("Usa")
    base.tabela([(i, ", ".join(c)) for i, c in sorted(usa.items())] or [("nada", "")])
    base.titulo("É usado por")
    base.tabela([(i, ", ".join(c)) for i, c in sorted(usado.items())] or [("ninguém", "")])
    pedidos = [r for r, l in registro.requisitos().items() if o.id in l[0]["sistemas"]]
    if pedidos:
        base.titulo("Requisitos que atende")
        print("  " + ", ".join(pedidos))
    return 0


def buscar(o):
    palavras = [base.simples(p) for p in o.palavras]

    def serve(*textos):
        junto = base.simples(" ".join(str(t) for t in textos))
        return all(p in junto for p in palavras)

    achou = False

    def mostra(titulo_, linhas):
        nonlocal achou
        if linhas:
            achou = True
            base.titulo(titulo_)
            base.tabela(linhas[:15])
            if len(linhas) > 15:
                print(f"  ... e mais {len(linhas) - 15}")

    mostra("Sistemas", [(s["id"], s["estado"], s["nome"] + ": " + s["resumo"]) for s in registro.sistemas().values()
                        if serve(s["id"], s["nome"], s["resumo"], s.get("falta", ""))])
    mostra("Requisitos do GDD", [(i, l[0]["estado"], l[0]["texto"]) for i, l in registro.requisitos().items() if serve(i, l[0]["texto"], l[0]["falta"])])
    mostra("Tarefas do roadmap", [(t["id"], t["estado"], t["tarefa"]) for t in registro.tarefas() if serve(t["id"], t["tarefa"])])
    mostra("Classes", [(s.classe or c.rpartition("/")[2], c, s.doc.split("\n")[0][:110]) for c, s in codigo.indice().items() if serve(c, s.classe, s.doc)])
    mostra("IDs do conteúdo", [(l["tipo"], l["id"], l["nome"], l["arquivo"]) for l in conteudo.ler_csv(base.IDS) if serve(l["id"], l["nome"])])
    mostra("Biblioteca de recursos", [(c, f["estado"], f["nome"] + ": " + f["descricao"]) for c, f in recursos.fichas().items()
                                      if serve(c, f["nome"], f["descricao"])])
    mostra("Números", [(l["id"], f"{l['valor']} {l['unidade']}", l["descricao"], l["fonte"]) for l in conteudo.ler_csv(base.VALORES)
                       if serve(l["id"], l["descricao"])])
    titulos = []
    for c in base.arquivos():
        if c.endswith(".md") and c.startswith(("Documentation/", "docs/")):
            titulos += [(f"{c}:{n}", l) for n, l in enumerate(base.ler(c).split("\n"), 1) if serve(l) and l.strip() and not l.startswith("|")]
    mostra("Documentos", [(c, l.strip()[:120]) for c, l in titulos])
    if not achou:
        print("Nada com essas palavras. Tente uma só, ou um sinônimo, antes de concluir que não existe.")
    return 0


def _caminhos(entradas):
    fora = []
    for e in entradas:
        c = base.relativo(e)
        if c is None:
            raise base.Aviso(f"{e}: fora do projeto")
        dentro = [a for a in base.arquivos() if a.startswith(c.rstrip("/") + "/")] if (base.RAIZ / c).is_dir() else [c]
        fora += dentro
    return fora


def dono(o):
    linhas = []
    for c in _caminhos(o.arquivos):
        linhas.append((c, areas.atuais().dono(c), "também: " + ", ".join(areas.atuais().tambem(c)) if areas.atuais().tambem(c) else ""))
    base.tabela(linhas)
    return 0


def impacto(o):
    arquivos = []
    for e in o.alvos:
        if e in registro.sistemas():
            arquivos += [a for p in registro.sistemas()[e].get("codigo", []) + registro.sistemas()[e].get("dados", []) for a in base.arquivos() if base.casa(p, a)]
        else:
            arquivos += _caminhos([e])
    a = portao.alcance(arquivos)
    base.titulo("Sistemas tocados")
    base.tabela([(i, registro.sistemas()[i]["responsavel"], registro.sistemas()[i]["nome"]) for i in a["sistemas"]] or [("nenhum", "")])
    base.titulo("Quem usa esses sistemas")
    base.tabela([(i, "por causa de " + ", ".join(d)) for i, d in a["vizinhos"].items()] or [("ninguém", "")])
    base.titulo("Etapas a rodar")
    print("  " + (", ".join(a["etapas"]) or "nenhuma"))
    if a["etapas_vizinhas"]:
        print("  e, antes de juntar: " + ", ".join(a["etapas_vizinhas"]))
    documentos = [d for i in a["sistemas"] for d in registro.sistemas()[i].get("documentos", [])]
    base.titulo("Documentos que falam disso")
    print("  " + ("\n  ".join(dict.fromkeys(documentos)) or "nenhum"))
    return 0


# --- Conferir ---
def conferir(o):
    for a in o.assuntos:
        if a not in conferencia.TODAS:
            raise base.Aviso(f"`{a}` não existe. Assuntos: " + ", ".join(conferencia.TODAS))
    erros = 0
    for nome, achados in conferencia.rodar(o.assuntos).items():
        graves = [a for a in achados if a[0] == "erro"]
        erros += len(graves)
        marca = base.cor("[ok]   ", "32") if not graves else base.cor("[FALHA]", "31")
        print(marca, conferencia.TODAS[nome][0] + (f" ({len(achados) - len(graves)} aviso(s))" if len(achados) > len(graves) else ""))
        for gravidade, onde, mensagem in achados:
            if gravidade == "erro" or o.avisos:
                print(f"    {gravidade}: {onde}: {mensagem}")
    print(base.cor(f"{erros} erro(s)" if erros else "tudo certo", "1"))
    return 1 if erros else 0


def gerar(_):
    mudou = conteudo.gerar()
    print("atualizado: " + ", ".join(mudou) if mudou else "já estava em dia")
    return 0


def _mudados(o):
    lista = base.alterados(o.desde)
    if not lista:
        print("nada mudou" + (f" desde {o.desde}" if o.desde else " desde o último commit (use --desde <ramo ou commit>)"))
    return lista


def conferir_areas(o):
    fora = 0
    mudados = _mudados(o)
    for c in mudados:
        dono_ = areas.atuais().dono(c)
        if o.agente:
            if not (areas.atuais().pode(o.agente, c) or areas.autorizado(o.agente, c)):
                fora += 1
                print(f"  fora da área: {c} é de {dono_}")
        else:
            print(f"  {dono_:18} {c}")
    if o.agente and mudados:
        print(f"{fora} arquivo(s) fora da área de {o.agente}" if fora else f"tudo na área de {o.agente} ({len(mudados)} arquivos)")
    return 1 if fora else 0


def testes(o):
    if o.todas:
        base.tabela([(n, t, r) for n, (t, r) in registro.etapas().items()])
        return 0
    mudados = _mudados(o)
    if not mudados:
        return 0
    a = portao.alcance(mudados)
    base.tabela([(e, *registro.etapas()[e]) for e in a["etapas"]] or [("nenhuma etapa ligada a estes arquivos", "")])
    if a["etapas_vizinhas"]:
        print(f"  mais {len(a['etapas_vizinhas'])} etapas de quem usa esses sistemas: rode a bateria antes de juntar")
    if o.rodar and a["etapas"]:
        import godot
        return godot.bateria(set(a["etapas"]).__contains__, "testes")[0]
    return 0


def passar_portao(o):
    mudados = o.arquivos and _caminhos(o.arquivos) or _mudados(o)
    if not mudados:
        return 0
    modo = "rapido" if o.rapido else "completo" if o.completo else "normal"
    return 1 if portao.imprimir(portao.avaliar(mudados, modo), mudados, modo) else 0


# --- Ferramentas de fora ---
def mostrar_ferramentas(o):
    if o.id:
        return _mostrar_ferramenta(ferramentas.ferramenta(o.id))
    if o.para:
        servem = ferramentas.para(o.para, o.engine)
        base.titulo(f"Para `{o.para}`: {ferramentas.ASSUNTOS[o.para]}")
        base.tabela([(f["id"], "ficou de fora" if ferramentas.recusada(f) else f["classe"], f["situacao"], str(ferramentas.achar(f)), f["ganho"])
                     for f in servem] or [("nenhuma no registro", "")])
        print(f"\n  Antes de escolher: {USO} ferramentas <id>")
        return 0
    if o.mcp:
        return _mostrar_mcps(Path(o.pasta or base.RAIZ))
    todas = ferramentas.todas().values()
    achadas = [(f, ferramentas.achar(f)) for f in todas if f["grupo"] != "mcp" and not f.get("parte_de")]
    contas = [f"{sum(f['classe'] == c for f in todas)} {c[:-1] + 'is' if c.endswith('l') else c + 's'}" for c in ferramentas.CLASSES]
    print(f"{len(todas)} ferramentas no registro: " + ", ".join(contas))
    base.titulo("Nesta máquina")
    base.tabela([(f["id"], f["classe"], a.versao, a.onde) for f, a in achadas if a.estado == "sim"] or [("nada", "")])
    base.titulo("Faltam aqui")
    base.tabela([(f["id"], f["classe"], f["ganho"]) for f, a in achadas if a.estado == "não"] or [("nada", "")])
    base.titulo("Não se procura: serviço, arquivo ou plugin de um projeto")
    print("  " + ", ".join(f["id"] for f, a in achadas if not a.estado))
    print(f"\n  {USO} ferramentas <id> · ferramentas --para <assunto> · ferramentas --mcp")
    return 0


def _mostrar_ferramenta(f):
    base.titulo(f"{f['nome']} — {f['classe']}, {f['situacao']}")
    sem_engine = "nenhuma: trabalha na conversa" if f["grupo"] == "mcp" else "nenhuma: serve só ao planejamento"
    onde = ", ".join(f"{ferramentas.ENGINES[e]}: {ferramentas.USOS[u]}" for e, u in f["engines"].items()) or sem_engine
    base.tabela([("Nesta máquina", str(ferramentas.achar(f))), ("Engines", onde), ("Versão", f["versao"]), ("Custo", f["custo"]),
                 ("Licença", f["licenca"]), ("Dá ao UCS", f["ganho"]), ("Como usar", f["uso"]), ("Limite", f["limite"]), ("Provado", f["prova"]),
                 ("Precisa de", f.get("precisa") or ", ".join(f.get("depende", []) + ([f["parte_de"]] if "parte_de" in f else [])) or "nada"),
                 *([("Alcança", f["permissoes"])] if "permissoes" in f else []), ("Serve para", ", ".join(f["serve_para"]))])
    if f["id"] in laboratorio.plugins():
        print(f"  Para repetir a prova: {USO} laboratorio {f['id']}")
    print("  Fontes:")
    for endereco in f["fontes"]:
        print("    " + endereco)
    return 0


def _mostrar_mcps(pasta):
    """Declarado, respondendo e com permissão são três coisas: mostra as três, sem ligar nada."""
    if not pasta.is_dir():
        raise base.Aviso(f"não há a pasta {pasta}")
    base.titulo(f"Servidores MCP em {pasta.resolve()}")
    regras = mcps.regras(pasta)
    ligados = mcps.ligados(pasta)
    base.tabela([(s.nome, s.estado, s.endereco, mcps.permissao(s.nome, regras)) for s in ligados] or [("nenhum", "")])
    for s in ligados:
        if s.fazer:
            print(f"  {s.nome}: {s.fazer}")
    for aviso in mcps.avisos(pasta):
        print("  atenção: " + aviso)
    base.titulo("Os que existem para as nossas ferramentas")
    base.tabela([(f["id"], f["classe"], str(ferramentas.achar(f)), f["prova"]) for f in ferramentas.todas().values() if f["grupo"] == "mcp"])
    return 0


def testar_plugins(o):
    if not o.ids:
        base.titulo("Laboratório: plugins da Godot, cada um num projeto só dele")
        base.tabela([(i, p["versao"], f"{sum(b['mb'] for b in p['baixar'])} MB", laboratorio.NO_JOGO[p["no_jogo"]], ferramentas.ferramenta(i)["prova"])
                     for i, p in laboratorio.plugins().items()])
        print(f"\n  {USO} laboratorio <id...> · laboratorio todos · --foto · --no-jogo")
        return 0
    falhas = 0
    for i in laboratorio.plugins() if o.ids == ["todos"] else o.ids:
        base.titulo(f"{ferramentas.ferramenta(i)['nome']} {laboratorio.plugin(i)['versao']}")
        r, iguais = laboratorio.testar(i, o.foto)
        falhas += _fim(r)
        if iguais:
            print("mesmo nome de classe ou de autoload que o jogo: " + ", ".join(iguais))
        print(f"projeto: {laboratorio.PASTA}/{i}" + (f" · fotos em {laboratorio.PASTA}/{i}/{laboratorio.FOTOS}" if o.foto else ""))
        if o.no_jogo:
            estado, quantos, erros = laboratorio.no_jogo(i)
            certo = estado == laboratorio.plugin(i)["no_jogo"]
            falhas += not certo
            print(f"numa cópia do jogo: {laboratorio.NO_JOGO[estado]}" + (f" ({quantos} scripts com erro)" if quantos else "")
                  + ("" if certo else f"; {laboratorio.ARQUIVO} dizia o contrário"))
            print("\n".join("  " + e for e in erros[:3]))
    return 1 if falhas else 0


# --- Recursos ---
CAMPOS_DA_FICHA = ("arquivo", "nome", "descricao", "origem", "fonte", "licenca", "credito")


def mostrar_recursos(o):
    if o.id:
        for f in recursos.achar(o.id):
            _mostrar_recurso(f)
        return 0
    linhas = []
    for c, nome in recursos.CATEGORIAS.items():
        dela = [f for f in recursos.fichas().values() if f["categoria"] == c]
        estados = [f"{sum(f['estado'] == e for f in dela)} {e}" for e in recursos.ESTADOS if any(f["estado"] == e for f in dela)]
        linhas.append((c, nome, len(dela), ", ".join(estados), f"{sum(f['origem'] == 'externo' for f in dela)} de fora"))
    base.titulo(f"Biblioteca: {len(recursos.fichas())} recursos")
    base.tabela(linhas)
    print(f"\n  {USO} recursos <id> · recursos-exportar <id> · buscar <palavras>")
    return 0


def _mostrar_recurso(f):
    chave = f"{f['categoria']}/{f['id']}"
    licenca, m = recursos.licencas()[f["licenca"]], recursos.medidas().get(chave, {})
    medida = recursos._medida(m) + ("; triângulos " + ", ".join(map(str, m["triangulos"])) if "triangulos" in m else "")
    usam = [c for c, x in recursos.fichas().items() if chave in x["depende"]]
    feitos = sorted(p.relative_to(base.RAIZ).as_posix() for e in ferramentas.ENGINES for p in (base.RAIZ / recursos.SAIDA / e / f["categoria"]).glob(f"*{f['id']}.*")
                    if p.stem in (f["id"], f"SM_{f['id']}", f"SK_{f['id']}", f"A_{f['id']}"))
    base.titulo(f"{chave} — {f['nome']} ({f['estado']})")
    linhas = [("O que é", f["descricao"]), ("Origem", f"{recursos.ORIGENS[f['origem']]}: {f['fonte']}"),
              ("Licença", licenca["nome"] + (". " + licenca["limite"] if licenca["limite"] else "")), ("Formato", f["formato"]), ("Medida", medida),
              ("Precisa de", ", ".join(f["depende"])), ("Usado por", ", ".join(usam[:12]) + (f" e mais {len(usam) - 12}" if len(usam) > 12 else "")),
              ("Engines", ", ".join(ferramentas.ENGINES[e] for e in f["engines"])), ("Arquivos", ", ".join(feitos) or "ainda não exportados aqui")]
    base.tabela([l for l in linhas if l[1]])


def exportar_recursos(o):
    return 1 if recursos.exportar(o.categorias, o.ids, o.engines, o.base) else 0


def abrir_no_blender(o):
    arquivo, f = recursos.para_editar(o.id)
    print(f"pronto: {arquivo.relative_to(base.RAIZ)}")
    print(f"Melhorado, salve em {recursos.BIBLIOTECA}/{f['categoria']}/fontes/{f['id']}.blend e aponte a receita da ficha para ele:\n"
          f'  "origem": "autoral", "receita": {{"de": "arquivo", "arquivo": "{recursos.BIBLIOTECA}/{f["categoria"]}/fontes/{f["id"]}.blend"}}')
    return 0


def exportar_mapa(o):
    import json
    import mapa
    if o.ler:
        lidos = mapa.ler_desenho(o.ler)
        print("[\n" + ",\n".join("  " + json.dumps(d, ensure_ascii=False) for d in lidos) + "\n]")
        return 0
    if o.blend:
        try:
            x, z = map(float, o.blend.split(","))
        except ValueError:
            raise base.Aviso("diga o ponto em metros do jogo, assim: --blend=-245,-200") from None
        print(f"pronto: {mapa.montar_no_blender(x, z, o.raio).relative_to(base.RAIZ)}")
        return 0
    return 1 if mapa.exportar(o.engines, o.partes, o.ids) else 0


def exportar_fmod(_):
    import pacote
    pasta = pacote.para_fmod()
    print(f"pronto: {pasta.relative_to(base.RAIZ)}/eventos.csv, com um evento por som, e os WAV em audio/, separados por barramento")
    return 0


def nova_ficha(o):
    faltam = recursos.nova_ficha(o.categoria, o.id, **{c: getattr(o, c) for c in CAMPOS_DA_FICHA})
    print(f"ficha criada em {recursos.BIBLIOTECA}/{o.categoria}/catalogo.json")
    for m in faltam:
        print("  falta: " + m)
    return 0


def instalar_pipeline(_):
    import esteira
    print("\n".join(esteira.instalar()))
    return 0


def testar_esteira(_):
    import subprocess
    return subprocess.run([sys.executable, str(base.RAIZ / "tools/pipeline/teste_esteira.py")], cwd=base.RAIZ).returncode


# --- As ferramentas do servidor MCP, pelo terminal ---
def chamar(o):
    if o.json:
        return servicos.atender_servidor(o.ferramenta)
    if not o.ferramenta:
        base.titulo("Ferramentas do servidor MCP do projeto")
        base.tabela([(n, "só lê" if f.so_le else "escreve", ", ".join(f.campos) or "sem campos", f.descricao) for n, f in servicos.TODAS.items()])
        print(f"\n  {USO} chamar <ferramenta> campo=valor (lista com vírgulas; sim ou não)")
        return 0
    if o.ferramenta not in servicos.TODAS:
        raise base.Aviso(f"não há ferramenta `{o.ferramenta}`. Existem: " + ", ".join(servicos.TODAS))
    codigo, resposta = servicos.chamar(o.ferramenta, servicos.do_terminal(o.ferramenta, o.dados))
    print(resposta, file=sys.stderr if codigo == 2 else sys.stdout)
    return codigo


# --- Unreal e Unity ---
def levar_projeto(o):
    linhas = projetos.levar(o.engine, o.pasta)
    print("\n".join(linhas))
    print(f"Agora abra {projetos.engine(o.engine)['abrir']}. O passo a passo é o README.md de lá.")
    return 0


def ensaiar_projeto(o):
    if o.documentacao:
        return projetos.documentacao(o.engine or "unreal", o.documentacao)
    falhas = 0
    for nome in [o.engine] if o.engine else projetos.ENGINES:
        base.titulo(f"{ferramentas.ENGINES[nome]}: os scripts do modelo, sem o editor")
        sys.stdout.flush()
        falhas += projetos.ensaiar(nome) != 0
    return 1 if falhas else 0


# --- Autorizar ---
def autorizar(o):
    if o.agente not in areas.atuais().agentes:
        raise base.Aviso(f"`{o.agente}` não é um agente. Agentes: " + ", ".join(areas.atuais().agentes))
    caminho = base.relativo(o.arquivo)
    if caminho is None:
        raise base.Aviso(f"{o.arquivo}: fora do projeto")
    if areas.atuais().pode(o.agente, caminho):
        print(f"não precisa: {caminho} já é da área de {o.agente}")
        return 0
    a = areas.autorizar(o.agente, caminho, o.motivo, o.horas, o.por)
    print(f"{o.agente} pode mexer em {caminho} até {a['ate']} (dono: {areas.atuais().dono(caminho)}). Avise o dono e revogue ao terminar.")
    return 0


def revogar(o):
    print(f"{areas.revogar(o.agente, o.arquivo)} autorização(ões) encerrada(s)")
    return 0


# --- Desempenho ---
def avaliar(o):
    import desempenho
    r, relatorio = desempenho.avaliar(o.aparelho, o.cenas, o.segundos, o.jogo)
    saida = _fim(r, 12)
    if relatorio is None:
        return saida or 1
    print(f"relatório: {relatorio.relative_to(base.RAIZ)}")
    desempenho.mostrar(desempenho.ler(relatorio), desempenho.classe(o.aparelho))
    return saida


def entender_desempenho(o):
    import desempenho
    relatorios = [desempenho.ler(a) for a in o.arquivos or [desempenho.ultimo()]]
    if len(relatorios) > 2:
        raise base.Aviso("um relatório para conferir ou dois para comparar")
    fora = desempenho.mostrar(relatorios[-1], desempenho.classe(o.aparelho) if o.aparelho else desempenho.classe_do(relatorios[-1]))
    if len(relatorios) == 2:
        desempenho.comparar(*relatorios)
    return 1 if fora else 0


# --- Godot ---
def _fim(r, quantas=40):
    print("\n".join(r.linhas(quantas)))
    estado = "certo" if r.certo else "FALHOU" + (f": {r.motivo}" if r.motivo else f" (código {r.codigo})")
    print(base.cor(f"{estado} em {r.segundos:.0f} s", "1"), f"· registro: {r.registro.relative_to(base.RAIZ)}")
    return 0 if r.certo else 1


def jogo(o):
    import godot
    if o.comando == "instalar-godot":
        onde, versao, novo = godot.instalar(o.destino)
        print(("instalado: " if novo else "já instalado: ") + f"{onde} ({versao})")
        return 0
    if o.comando == "importar":
        return _fim(godot.importar(), 10)
    if o.comando == "compilar":
        certo, linhas = godot.compilar()
        print("\n".join(linhas[:40]))
        return 0 if certo else 1
    if o.comando == "bateria":
        godot.falta_importar() and godot.importar()
        return godot.bateria()[0]
    if o.comando == "etapa":
        import re
        padroes = [re.compile(p) for p in o.nomes]
        return godot.bateria(lambda e: any(p.fullmatch(e) for p in padroes), "etapas")[0]
    if o.comando in ("teste", "robo", "foto", "medir"):
        certo, linhas = godot.compilar() if o.compilar or godot.falta_importar() else (True, [])
        if not certo:
            print("\n".join(linhas[:40]))
            return 1
    if o.comando == "teste":
        return _fim(godot.teste(o.nome, o.argumentos, o.limite))
    if o.comando == "robo":
        return _fim(godot.robo(o.argumentos, o.limite))
    if o.comando == "foto":
        r, pasta = godot.foto(o.nome, o.argumentos, o.limite, o.pasta, o.render)
        saida = _fim(r, 12)
        print(f"fotos: {pasta}")
        return saida
    return _fim(godot.medir(o.nome, o.argumentos, o.perfil, o.limite), 60)


def leitor():
    """Os comandos e as opções de cada um. A conferência dos documentos também usa: comando citado tem de existir."""
    p = argparse.ArgumentParser(prog="ucs.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter, usage=f"{USO} <comando> [...]")
    s = p.add_subparsers(dest="comando", required=True, metavar="comando", help=argparse.SUPPRESS)

    def novo(nome, funcao, /, *posicionais, **opcoes):
        c = s.add_parser(nome)
        for ident, mais in posicionais:
            c.add_argument(ident, **mais)
        for ident, mais in opcoes.items():
            c.add_argument("--" + ident.replace("_", "-"), **mais)
        c.set_defaults(funcao=funcao)
        return c

    varios, muitos = {"nargs": "+"}, {"nargs": "*"}
    desde = {"default": None, "help": "ramo ou commit de onde comparar (padrão: o último commit)"}
    ligado = {"action": "store_true"}
    novo("situacao", situacao)
    novo("tarefa", tarefa, ("id", {}))
    novo("buscar", buscar, ("palavras", varios))
    novo("sistema", sistema, ("id", {}))
    novo("dono", dono, ("arquivos", varios))
    novo("impacto", impacto, ("alvos", varios))
    novo("conferir", conferir, ("assuntos", muitos), avisos=ligado)
    novo("gerar", gerar)
    novo("areas", conferir_areas, agente={"default": ""}, desde=desde)
    novo("testes", testes, desde=desde, todas=ligado, rodar=ligado)
    novo("portao", passar_portao, ("arquivos", muitos), desde=desde, rapido=ligado, completo=ligado)
    novo("ferramentas", mostrar_ferramentas, ("id", {"nargs": "?", "default": ""}), para={"default": ""}, engine={"default": ""}, mcp=ligado,
         pasta={"default": ""})
    novo("instalar-pipeline", instalar_pipeline)
    novo("laboratorio", testar_plugins, ("ids", muitos), foto=ligado, no_jogo=ligado)
    novo("recursos", mostrar_recursos, ("id", {"nargs": "?", "default": ""}))
    novo("recursos-exportar", exportar_recursos, ("ids", muitos), categorias={"nargs": "+", "default": []}, engines={"nargs": "+", "default": []}, base=ligado)
    novo("recursos-blend", abrir_no_blender, ("id", {}))
    novo("recursos-novo", nova_ficha, ("categoria", {}), ("id", {}),
         **{c: {"default": ""} for c in CAMPOS_DA_FICHA})
    novo("recursos-mapa", exportar_mapa, ("partes", muitos), engines={"nargs": "+", "default": []}, ids={"nargs": "+", "default": []}, ler={"default": ""},
         blend={"default": ""}, raio={"type": float, "default": 90.0})
    novo("recursos-fmod", exportar_fmod)
    novo("recursos-testar", testar_esteira)
    novo("chamar", chamar, ("ferramenta", {"nargs": "?", "default": ""}), ("dados", muitos),
         json={**ligado, "help": "para o servidor.py: os dados vêm em JSON, pela entrada"})
    novo("projeto", levar_projeto, ("engine", {}), ("pasta", {}))
    novo("projeto-ensaiar", ensaiar_projeto, ("engine", {"nargs": "?", "default": ""}), documentacao={"default": ""})
    novo("autorizar", autorizar, ("agente", {}), ("arquivo", {}), motivo={"required": True}, horas={"type": float, "default": areas.PRAZO},
         por={"default": ""})
    novo("revogar", revogar, ("agente", {"nargs": "?"}), ("arquivo", {"nargs": "?"}))
    for nome in ("importar", "compilar", "bateria"):
        novo(nome, jogo)
    novo("instalar-godot", jogo, destino={"default": None})
    novo("etapa", jogo, ("nomes", varios))
    limite = {"type": int, "default": 600, "help": "segundos"}
    novo("teste", jogo, ("nome", {}), limite=limite, compilar=ligado)
    novo("robo", jogo, limite={"type": int, "default": 1200}, compilar=ligado)
    novo("foto", jogo, ("nome", {}), limite=limite, compilar=ligado, pasta={"default": None}, render={"default": ""})
    novo("medir", jogo, ("nome", {}), limite={"type": int, "default": 900}, compilar=ligado, perfil={"default": ""})

    novo("avaliar", avaliar, aparelho={"default": "pc_recomendado"}, cenas={"nargs": "+", "default": []}, segundos={"type": float, "default": 0.0},
         jogo={"default": ""})
    novo("desempenho", entender_desempenho, ("arquivos", muitos), aparelho={"default": ""})
    return p


def main(argumentos=None):
    p = leitor()
    o, resto = p.parse_known_args(argumentos)
    if o.comando in LIVRES:
        o.argumentos = [r for r in resto if r != "--"]
    elif resto:
        p.error("não entendi: " + " ".join(resto))
    try:
        return o.funcao(o)
    except base.Aviso as erro:
        print(f"ucs.py: {erro}", file=sys.stderr)
        return 2
    except BrokenPipeError:
        return 0


if __name__ == "__main__":
    for saida in (sys.stdout, sys.stderr):
        if not saida.isatty():      # lido por outro programa: no Windows sairia noutra codificação, e um "→" derrubaria o comando
            saida.reconfigure(encoding="utf-8")
    sys.exit(main())
