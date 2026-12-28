"""O portão de qualidade: sete critérios para dizer se uma mudança está pronta, olhando para o que ela tocou.

Cada critério junta o que a máquina confere sozinha e o que só se vê jogando ou olhando uma foto. O que é de olhar fica na
lista como pendente: quem entrega diz que olhou. Uma mudança só está pronta com tudo passando e o de olhar, olhado.
"""

import datetime
import re

import base
import codigo
import conferencia
import registro

CRITERIOS = (
    "Qualidade do código", "Desempenho", "Estabilidade", "Compatibilidade", "Consistência visual", "Experiência do jogador",
    "Integração entre sistemas")
CODIGO, DESEMPENHO, ESTABILIDADE, COMPATIBILIDADE, VISUAL, JOGADOR, INTEGRACAO = range(7)
SINAIS = {"ok": "[ok]   ", "falha": "[FALHA]", "olhar": "[olhar]", "falta": "[falta]"}

# Por qual critério responde cada assunto de `ucs.py conferir`.
CRITERIO_DA_CONFERENCIA = {
    "codigo": CODIGO, "ids": COMPATIBILIDADE, "recursos": COMPATIBILIDADE, "numeros": COMPATIBILIDADE, "ferramentas": INTEGRACAO,
    "biblioteca": COMPATIBILIDADE, "defeitos": ESTABILIDADE,
    "sistemas": INTEGRACAO, "equipe": INTEGRACAO, "planejamento": INTEGRACAO, "documentos": INTEGRACAO,
    "comandos": INTEGRACAO}
# Etapas que respondem por um critério próprio; as outras são de estabilidade.
ETAPAS_DE_CRITERIO = {
    COMPATIBILIDADE: r"salvar|bot_salvo_antigo", VISUAL: r"telas|personagens|rostos", JOGADOR: r"bot_.*",
    DESEMPENHO: r"streaming|multidao"}
# Que fotos refazer quando se mexe em quê (`ucs.py foto <nome>`).
FOTOS = (
    ("src/ui/**", "ui"), ("src/characters/**", "character"), ("src/characters/face*", "face"), ("src/vehicles/body/**", "vehicle"),
    ("src/vehicles/moto*", "moto"), ("src/vehicles/{driv*,vehicle*,cabin*}", "drive"), ("src/traffic/**", "traffic"),
    ("src/npc/**", "crowd"), ("src/police/calls/**", "call"), ("src/police/custody*", "custody"), ("src/police/**", "police"),
    ("src/combat/**", "combat"), ("src/investigation/**", "evidence"), ("src/world/shops/**", "shop"), ("src/world/**", "mundo"),
    ("data/world/**", "mundo"), ("data/cinematics/**", "story"), ("data/dialogues/**", "talk"), ("shaders/**", "mundo"))
# Que medição refazer.
MEDICOES = (
    ("src/traffic/**", "traffic"), ("src/vehicles/**", "traffic"), ("data/vehicles/modelos.json", "vehicle"), ("src/npc/**", "crowd"),
    ("src/characters/**", "crowd"), ("src/police/**", "police"), ("src/combat/**", "police"), ("src/world/**", "traffic"),
    ("src/core/quality_profiles.gd", "traffic"))


def alcance(arquivos):
    """{sistemas tocados, etapas deles, quem depende deles, etapas de quem depende}."""
    tocados = {}
    for a in arquivos:
        for ident in registro.sistemas_de(a):
            tocados.setdefault(ident, []).append(a)
    diretas = [e for e in registro.etapas() if any(e in registro.etapas_de(a) for a in arquivos)]
    vizinhos = {}
    for ident in tocados:
        for outro in registro.dependentes(ident):
            if outro not in tocados:
                vizinhos.setdefault(outro, []).append(ident)
    delas = {e for v in vizinhos for e in registro.sistemas()[v].get("testes", [])} - set(diretas)
    return {"sistemas": tocados, "etapas": diretas, "vizinhos": vizinhos, "etapas_vizinhas": [e for e in registro.etapas() if e in delas]}


def _pedidos(tabela, arquivos):
    return list(dict.fromkeys(nome for padrao, nome in tabela for a in arquivos if conferencia.areas._casa(padrao, a)))


def _criterio_da_etapa(etapa):
    for criterio, padrao in ETAPAS_DE_CRITERIO.items():
        if re.fullmatch(padrao, etapa):
            return criterio
    return ESTABILIDADE


