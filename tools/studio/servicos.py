"""As ferramentas do servidor MCP do projeto: o nome de cada uma, o que ela pede e o que responde.

Cada ferramenta é uma porta para o que o `ucs` já sabe: lê o registro, os documentos e os dados do jogo na hora, sem guardar
cópia de nada, e responde em poucas linhas. Servem também no terminal, sem MCP: `ucs chamar <nome> campo=valor`.
Quem fala o protocolo é servidor.py. Aqui, como nos outros comandos, a resposta é o que se imprime, e o código de saída diz
como foi: 0 certo, 1 a conferência ou o teste reprovou, 2 o pedido não serve.
"""

import contextlib
import io
import json
import os
import re
import signal
import sys
import threading
import time

import areas
import base
import conferencia
import conteudo
import defeitos as livro_de_defeitos
import ferramentas
import lugares
import portao
import recursos as biblioteca
import registro

TAMANHO = 6000      # letras por resposta, no máximo: o resto se pede com um filtro
ITENS = 15          # linhas de uma lista, no máximo
LIMITE_DO_JOGO = 1500      # segundos de um teste: quem chama pelo MCP desiste de esperar com meia hora de silêncio
TODAS = {}


# --- Como uma ferramenta se declara ---
class Ferramenta:
    def __init__(self, funcao, titulo, descricao, campos, so_le, repete, muda):
        self.funcao, self.titulo, self.descricao, self.campos = funcao, titulo, descricao, campos
        self.so_le, self.repete, self.muda = so_le, repete, muda

    def esquema(self):
        """O que a ferramenta aceita, em JSON Schema."""
        propriedades = {}
        for nome, c in self.campos.items():
            propriedades[nome] = {k: list(v() if callable(v) else v) if k == "enum" else v for k, v in c.items() if k != "pede"}
        fora = {"type": "object", "properties": propriedades, "additionalProperties": False}
        pede = [n for n, c in self.campos.items() if c.get("pede")]
        return {**fora, "required": pede} if pede else fora

    def declaracao(self):
        """Como o protocolo a descreve. As dicas dizem ao programa o que pode rodar junto, repetir ou pedir licença."""
        dicas = {"readOnlyHint": True} if self.so_le else {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": self.repete}
        return {"name": self.funcao.__name__, "title": self.titulo, "description": self.descricao, "inputSchema": self.esquema(),
                "annotations": {**dicas, "openWorldHint": False}}


def ferramenta(titulo, descricao, campos=None, so_le=True, repete=True, muda=None):
    """`muda`: nas que escrevem no projeto, a função que diz, pelos dados do pedido, em que arquivo. É por ela que guarda.py decide."""
    def marcar(funcao):
        TODAS[funcao.__name__] = Ferramenta(funcao, titulo, descricao, campos or {}, so_le, repete, muda)
        return funcao
    return marcar


def texto(descricao, um_de=None, pede=False):
    return {"type": "string", "description": descricao, **({"enum": um_de} if um_de else {}), "pede": pede}


def numero(descricao, pede=False):
    return {"type": "number", "description": descricao, "pede": pede}


def sim_ou_nao(descricao):
    return {"type": "boolean", "description": descricao}


def varios(descricao):
    return {"type": "array", "items": {"type": "string"}, "description": descricao}


def declaracoes():
    return [f.declaracao() for f in TODAS.values()]


# --- Chamar ---
def conferir_pedido(nome, dados):
    """O que há de errado no que foi mandado, em frases que ensinam a corrigir."""
    esquema = TODAS[nome].esquema()
    conhecidos = esquema["properties"]
    for c in dados:
        if c not in conhecidos:
            yield f"`{c}` não é campo de {nome}. Campos: " + (", ".join(conhecidos) or "nenhum")
    for c in esquema.get("required", []):
        if dados.get(c) in (None, ""):
            yield f"falta `{c}`: {conhecidos[c]['description']}"
    tipos = {"string": str, "number": (int, float), "boolean": bool, "array": list}
    nomes = {"string": "um texto", "number": "um número", "boolean": "true ou false", "array": "uma lista de textos"}
    for c, v in dados.items():
        if c not in conhecidos or v is None:
            continue
        tipo = conhecidos[c]["type"]
        if not isinstance(v, tipos[tipo]) or (tipo == "number" and isinstance(v, bool)) or (tipo == "array" and not all(isinstance(i, str) for i in v)):
            yield f"`{c}` é {nomes[tipo]}"
        elif "enum" in conhecidos[c] and v not in conhecidos[c]["enum"] and v != "":
            yield f"`{c}` não pode ser `{v}`. Use: " + ", ".join(conhecidos[c]["enum"])


def do_terminal(nome, pares):
    """`campo=valor` → os dados com o tipo que a ferramenta espera."""
    campos, dados = TODAS[nome].esquema()["properties"], {}
    for par in pares:
        c, igual, v = par.partition("=")
        if not igual:
            raise base.Aviso(f"escreva campo=valor (veio `{par}`). Campos de {nome}: " + (", ".join(campos) or "nenhum"))
        tipo = campos.get(c, {}).get("type")
        if tipo == "number":
            try:
                v = float(v)
            except ValueError:
                raise base.Aviso(f"`{c}` é um número") from None
        elif tipo == "boolean":
            if base.simples(v) not in ("sim", "nao", "true", "false"):
                raise base.Aviso(f"`{c}` é sim ou não")
            v = base.simples(v) in ("sim", "true")
        elif tipo == "array":
            v = [p.strip() for p in v.split(",") if p.strip()]
        dados[c] = v
    return dados


def chamar(nome, dados):
    """(código, resposta) de uma ferramenta."""
    if nome not in TODAS:
        raise base.Aviso(f"não há ferramenta `{nome}`. Existem: " + ", ".join(TODAS))
    ruins = list(conferir_pedido(nome, dados))
    if ruins:
        raise base.Aviso("; ".join(ruins))
    codigo, resposta = _escrito(lambda: TODAS[nome].funcao(**{c: v for c, v in dados.items() if v not in (None, "", [])}))
    return codigo, cortar(resposta)


def cortar(resposta):
    """A resposta dentro do tamanho, cortada em fim de linha e dizendo que foi cortada."""
    if len(resposta) <= TAMANHO:
        return resposta
    fica = resposta[:TAMANHO].rsplit("\n", 1)[0]
    return fica + f"\n[cortado: mais {len(resposta) - len(fica)} letras; peça com um filtro mais estreito]"


def _comando(*argumentos):
    """Um comando do `ucs` que já existe, como se fosse digitado no terminal."""
    import ucs      # só aqui: é ele que importa este módulo
    return ucs.main(list(argumentos))


def _escrito(funcao):
    """(código, texto) do que uma função imprime; quando o pedido não serve, o texto é o motivo."""
    guarda, queixa = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(guarda), contextlib.redirect_stderr(queixa):
        try:
            codigo = funcao() or 0
        except SystemExit as saida:      # opção que o comando não conhece
            codigo = saida.code or 0
    dito = guarda.getvalue().strip()
    return codigo, queixa.getvalue().strip().replace("ucs.py: ", "") if codigo == 2 and not dito else dito


def atender_servidor(nome):
    """Uma chamada vinda do servidor.py: os dados chegam em JSON, numa linha da entrada. Sem nome, a resposta são as declarações.

    A entrada fica aberta enquanto o servidor espera. Se ela fechar, ele desistiu ou morreu: o trabalho para como num Ctrl+C, e o
    jogo que estiver aberto fecha junto."""
    lido = b""
    while not lido.endswith(b"\n"):
        parte = os.read(0, 65536)
        if not parte:
            return 130
        lido += parte

    def vigiar():
        while os.read(0, 4096):
            pass
        os.kill(os.getpid(), signal.SIGINT) if os.name != "nt" else signal.raise_signal(signal.SIGINT)
    threading.Thread(target=vigiar, daemon=True).start()
    try:
        if not nome:
            codigo, resposta = 0, json.dumps(declaracoes(), ensure_ascii=False)
        elif nome not in TODAS:
            codigo, resposta = 3, f"não há ferramenta `{nome}`. Existem: " + ", ".join(TODAS)
        else:
            codigo, resposta = chamar(nome, json.loads(lido))
    except base.Aviso as erro:
        codigo, resposta = 2, str(erro)
    except KeyboardInterrupt:
        return 130
    except Exception as erro:      # o defeito também é resposta: quem chamou precisa saber que não deu certo
        import traceback
        traceback.print_exc()
        codigo, resposta = 4, f"defeito na ferramenta: {type(erro).__name__}: {erro}"
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    print(resposta, flush=True)
    return codigo


def _listar(linhas, afinar="use um filtro"):
    base.tabela(linhas[:ITENS])
    if len(linhas) > ITENS:
        print(f"  … e mais {len(linhas) - ITENS}: {afinar}")


# --- Consultar o projeto ---
@ferramenta("Estado do projeto", "Onde o projeto está, em dez linhas: versão, ramo, o que falta, a próxima tarefa, defeitos abertos e conferência.")
def estado():
    print(f"UCS: Rio Underworld {registro.versao()}")
    try:
        soltos = len(base.alterados())
        print(f"ramo {base.git('rev-parse', '--abbrev-ref', 'HEAD').strip()}, último commit {base.git('log', '-1', '--format=%h (%cs)').strip()}, "
              + (f"{soltos} arquivo(s) sem commit" if soltos else "nada sem commit"))
    except base.Aviso:
        print("(sem git)")
    por_estado = {e: [s["id"] for s in registro.sistemas().values() if s["estado"] == e] for e in registro.ESTADOS}
    print("sistemas: " + ", ".join(f"{len(l)} {e}" for e, l in por_estado.items()))
    for e in registro.ESTADOS[1:]:
        print(f"  {e}: " + ", ".join(por_estado[e]))
    pedidos = [l[0]["estado"] for l in registro.requisitos().values()]
    print("requisitos do GDD: " + ", ".join(f"{pedidos.count(e)} {e}" for e in registro.ESTADOS))
    proximas = registro.proximas()[:3]
    print("a seguir: " + ("; ".join(f"{t['id']} {t['tarefa']} ({', '.join(t['responsavel'])})" for t in proximas) or "nenhuma tarefa livre"))
    esperam = [t["id"] for t in registro.tarefas() if t["estado"] == "aguarda decisão"]
    if esperam:
        print("esperam decisão de quem dirige o projeto: " + ", ".join(esperam))
    abertos = livro_de_defeitos.abertos()
    print("defeitos abertos: " + (", ".join(f"{d['id']} ({d['gravidade']})" for d in abertos[:8]) if abertos else "nenhum registrado"))
    achados = [(n, a[0]) for n, l in conferencia.rodar().items() for a in l]
    ruins = sorted({n for n, g in achados if g == "erro"})
    print("conferência: " + (f"erros em {', '.join(ruins)} (veja `validar`)" if ruins else "sem erro")
          + f", {sum(g != 'erro' for _, g in achados)} avisos")


def _fase_da(t):
    achado = re.match(r"F(\d+)", t["id"])
    return achado.group(1) if achado else "fora"


@ferramenta("Progresso das fases", "As fases do roteiro: versão, situação e quantas tarefas cada uma já fechou. Com `fase`, as tarefas dela.",
            {"fase": texto("número da fase (1 a 6), ou `fora` para o que não é de uma fase: estúdio, Unreal, Unity, aparelhos")})
def fases(fase=""):
    tabela = {c[0].split(".")[0]: c for c in registro.fases()}
    if fase and fase not in (*tabela, "fora"):
        raise base.Aviso(f"não há fase `{fase}`. Existem: " + ", ".join(tabela) + ", fora")
    for n in [fase] if fase else [*tabela, "fora"]:
        dela = [t for t in registro.tarefas() if _fase_da(t) == n]
        contas = [f"{q} {e}" for e in registro.ESTADOS_TAREFA if (q := sum(t["estado"] == e for t in dela))]
        if n == "fora":
            print("Fora das fases")
        else:
            nome, versao, situacao = tabela[n]
            print(f"{nome}" + (f" ({versao})" if versao != "—" else "") + f": {situacao}")
        print("  tarefas: " + (", ".join(contas) or "nenhuma no roteiro ainda"))
        if fase:
            base.tabela([(t["id"], t["estado"], t["tarefa"]) for t in dela])


@ferramenta("Tarefas do roteiro", "Tarefas do roadmap, na ordem de prioridade. Com `id`, a ordem de serviço inteira: arquivos, donos, testes e critérios.",
            {"id": texto("tarefa, como F4.6b"), "estado": texto("só as deste estado (padrão: todas as abertas)", registro.ESTADOS_TAREFA),
             "responsavel": texto("agente, como ucs-level", lambda: areas.atuais().agentes), "texto": texto("palavras do título")})
def tarefas(id="", estado="", responsavel="", texto=""):      # noqa: A002 (o nome do campo é o que se escreve no pedido)
    if id:
        return _comando("tarefa", id)
    palavras = base.simples(texto).split()
    achadas = [t for t in registro.tarefas() if (t["estado"] == estado if estado else t["estado"] in registro.ABERTAS)
               and (not responsavel or responsavel in t["responsavel"]) and all(p in base.simples(t["tarefa"]) for p in palavras)]
    print(f"tarefas {estado or 'abertas'}: {len(achadas)}")
    _listar([(t["id"], t["estado"], ", ".join(t["responsavel"]), t["tarefa"] + (f" (espera {', '.join(registro.bloqueios(t))})" if registro.bloqueios(t) else ""))
             for t in achadas], "use `estado`, `responsavel` ou `texto`")
    return 0


# --- O mapa ---
@ferramenta("Buscar no mapa", "Procura lugares do mapa e lojas das fachadas por nome, tipo, bairro ou distância de um ponto. Diz ID, bairro e posição em metros.",
            {"texto": texto("palavras do nome ou do ID, com ou sem acento"), "tipo": texto("ícone do lugar no mapa", lugares.tipos),
             "bairro": texto("ID do bairro", lambda: [b["id"] for b in lugares.bairros()]),
             "x": numero("centro da busca, metros para leste"), "z": numero("centro da busca, metros para o sul"),
             "raio": numero("metros em volta de x e z (padrão 150)")})
def buscar_lugar(texto="", tipo="", bairro="", x=None, z=None, raio=0.0):
    if (x is None) != (z is None):
        raise base.Aviso("para procurar em volta de um ponto, mande `x` e `z`")
    perto = None if x is None else (x, z)
    raio = raio or (150.0 if perto else 0.0)
    if raio and not perto:
        raise base.Aviso("`raio` precisa de `x` e `z`")
    todos = lugares.lugares()
    achados = lugares.procurar(todos, texto, tipo, bairro, perto, raio)
    nomes = lugares.tipos()

    def onde(l):
        return f"x {l['x']} z {l['z']}" + (f", a {l['distancia']:.0f} m" if perto else "")
    print(f"lugares: {len(achados)} de {len(todos)}")
    afinar = "afine com `texto`, `bairro` ou um ponto"
    linhas = [(l["id"], l["nome"], nomes.get(l["tipo"], "sem ícone") if l["no_mapa"] else "não aparece no mapa", l["bairro"], onde(l)) for l in achados]
    if len(linhas) > ITENS and not (texto or tipo or bairro or perto):
        base.tabela([(b["id"], b["name"], ", ".join(l["id"] for l in achados if l["bairro"] == b["id"]) or "nenhum") for b in lugares.bairros()])
    else:
        _listar(linhas, afinar)
    if tipo not in ("", "shop"):
        return
    aviso = lugares.aviso_das_camadas()
    lojas = lugares.lojas()
    if lojas is not None:
        achadas = lugares.procurar(lojas, texto, "", bairro, perto, raio)
        print(f"fachadas com letreiro: {len(achadas)} de {len(lojas)}")
        if texto or bairro or perto:
            _listar([(l["nome"], l["bairro"], onde(l)) for l in achadas], afinar)
    if aviso:
        print(aviso)


LUGAR_NOVO = {
    "id": texto("ID permanente: minúsculas sem acento, números e _, como padaria_princesa", pede=True), "nome": texto("como aparece no mapa", pede=True),
    "x": numero("metros para leste", pede=True), "z": numero("metros para o sul", pede=True), "tipo": texto("ícone; sem ele, só o nome", lugares.tipos),
    "no_mapa": sim_ou_nao("false: marca da história, que não aparece no mapa")}


def _arquivo_do_lugar(dados):
    try:
        return lugares.regiao_em(float(dados["x"]), float(dados["z"]))
    except (KeyError, TypeError, ValueError):
        return lugares.MUNDO


def _conferido(id, nome, x, z, tipo, no_mapa):      # noqa: A002
    """A linha que entra no mapa e o que dizer dela; com erro, nem a linha sai."""
    erros, avisos = lugares.conferir_novo(id, nome, x, z, tipo, no_mapa)
    if erros:
        raise base.Aviso("não dá para registrar: " + "; ".join(erros))
    linha = json.dumps(lugares.ficha(id, nome, x, z, tipo, no_mapa), ensure_ascii=False)
    return "\n".join([f"  {linha}", "bairro: " + (lugares.bairro_em(x, z) or "nenhum"), *(f"atenção: {a}" for a in avisos)])


# Prévia e gravação são duas ferramentas de propósito: liberar uma no Claude Code não pode liberar a outra junto.
@ferramenta("Conferir lugar novo", "Diz se um lugar novo cabe no mapa e mostra a linha que entraria, sem gravar. Use antes de registrar_lugar.", LUGAR_NOVO)
def conferir_lugar(id, nome, x, z, tipo="", no_mapa=True):      # noqa: A002
    print(f"nada foi gravado. Entraria em {lugares.regiao_em(x, z)}, no fim de `pois`:\n" + _conferido(id, nome, x, z, tipo, no_mapa))


@ferramenta("Registrar lugar no mapa", "Grava no mapa do jogo um lugar novo, já visto com conferir_lugar, e guarda antes uma cópia do arquivo. Não muda nem apaga lugar que existe.",
            LUGAR_NOVO, so_le=False, repete=False, muda=_arquivo_do_lugar)
def registrar_lugar(id, nome, x, z, tipo="", no_mapa=True):      # noqa: A002
    conferido = _conferido(id, nome, x, z, tipo, no_mapa)
    arquivo, linha, copia = lugares.registrar(id, nome, x, z, tipo, no_mapa)
    print(f"gravado em {arquivo}:{linha} (como estava antes: {copia})\n{conferido}")
    print("refeitos: " + (", ".join(conteudo.gerar()) or "nada"))
    print("falta: `testar` com nome=dados; dizer o que se faz ali em docs/02_MAPA_RIO.md; e ver no mapa (`ucs foto mapa`)")


# --- Recursos e dependências ---
@ferramenta("Biblioteca de recursos", "Modelos, texturas, materiais, sons e animações. Com `id`, a ficha: origem, licença, medidas, do que precisa e quem usa.",
            {"id": texto("recurso, como viatura"), "texto": texto("palavras do nome ou da descrição"),
             "categoria": texto("só desta categoria", lambda: biblioteca.CATEGORIAS), "estado": texto("só neste estado", lambda: biblioteca.ESTADOS)})
def recursos(id="", texto="", categoria="", estado=""):      # noqa: A002
    if id or not (texto or categoria or estado):
        return _comando("recursos", *([id] if id else []))
    palavras = base.simples(texto).split()
    achados = [(c, f["estado"], f["nome"] + ": " + f["descricao"]) for c, f in biblioteca.fichas().items()
               if (not categoria or f["categoria"] == categoria) and (not estado or f["estado"] == estado)
               and all(p in base.simples(f"{c} {f['nome']} {f['descricao']}") for p in palavras)]
    print(f"recursos: {len(achados)}")
    _listar(achados, "use `texto` ou `categoria`")
    return 0


@ferramenta("Dependências", "De quem um sistema, tarefa, recurso ou arquivo depende, quem depende dele e que testes rodar. Sem `alvo`, confere todas e diz o que quebrou.",
            {"alvo": texto("sistema (jogo.parceiro), tarefa (F4.6b), recurso (viatura) ou arquivo (src/core/util.gd)")})
def dependencias(alvo=""):
    if not alvo:
        return _todas_as_dependencias()
    if alvo in registro.sistemas():
        usa, usado = registro.dependencias()[alvo], registro.dependentes(alvo)
        s = registro.sistemas()[alvo]
        print(f"{alvo} — {s['nome']} ({s['estado']}, {s['responsavel']})")
        print("usa: " + (", ".join(sorted(usa)) or "nenhum outro"))
        print("é usado por: " + (", ".join(sorted(usado)) or "ninguém"))
        print("etapas a rodar: " + (", ".join(s.get("testes", [])) or "nenhuma; " + s.get("conferir", "")))
        return 0
    t = registro.tarefa(alvo)
    if t:
        print(f"{t['id']} {t['tarefa']} ({t['estado']})")
        print("depende de: " + (", ".join(f"{d} ({registro.tarefa(d)['estado']})" for d in t["depende"]) or "nada"))
        print("libera: " + (", ".join(x["id"] for x in registro.tarefas() if t["id"] in x["depende"]) or "nada"))
        return 0
    donos = [f"{f['categoria']}/{f['id']}" for f in biblioteca.fichas().values() if alvo in (f["id"], f"{f['categoria']}/{f['id']}")]
    if donos:
        for chave in donos:
            usam = [c for c, f in biblioteca.fichas().items() if chave in f["depende"]]
            print(f"{chave}\n  precisa de: " + (", ".join(biblioteca.fichas()[chave]["depende"]) or "nada"))
            print("  usado por: " + (", ".join(usam[:ITENS]) + (f" e mais {len(usam) - ITENS}" if len(usam) > ITENS else "") or "nenhum recurso"))
        return 0
    arquivo = base.relativo(alvo)
    if arquivo in base.arquivos():
        a = portao.alcance([arquivo])
        print(f"{arquivo} — de {areas.atuais().dono(arquivo)}, no sistema " + (", ".join(a["sistemas"]) or "nenhum"))
        print("sistemas que sentem a mudança: " + (", ".join(a["vizinhos"]) or "nenhum"))
        print("etapas a rodar: " + (", ".join(a["etapas"]) or "nenhuma"))
        vizinhas = a["etapas_vizinhas"]
        print("antes de juntar: " + (f"{len(vizinhas)} etapas, quase a bateria inteira" if len(vizinhas) > 2 * ITENS else ", ".join(vizinhas) or "nada além disso"))
        return 0
    raise base.Aviso(f"`{alvo}` não é sistema, tarefa, recurso nem arquivo do projeto. Procure com `python3 tools/studio/ucs.py buscar {alvo}`")


def _todas_as_dependencias():
    """As ligações que o registro afirma: entre sistemas, camadas, tarefas, recursos e as ferramentas de fora."""
    codigo = _comando("conferir", "sistemas", "codigo", "planejamento", "biblioteca", "ferramentas")
    essenciais = [f for f in ferramentas.todas().values() if f["classe"] == "essencial" and not f.get("parte_de")]
    faltam = [f["id"] for f in essenciais if ferramentas.achar(f).estado == "não"]
    print(f"ferramentas essenciais: {len(essenciais)}" + (", faltam nesta máquina: " + ", ".join(faltam) if faltam else ", todas nesta máquina"))
    presas = [f"{t['id']} (espera {', '.join(registro.bloqueios(t))})" for t in registro.tarefas()
              if t["estado"] in ("em andamento", "a fazer") and registro.bloqueios(t)]
    print("tarefas presas a outra: " + ("; ".join(presas) or "nenhuma"))
    return codigo


# --- Defeitos ---
@ferramenta("Defeitos registrados", "Os defeitos do jogo, do mais grave para o menos. Com `id`, o registro inteiro.",
            {"id": texto("como BUG-001"), "estado": texto("padrão: aberto", livro_de_defeitos.ESTADOS), "sistema": texto("ID do sistema"),
             "gravidade": texto("só desta gravidade", livro_de_defeitos.GRAVIDADES)})
def defeitos(id="", estado="aberto", sistema="", gravidade=""):      # noqa: A002
    if id:
        print(livro_de_defeitos.ficha(livro_de_defeitos.achar(id)))
        return
    ordem = livro_de_defeitos.GRAVIDADES.index
    achados = sorted((d for d in livro_de_defeitos.lista() if d["estado"] == estado and (not sistema or d["sistema"] == sistema)
                      and (not gravidade or d["gravidade"] == gravidade)), key=lambda d: ordem(d["gravidade"]))
    print(f"defeitos em estado {estado}: {len(achados)}")
    _listar([(d["id"], d["gravidade"], d["sistema"], d["o_que"]) for d in achados], "use `sistema` ou `gravidade`")


@ferramenta("Registrar defeito", "Registra um defeito do jogo ou, com `id`, completa ou muda o estado de um que já existe. Um novo precisa de o_que, repetir, esperado, gravidade e sistema.",
            {"o_que": texto("o que acontece, numa frase"), "repetir": texto("passos, e quantas vezes em quantas tentativas"),
             "esperado": texto("o que devia acontecer"), "gravidade": texto("da pior para a menor", livro_de_defeitos.GRAVIDADES),
             "sistema": texto("ID do sistema, como jogo.parceiro"), "desde": texto("quando começou (padrão: o commit de agora)"),
             "causa": texto("depois de achar, em uma frase"), "teste": texto("o teste que o segura"),
             "id": texto("defeito que já existe"), "estado": texto("para mudar: consertado pede `teste`; descartado pede `causa`", livro_de_defeitos.ESTADOS)},
            so_le=False, repete=False, muda=lambda dados: livro_de_defeitos.ARQUIVO)
def registrar_defeito(id="", **campos):      # noqa: A002
    d, copia = livro_de_defeitos.registrar(campos, id)
    print(f"{'mudou' if id else 'registrado'} em {livro_de_defeitos.ARQUIVO} (como estava antes: {copia})\n" + livro_de_defeitos.ficha(d))


# --- Conferir, testar e relatar ---
@ferramenta("Validar o projeto", "Confere registro, IDs, números, recursos, documentos, comandos e estrutura do código, em segundos, sem abrir o jogo.",
            {"assuntos": varios("só estes: " + ", ".join(conferencia.TODAS)), "avisos": sim_ou_nao("mostra também o que não reprova")})
def validar(assuntos=(), avisos=False):
    return _comando("conferir", *assuntos, *(["--avisos"] if avisos else []))


@ferramenta("Testar no jogo", "Abre o Godot sem janela e roda uma prova: `compilar` (todos os scripts), `dados` (o validador), um teste de tests/ ou uma etapa da bateria. Leva de segundos a minutos.",
            {"nome": texto("compilar, dados, um teste (como bus) ou uma etapa (como onibus_linhas)", pede=True),
             "casos": varios("só estes casos do teste, como _mapa"), "limite": numero(f"segundos (padrão 600, até {LIMITE_DO_JOGO})")}, so_le=False)
def testar(nome, casos=(), limite=600):
    import godot
    if not all(re.fullmatch(r"\w+", a) for a in (nome, *casos)):
        raise base.Aviso("nome e casos são só letras, números e `_`")
    if nome == "compilar":
        certo, linhas = godot.compilar()
        print("\n".join(linhas[-20:]))
        return 0 if certo else 1
    limite = max(10, min(int(limite), LIMITE_DO_JOGO))
    tipo, resto = registro.etapas().get(nome, ("teste", nome))
    if nome == "dados" or (base.RAIZ / f"tests/{nome}_test.tscn").is_file():
        tipo, resto = "teste", nome
    if tipo not in ("teste", "robo"):
        raise base.Aviso(f"a etapa `{nome}` só roda na bateria: `python3 tools/studio/ucs.py etapa {nome}`")
    motivo = godot.falta_importar()
    if motivo:
        certo, linhas = godot.compilar()
        if not certo:
            print("\n".join(linhas[-20:]))
            return 1
    argumentos = resto.split()
    r = godot.robo(argumentos, limite) if tipo == "robo" else godot.teste(argumentos[0], [*argumentos[1:], *casos], limite)
    print("\n".join(r.linhas(3 if r.certo else 25)))
    print(("certo" if r.certo else "FALHOU: " + (r.motivo or f"código {r.codigo}")) + f" em {r.segundos:.0f} s · registro: {base.relativo(r.registro)}")
    return 0 if r.certo else 1


@ferramenta("Gerar relatório", "Escreve um relatório em build/estudio/ e devolve só o resumo e o caminho. `projeto`: tudo o que se sabe. `mudancas`: o que mudou, de quem é e o que testar.",
            {"tipo": texto("padrão: projeto", ("projeto", "mudancas")), "desde": texto("para mudancas: ramo ou commit de onde comparar (padrão: o último commit)")},
            so_le=False)
def relatorio(tipo="projeto", desde=""):
    if tipo == "mudancas":
        mudados = base.alterados(desde or None)
        partes = [("Arquivos e donos", ["areas"]), ("Etapas ligadas ao que mudou", ["testes"])]
        partes = [(t, [*c, *(["--desde", desde] if desde else [])]) for t, c in partes] + ([("Quem pode sentir a mudança", ["impacto", *mudados])] if mudados else [])
        resumo = f"{len(mudados)} arquivo(s) mudaram desde {desde or 'o último commit'}"
        if mudados:
            a = portao.alcance(mudados)
            resumo += f"\nsistemas: {', '.join(a['sistemas']) or 'nenhum'}\netapas a rodar: {', '.join(a['etapas']) or 'nenhuma'}"
    else:
        partes = [("Situação", ["situacao"]), ("Conferência", ["conferir", "--avisos"]), ("Biblioteca de recursos", ["recursos"]),
                  ("Ferramentas de fora", ["ferramentas"]), ("Conectores MCP", ["ferramentas", "--mcp"])]
        resumo = _escrito(estado)[1]
        partes[1:1] = [("Fases", fases), ("Defeitos abertos", defeitos), ("Lugares do mapa", buscar_lugar)]
    texto_ = [f"# UCS: Rio Underworld {registro.versao()} — relatório de {time.strftime('%d/%m/%Y, %H:%M')}", ""]
    for titulo, parte in partes:
        texto_ += [f"## {titulo}", "", "```", _escrito(parte if callable(parte) else lambda p=parte: _comando(*p))[1], "```", ""]
    arquivo = base.relativo(base.saida() / f"relatorio_{tipo}.md")
    base.gravar(arquivo, "\n".join(texto_))
    print(f"escrito: {arquivo} ({len(partes)} seções)\n{resumo}")
