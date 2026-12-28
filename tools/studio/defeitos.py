"""Os defeitos do jogo: registrar, procurar e dar por consertado, no formato de Documentation/TESTING_GUIDE.md §9.

Ficam em Documentation/registry/bugs.json, um por linha, junto dos outros registros: vão no mesmo commit do conserto, funcionam
sem rede e `ucs conferir defeitos` os confere. Nada se apaga: defeito consertado aponta o teste que o segura, e o que não era
defeito fica como descartado, com o motivo.
"""

import json
import re
import time

import base
import registro

ARQUIVO = "Documentation/registry/bugs.json"
ESTADOS = ("aberto", "consertado", "descartado")
GRAVIDADES = ("trava o jogo", "perde progresso", "atrapalha", "feio")      # da pior para a menor
ROTULOS = {"o_que": "O quê", "repetir": "Como repetir", "esperado": "Esperado", "desde": "Desde quando", "gravidade": "Gravidade",
           "causa": "Causa", "teste": "Teste"}
OBRIGATORIOS = ("o_que", "repetir", "esperado", "gravidade", "sistema")
CAMPOS = ("id", "estado", "gravidade", "sistema", "data", "o_que", "repetir", "esperado", "desde", "causa", "teste")
TEXTO_MAXIMO = 400      # letras por campo: o registro diz o que é; a investigação fica no commit


def lista():
    return base.ler_json(ARQUIVO)["defeitos"]


def achar(ident):
    for d in lista():
        if d["id"].lower() == ident.lower():
            return d
    raise base.Aviso(f"não há defeito `{ident}` em {ARQUIVO}")


def abertos():
    """Os que ainda não foram consertados, do mais grave para o menos."""
    return sorted((d for d in lista() if d["estado"] == "aberto"), key=lambda d: GRAVIDADES.index(d["gravidade"]))


def problemas(d):
    """O que está errado num registro, em frases curtas."""
    faltam = [c for c in OBRIGATORIOS if not str(d.get(c) or "").strip()]
    if faltam:
        yield "falta " + ", ".join(f"`{c}`" for c in faltam)
    for c in ("o_que", "repetir", "esperado", "desde", "causa", "teste"):
        texto = str(d.get(c) or "")
        if len(texto) > TEXTO_MAXIMO:
            yield f"`{c}` tem {len(texto)} letras (até {TEXTO_MAXIMO})"
        if not texto.isprintable():
            yield f"`{c}` tem de caber numa linha, sem quebra"
    if d.get("gravidade") and d["gravidade"] not in GRAVIDADES:
        yield f"gravidade `{d['gravidade']}` não existe (use {', '.join(GRAVIDADES)})"
    if d.get("sistema") and d["sistema"] not in registro.sistemas():
        parecidos = [i for i in registro.sistemas() if d["sistema"].split(".")[-1].lower() in i]
        yield f"sistema `{d['sistema']}` não existe em {base.SISTEMAS}" + (". Parecidos: " + ", ".join(parecidos) if parecidos else "")
    if d.get("estado") not in ESTADOS:
        yield f"estado `{d.get('estado')}` não existe (use {', '.join(ESTADOS)})"
    if d.get("estado") == "consertado" and not str(d.get("teste") or "").strip():
        yield "consertado sem `teste`: diga o que o segura (uma etapa da bateria, ou como se confere)"
    if d.get("estado") == "descartado" and not str(d.get("causa") or "").strip():
        yield "descartado sem `causa`: diga por que não é defeito"


def _texto(dados):
    linhas = ",\n".join("\t\t" + json.dumps({c: d[c] for c in CAMPOS if d.get(c)}, ensure_ascii=False) for d in dados["defeitos"])
    doc = json.dumps(dados["_doc"], ensure_ascii=False, indent="\t").replace("\n", "\n\t")
    return '{\n\t"_doc": ' + doc + ',\n\t"defeitos": [' + ("\n" + linhas + "\n\t" if linhas else "") + "]\n}\n"


def registrar(campos, ident=""):
    """Um defeito novo ou, com `ident`, os campos que mudaram num que já existe. Devolve (registro, cópia do arquivo como estava)."""
    campos = {c: " ".join(str(v).split()) for c, v in campos.items() if v not in (None, "")}
    tranca = base.trancar(base.saida() / "defeitos.tranca")
    if tranca is None:
        raise base.Aviso("outro processo está gravando os defeitos: tente de novo")
    try:
        dados = base.ler_json(ARQUIVO)
        todos = dados["defeitos"]
        if ident:
            d = next((x for x in todos if x["id"].lower() == ident.lower()), None)
            if d is None:
                raise base.Aviso(f"não há defeito `{ident}` em {ARQUIVO}")
            d.update(campos)
        else:
            igual = next((x for x in todos if x["estado"] == "aberto" and x["sistema"] == campos.get("sistema")
                          and base.simples(x["o_que"]) == base.simples(campos.get("o_que", ""))), None)
            if igual:
                raise base.Aviso(f"já está registrado: {igual['id']}. Para acrescentar algo, mande o `id`")
            numero = max([int(x["id"][4:]) for x in todos], default=0) + 1
            d = {"id": f"BUG-{numero:03d}", "estado": "aberto", "data": time.strftime("%Y-%m-%d"), **campos}
            d.setdefault("desde", _agora())
            todos.append(d)
        ruins = list(problemas(d))
        if ruins:
            raise base.Aviso("; ".join(ruins))
        return d, base.trocar(ARQUIVO, _texto(dados))
    finally:
        tranca.close()


def _agora():
    try:
        return "visto em " + base.git("rev-parse", "--short", "HEAD").strip()
    except base.Aviso:
        return ""


def ficha(d):
    """O registro para ler, com os nomes do guia de testes."""
    linhas = [f"{d['id']} · {d['estado']} · {d['sistema']} · {d['data']}"]
    return "\n".join(linhas + [f"  {r}: {d[c]}" for c, r in ROTULOS.items() if d.get(c)])


def conferir():
    """Para `ucs conferir defeitos`: registros completos, na ordem, sem ID repetido, e o arquivo no formato de sempre."""
    dados = base.ler_json(ARQUIVO)
    fora, vistos = [], []
    for d in dados["defeitos"]:
        ident = str(d.get("id", "?"))
        if not re.fullmatch(r"BUG-\d{3,}", ident):
            fora.append(("erro", ARQUIVO, f"{ident}: o ID é BUG- e três algarismos"))
        elif vistos and int(ident[4:]) <= vistos[-1]:
            fora.append(("erro", ARQUIVO, f"{ident}: fora de ordem ou repetido"))
        else:
            vistos.append(int(ident[4:]))
        fora += [("erro", ARQUIVO, f"{ident}: {p}") for p in problemas(d)]
        sobram = [c for c in d if c not in CAMPOS]
        if sobram:
            fora.append(("erro", ARQUIVO, f"{ident}: campo que não existe: " + ", ".join(sobram)))
    if not fora and base.ler(ARQUIVO) != _texto(dados):
        fora.append(("erro", ARQUIVO, "fora do formato (um registro por linha): use `ucs chamar registrar_defeito` para escrever nele"))
    return fora
