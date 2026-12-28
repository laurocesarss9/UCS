#!/usr/bin/env python3
"""servidor.py — o UCS Development MCP: liga o Claude Code, ou outro cliente MCP, às ferramentas do projeto.

Fala o protocolo pela entrada e pela saída padrão, uma mensagem JSON por linha: sem rede, sem porta, sem senha e só com a
biblioteca padrão do Python. O que cada ferramenta faz está em servicos.py; aqui cada chamada vira um processo novo do `ucs`:

- ele lê os arquivos como estão agora: nada fica guardado de uma chamada para outra;
- o que a ferramenta imprime nunca se mistura com o protocolo, e um defeito nela derruba só a chamada;
- desistir de uma chamada, ou fechar a conversa, encerra o que ela abriu: a entrada do processo se fecha, e ele trata isso
  como um Ctrl+C. Vale até se este servidor morrer de repente, porque a entrada se fecha junto.

Atende as duas gerações do protocolo: a que abre a conversa com `initialize` e a que manda a versão em cada pedido (2026-07-28).
Quem o liga é o .mcp.json da raiz. Como se usa: Documentation/UCS_DEVELOPMENT_MCP.md.
"""

import json
import os
import signal
import subprocess
import sys
import threading
from pathlib import Path

UCS = Path(__file__).resolve().with_name("ucs.py")
IDENTIDADE = {"name": "ucs", "title": "UCS Development MCP", "version": "1.0.0"}
VERSOES = ("2026-07-28",)                           # a versão vem em cada pedido
VERSOES_DE_CONVERSA = ("2025-11-25", "2025-06-18")      # a versão se combina no `initialize`
META = "io.modelcontextprotocol/"
JUNTAS = 4              # chamadas ao mesmo tempo; as que abrem o jogo ainda esperam a vaga delas (godot.Vagas)
TEMPO = 1700            # segundos de uma chamada: com meia hora de silêncio o cliente desiste, e é melhor que ele tenha resposta
PARAR = 8               # segundos para a ferramenta fechar o que abriu, antes de ser encerrada à força
GUARDAR = 300000        # milissegundos que o cliente pode guardar a lista de ferramentas
INSTRUCOES = (
    "Ferramentas do projeto UCS: Rio Underworld, um jogo em Godot. Procure aqui quando a conversa pedir: em que pé está o projeto, "
    "as fases e as tarefas do roteiro; um lugar, loja ou bairro do mapa, ou pôr um lugar novo nele; a ficha, a licença e as medidas "
    "de um recurso; de quem um sistema ou arquivo depende e o que testar; defeitos do jogo, para consultar ou registrar; validar "
    "dados e documentos; rodar um teste no jogo; gerar um relatório. As respostas saem dos arquivos do projeto na hora e vêm curtas: "
    "para o detalhe, mande o `id`. Só registrar_lugar e registrar_defeito mudam o projeto: guardam antes uma cópia do arquivo e nunca "
    "apagam nada. Antes de registrar_lugar, use conferir_lugar. Regras e números do jogo se leem em Documentation/.")
PEDIDO_RUIM, METODO_DESCONHECIDO, DADO_RUIM, DEFEITO, NAO_E_JSON, VERSAO_DESCONHECIDA = -32600, -32601, -32602, -32603, -32700, -32022


class Erro(Exception):
    """Um erro do protocolo, para quem fez o pedido."""

    def __init__(self, codigo, mensagem, dados=None):
        super().__init__(mensagem)
        self.corpo = {"code": codigo, "message": mensagem, **({"data": dados} if dados else {})}