def avaliar(arquivos, modo="normal"):
    """[(critério, situação, texto)]. `rapido` não abre o jogo além de compilar e validar; `completo` roda a bateria toda."""
    import godot
    fora = []
    a = alcance(arquivos)
    do_jogo = [x for x in arquivos if x.startswith(("src/", "data/", "shaders/", "assets/", "scenes/", "project.godot", "tests/", "tools/"))
               and not x.startswith("tools/studio/")]

    # o que se confere sem abrir o jogo
    for nome, achados in conferencia.rodar().items():
        erros = [x for x in achados if x[0] == "erro"]
        titulo, criterio = conferencia.TODAS[nome][0], CRITERIO_DA_CONFERENCIA[nome]
        if erros:
            fora += [(criterio, "falha", f"{titulo}: {onde}: {m}") for _, onde, m in erros[:6]]
            if len(erros) > 6:
                fora.append((criterio, "falha", f"{titulo}: mais {len(erros) - 6} (veja `ucs.py conferir {nome}`)"))
        else:
            fora.append((criterio, "ok", titulo))
    if do_jogo:
        certo, linhas = godot.compilar()
        fora.append((CODIGO, "ok" if certo else "falha", "compila: " + ("; ".join(linhas[-3:]) if linhas else "sem resposta")))
        if not certo:
            return fora, a      # sem compilar, nenhum teste diz nada

    # etapas da bateria
    if modo == "completo":
        escolhidas = list(registro.etapas())
    elif modo == "rapido":
        escolhidas = ["dados"] if any(x.startswith("data/") for x in arquivos) else []
    else:
        escolhidas = list(a["etapas"])
        if any(x.startswith(("data/", "src/world/")) for x in arquivos):
            escolhidas.append("dados")
    if escolhidas:
        escolhidas = set(escolhidas)
        _, pasta = godot.bateria((lambda e: True) if modo == "completo" else escolhidas.__contains__, "portao")
        for e in registro.etapas():
            if e in escolhidas and (pasta / f"{e}.log").is_file():
                ruim = (pasta / f"{e}.falhou").exists()
                fora.append((_criterio_da_etapa(e), "falha" if ruim else "ok", f"etapa {e}" + (f" (registro: {pasta / e}.log)" if ruim else "")))
            elif e in escolhidas:
                fora.append((_criterio_da_etapa(e), "falha", f"etapa {e}: não rodou"))
    pendentes = [e for e in a["etapas"] if e not in set(escolhidas)]
    if pendentes:
        fora.append((ESTABILIDADE, "falta", "etapas destes sistemas que não rodaram: " + ", ".join(pendentes)))
    if a["vizinhos"] and modo != "completo":
        por_uso = {}
        for v, usados in a["vizinhos"].items():
            por_uso.setdefault(", ".join(usados), []).append(v)
        quem = "; ".join(f"quem usa {u}: " + ", ".join(vs[:8]) + (" e outros" if len(vs) > 8 else "") for u, vs in por_uso.items())
        fora.append((INTEGRACAO, "falta", f"{len(a['vizinhos'])} sistemas usam o que mudou e não foram testados ({quem}). "
                     "Antes de juntar: `ucs.py portao --completo`"))
    elif do_jogo:
        fora.append((INTEGRACAO, "ok", "quem usa os sistemas tocados também foi testado" if a["vizinhos"] else "nenhum outro sistema usa o que mudou"))

    # o que só se vê
    for nome in _pedidos(FOTOS, arquivos):
        fora.append((VISUAL, "olhar", f"`ucs.py foto {nome}`: veja as imagens (nada cortado, atravessado, piscando ou fora do estilo)"))
    if any(x.startswith("shaders/") for x in arquivos):
        fora.append((VISUAL, "olhar", "sombreador mudou: a mesma foto com `--render mobile` e `--render gl_compatibility`"))
    for nome in _pedidos(MEDICOES, arquivos):
        perfis = " e ".join(f"`ucs.py medir {nome} --perfil {p}`" for p in ("baixo", "alto")) if nome != "vehicle" else "`ucs.py medir vehicle`"
        fora.append((DESEMPENHO, "olhar", f"{perfis}: compare com a tabela de TESTING_GUIDE.md"))
    for ident in a["sistemas"]:
        s = registro.sistemas()[ident]
        if s.get("conferir"):
            fora.append((JOGADOR, "olhar", f"{ident}: {s['conferir']}"))
    if any(x.startswith("src/core/") or x.startswith("src/ui/") for x in arquivos):
        fora.append((COMPATIBILIDADE, "olhar", "teclado e mouse, controle e toque: as três entradas fazem o mesmo"))
    for criterio in range(len(CRITERIOS)):
        if not any(c == criterio for c, _, _ in fora):
            fora.append((criterio, "ok", "nada desta mudança pede conferência aqui"))
    return fora, a


def imprimir(resultado, arquivos, modo):
    """Mostra no terminal e grava em build/estudio/portao.md. Devolve quantas falhas houve."""
    fora, a = resultado
    linhas = [f"# Portão de qualidade — {datetime.datetime.now():%d/%m/%Y %H:%M}", "",
              f"Modo: {modo}. Arquivos mudados: {len(arquivos)}. Sistemas: {', '.join(a['sistemas']) or 'nenhum'}.", ""]
    for criterio, titulo in enumerate(CRITERIOS):
        base.titulo(f"{criterio + 1}. {titulo}")
        linhas += [f"## {criterio + 1}. {titulo}", ""]
        for c, situacao, texto in fora:
            if c == criterio:
                tom = {"ok": "32", "falha": "31", "olhar": "33", "falta": "33"}[situacao]
                print("  " + base.cor(SINAIS[situacao], tom), texto)
                linhas.append(f"- [{'x' if situacao == 'ok' else ' '}] {'' if situacao == 'ok' else '**' + situacao + '** '}{texto}")
        linhas.append("")
    falhas = sum(1 for _, s, _ in fora if s == "falha")
    olhar = sum(1 for _, s, _ in fora if s in ("olhar", "falta"))
    fim = ("PORTÃO FECHADO: " + f"{falhas} falha(s)." if falhas else "Sem falhas automáticas.") + (
        f" Falta olhar ou rodar {olhar} item(ns): diga no relatório o que viu em cada um." if olhar else "")
    print("\n" + base.cor(fim, "1"))
    alvo = base.saida() / "portao.md"
    alvo.write_text("\n".join(linhas + [fim, ""]), encoding="utf-8")
    print(f"Relatório: {alvo.relative_to(base.RAIZ)}")
    return falhas


def tamanho_do_projeto():
    """Números do código para o painel do Diretor."""
    indice = codigo.indice()
    return len(indice), sum(s.linhas for s in indice.values())
