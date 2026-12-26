"""Quem cuida de cada arquivo e o que cada agente pode mexer. Usado pelo cadeado (guarda.py) e pelo ucs.py."""

import datetime
import json
from functools import lru_cache
from pathlib import Path

import base

AUTORIZACOES = ".claude/autorizacoes.json"
DIRETOR = "ucs-director"
PRAZO = 8      # horas que vale uma autorização, se ninguém disser outra coisa


class Areas:
    def __init__(self, raiz=base.RAIZ):
        with open(Path(raiz) / base.AREAS, encoding="utf-8") as entrada:
            dados = json.load(entrada)
        self.agentes = dados["agentes"]
        self.grupos = dados.get("grupos", {})
        self.regras = dados["regras"]

    def regra(self, caminho):
        """A última regra que casa com o caminho (os .uid e .import do Godot seguem o arquivo deles)."""
        for fim in (".uid", ".import"):
            caminho = caminho[:-len(fim)] if caminho.endswith(fim) else caminho
        for r in reversed(self.regras):
            if _casa(r["caminho"], caminho):
                return r
        return None

    def dono(self, caminho):
        r = self.regra(caminho)
        return r["dono"] if r else ""

    def tambem(self, caminho):
        r = self.regra(caminho)
        nomes = []
        for n in (r or {}).get("tambem", []):
            nomes += self.grupos.get(n, [n])
        return [n for n in dict.fromkeys(nomes) if n != r["dono"]]

    def pode(self, agente, caminho):
        r = self.regra(caminho)
        return bool(r) and (agente == r["dono"] or agente in self.tambem(caminho))

    def areas_de(self, agente):
        """Os padrões de que o agente é dono, para explicar a ele onde pode trabalhar."""
        return [r["caminho"] for r in self.regras if r["dono"] == agente and r["caminho"] != "**"]


def _casa(padrao, caminho):
    """`{a,b}` pode conter curingas nas regras das áreas."""
    if "{" in padrao:
        inicio, resto = padrao.split("{", 1)
        meio, fim = resto.split("}", 1)
        return any(_casa(inicio + m + fim, caminho) for m in meio.split(","))
    return base.casa(padrao, caminho)


@lru_cache(maxsize=None)
def atuais():
    return Areas()


# --- Autorizações: exceções com motivo e prazo, na cópia principal e fora do git ---
def _arquivo(raiz):
    return base.principal(raiz) / AUTORIZACOES


def autorizacoes(raiz=base.RAIZ):
    """As que ainda valem."""
    alvo = _arquivo(raiz)
    try:
        lista = json.loads(alvo.read_text(encoding="utf-8")).get("autorizacoes", [])
    except (OSError, ValueError, AttributeError):
        return []
    agora = datetime.datetime.now(datetime.timezone.utc)
    validas = []
    for a in lista:
        try:
            if datetime.datetime.fromisoformat(a["ate"]) > agora:
                validas.append(a)
        except (KeyError, TypeError, ValueError):
            continue
    return validas


def autorizado(agente, caminho, raiz=base.RAIZ):
    return any(a.get("agente") == agente and _casa(a.get("arquivo", ""), caminho) for a in autorizacoes(raiz))


def gravar_autorizacoes(lista, raiz=base.RAIZ):
    alvo = _arquivo(raiz)
    alvo.parent.mkdir(parents=True, exist_ok=True)
    alvo.write_text(json.dumps({
        "_doc": "Exceções temporárias às áreas dos agentes. Escrito por `ucs.py autorizar` e `ucs.py revogar`; não vai para o git.",
        "autorizacoes": lista}, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")


def autorizar(agente, arquivo, motivo, horas=PRAZO, por="", raiz=base.RAIZ):
    ate = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=horas)
    lista = [a for a in autorizacoes(raiz) if not (a["agente"] == agente and a["arquivo"] == arquivo)]
    nova = {"agente": agente, "arquivo": arquivo, "motivo": motivo, "por": por or "conversa principal",
            "ate": ate.isoformat(timespec="seconds")}
    gravar_autorizacoes(lista + [nova], raiz)
    return nova


def revogar(agente=None, arquivo=None, raiz=base.RAIZ):
    antes = autorizacoes(raiz)
    ficam = [a for a in antes if not ((agente in (None, a["agente"])) and (arquivo in (None, a["arquivo"])))]
    gravar_autorizacoes(ficam, raiz)
    return len(antes) - len(ficam)