class Chamada:
    """Um processo do `ucs` a serviço de um pedido."""

    def __init__(self):
        self.processo = None
        self.parada = ""      # por que parou antes do fim: "desistiu" ou "demorou"
        self.tranca = threading.Lock()

    def rodar(self, ferramenta, dados):
        """(código de saída, o que a ferramenta respondeu); None se desistiram antes de começar."""
        extra = {"creationflags": subprocess.CREATE_NO_WINDOW} if os.name == "nt" else {"start_new_session": True}
        ambiente = {**os.environ, "PYTHONUTF8": "1", "PYTHONDONTWRITEBYTECODE": "1", "NO_COLOR": "1"}
        with self.tranca:
            if self.parada:
                return None
            self.processo = subprocess.Popen([sys.executable, str(UCS), "chamar", *([ferramenta] if ferramenta else []), "--json"],
                                             cwd=UCS.parents[2], env=ambiente, stdin=subprocess.PIPE, stdout=subprocess.PIPE, **extra)
        relogio = threading.Timer(TEMPO, self.parar, ["demorou"])
        relogio.daemon = True
        relogio.start()
        try:
            try:
                self.processo.stdin.write(json.dumps(dados).encode("ascii") + b"\n")
                self.processo.stdin.flush()      # e fica aberta: fechá-la é o sinal de parar
            except OSError:
                pass      # morreu antes de ler; o código de saída conta
            resposta = self.processo.stdout.read().decode("utf-8", "replace")
            return self.processo.wait(), resposta
        finally:
            relogio.cancel()
            self.fechar_entrada()
            self.processo.stdout.close()

    def fechar_entrada(self):
        try:
            self.processo.stdin.close()
        except OSError:
            pass

    def parar(self, motivo="desistiu"):
        """Pede para parar; o que não parar em alguns segundos é encerrado, com o que tiver aberto."""
        with self.tranca:
            self.parada = self.parada or motivo
        if self.processo is None:
            return
        self.fechar_entrada()
        try:
            self.processo.wait(PARAR)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                subprocess.run(["taskkill", "/T", "/F", "/PID", str(self.processo.pid)], capture_output=True)
            else:
                os.killpg(self.processo.pid, signal.SIGKILL)


class Servidor:
    def __init__(self, entrada, saida):
        self.entrada, self.saida = entrada, saida
        self.escrita, self.tranca, self.vez = threading.Lock(), threading.Lock(), threading.Semaphore(JUNTAS)
        self.abertas = {}          # id do pedido → Chamada
        self.conversa = False      # este cliente abriu com `initialize`

    # --- Receber ---
    def atender(self):
        try:
            for linha in self.entrada:
                if linha.strip():
                    self.receber(linha)
        finally:
            self.encerrar()

    def receber(self, linha):
        try:
            m = json.loads(linha)
        except ValueError:
            return self.mandar({"error": Erro(NAO_E_JSON, "a linha não é JSON").corpo})
        ident = m.get("id") if isinstance(m, dict) else None
        if not isinstance(m, dict) or not isinstance(m.get("method"), str) or not isinstance(m.get("params") or {}, dict) \
                or isinstance(ident, bool) or not isinstance(ident, (str, int, type(None))):
            return self.mandar({"error": Erro(PEDIDO_RUIM, "não é um pedido JSON-RPC").corpo})
        metodo, dados = m["method"], m.get("params") or {}
        if "id" not in m:
            if metodo == "notifications/cancelled":
                with self.tranca:
                    chamada = self.abertas.pop(dados.get("requestId"), None)
                if chamada:
                    threading.Thread(target=chamada.parar, daemon=True).start()
            return None
        try:
            resultado = self.responder(ident, metodo, dados)
        except Erro as erro:
            return self.mandar({"id": ident, "error": erro.corpo})
        return None if resultado is None else self.mandar({"id": ident, "result": resultado})

    def mandar(self, mensagem):
        corpo = json.dumps({"jsonrpc": "2.0", **mensagem}, ensure_ascii=False).encode("utf-8") + b"\n"
        with self.escrita:
            try:
                self.saida.write(corpo)
                self.saida.flush()
            except (OSError, ValueError):
                pass      # o cliente foi embora: a entrada também vai fechar

    # --- Responder ---
    def responder(self, ident, metodo, dados):
        """O resultado do pedido, ou None quando ele sai depois, por outra linha de trabalho."""
        if metodo == "initialize":
            pedida = dados.get("protocolVersion")
            self.conversa = True
            return {"protocolVersion": pedida if pedida in VERSOES_DE_CONVERSA else VERSOES_DE_CONVERSA[0],
                    "capabilities": {"tools": {}}, "serverInfo": IDENTIDADE, "instructions": INSTRUCOES}
        moderno = self.moderno(dados)
        if metodo == "server/discover" and moderno:
            return self.completo({"supportedVersions": list(VERSOES), "capabilities": {"tools": {}}, "instructions": INSTRUCOES,
                                  "ttlMs": GUARDAR, "cacheScope": "private"})
        if metodo == "ping" and not moderno:
            return {}
        if metodo == "tools/list":
            return self.depois(ident, self.listar, moderno, moderno)
        if metodo == "tools/call":
            nome, argumentos = dados.get("name"), dados.get("arguments") or {}
            if not isinstance(nome, str) or not nome or not isinstance(argumentos, dict):
                raise Erro(DADO_RUIM, "tools/call pede `name` e `arguments`")
            return self.depois(ident, self.chamar, moderno, nome, argumentos)
        raise Erro(METODO_DESCONHECIDO, f"método desconhecido: {metodo}")

    def moderno(self, dados):
        """O pedido traz a versão nele mesmo? Sem versão e sem `initialize` antes, não há como atender."""
        meta = dados.get("_meta") if isinstance(dados.get("_meta"), dict) else {}
        versao = meta.get(META + "protocolVersion")
        if versao is None:
            if self.conversa:
                return False
            raise Erro(DADO_RUIM, f"falta `{META}protocolVersion` em `_meta` (ou comece com initialize)")
        if versao not in VERSOES:
            raise Erro(VERSAO_DESCONHECIDA, "Unsupported protocol version", {"supported": list(VERSOES), "requested": versao})
        if not isinstance(meta.get(META + "clientCapabilities"), dict):
            raise Erro(DADO_RUIM, f"falta `{META}clientCapabilities` em `_meta`")
        return True

    @staticmethod
    def completo(resultado):
        return {"resultType": "complete", **resultado, "_meta": {META + "serverInfo": IDENTIDADE}}

    def depois(self, ident, funcao, moderno, *dados):
        """Roda numa linha de trabalho própria: enquanto um teste corre, o servidor continua respondendo."""
        chamada = Chamada()
        with self.tranca:
            if ident in self.abertas:
                raise Erro(PEDIDO_RUIM, f"já há um pedido aberto com o id {ident}")
            self.abertas[ident] = chamada

        def trabalhar():
            try:
                with self.vez:
                    resultado = funcao(chamada, *dados)
                mensagem = {"result": self.completo(resultado) if moderno else resultado} if resultado else None
            except Erro as erro:
                mensagem = {"error": erro.corpo}
            except Exception as erro:      # um defeito daqui é resposta também: quem pediu não pode ficar esperando
                print(f"servidor.py: {type(erro).__name__}: {erro}", file=sys.stderr)
                mensagem = {"error": Erro(DEFEITO, f"{type(erro).__name__}: {erro}").corpo}
            with self.tranca:
                ainda = self.abertas.pop(ident, None) is chamada
            if ainda and mensagem:      # de um pedido cancelado não se manda mais nada
                self.mandar({"id": ident, **mensagem})
        threading.Thread(target=trabalhar, daemon=True).start()

    def listar(self, chamada, moderno):
        saida = chamada.rodar("", {})
        if saida is None:
            return None
        try:
            return {"tools": json.loads(saida[1]), **({"ttlMs": GUARDAR, "cacheScope": "private"} if moderno else {})}
        except ValueError:
            raise Erro(DEFEITO, f"as ferramentas não abriram (código {saida[0]}); o motivo está no registro do servidor") from None

    def chamar(self, chamada, nome, argumentos):
        saida = chamada.rodar(nome, argumentos)
        if saida is None:
            return None
        codigo, resposta = saida
        if codigo == 3:
            raise Erro(DADO_RUIM, resposta.strip())
        if chamada.parada == "demorou":
            resposta = f"passou de {TEMPO // 60} minutos e foi encerrada; no terminal não há esse limite"
        elif not resposta.strip():
            resposta = f"a ferramenta não respondeu (código {codigo}); o motivo está no registro do servidor"
        return {"content": [{"type": "text", "text": resposta.strip()}], "isError": codigo not in (0, 1) or bool(chamada.parada)}

    def encerrar(self):
        with self.tranca:
            abertas, self.abertas = list(self.abertas.values()), {}
        paradas = [threading.Thread(target=c.parar, daemon=True) for c in abertas]
        for p in paradas:
            p.start()
        for p in paradas:
            p.join(PARAR + 2)


def main():
    def sair(*_):
        signal.signal(signal.SIGINT, signal.SIG_IGN)      # daqui em diante é só fechar o que está aberto
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        raise SystemExit(0)
    signal.signal(signal.SIGINT, sair)
    signal.signal(signal.SIGTERM, sair)
    Servidor(sys.stdin.buffer, sys.stdout.buffer).atender()
    return 0


if __name__ == "__main__":
    sys.exit(main())
