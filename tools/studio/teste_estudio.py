#!/usr/bin/env python3
"""Testes das próprias ferramentas do estúdio, sem Godot: python3 tools/studio/teste_estudio.py"""

import array
import contextlib
import importlib.util
import io
import json
import math
import os
import queue
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import types
import unittest
import zipfile
import zlib
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import areas  # noqa: E402
import base  # noqa: E402
import codigo  # noqa: E402
import conferencia  # noqa: E402
import conteudo  # noqa: E402
import defeitos  # noqa: E402
import desempenho  # noqa: E402
import ferramentas  # noqa: E402
import godot  # noqa: E402
import guarda  # noqa: E402
import laboratorio  # noqa: E402
import lugares  # noqa: E402
import mcps  # noqa: E402
import mapa  # noqa: E402
import pacote  # noqa: E402
import portao  # noqa: E402
import projetos  # noqa: E402
import recursos  # noqa: E402
import registro  # noqa: E402
import servicos  # noqa: E402
import servidor  # noqa: E402

RAIZ = str(base.RAIZ)


def pedido(agente, ferramenta="Edit", pasta=RAIZ, **dados):
    return guarda.decidir({"agent_type": agente, "tool_name": ferramenta, "tool_input": dados, "cwd": pasta})


class Caminhos(unittest.TestCase):
    def test_curingas(self):
        self.assertTrue(base.casa("src/*.gd", "src/main.gd"))
        self.assertFalse(base.casa("src/*.gd", "src/core/util.gd"))
        self.assertTrue(base.casa("src/**", "src/core/util.gd"))
        self.assertTrue(base.casa("data/police/{fugas,vigias}.json", "data/police/vigias.json"))

    def test_relativo(self):
        self.assertEqual(base.relativo("res://src/main.gd"), "src/main.gd")
        self.assertEqual(base.relativo(RAIZ + "/src/../data/items.json"), "data/items.json")
        self.assertIsNone(base.relativo("/etc/hosts"))

    def test_ramo_desconhecido(self):
        with self.assertRaises(base.Aviso) as erro:
            base.alterados("ramo_que_nao_existe")
        self.assertIn("ramo_que_nao_existe", str(erro.exception))


class Cadeado(unittest.TestCase):
    def test_sem_trava(self):
        for agente in (None, "", "Explore", "general-purpose"):
            self.assertIsNone(pedido(agente, file_path=f"{RAIZ}/src/core/event_bus.gd"))
            self.assertIsNone(pedido(agente, "Bash", command="git push origin fase-4"))

    def test_arquivos(self):
        self.assertIsNone(pedido("ucs-gameplay", file_path=f"{RAIZ}/src/vehicles/driving.gd"))
        self.assertIn("ucs-architect", pedido("ucs-gameplay", file_path=f"{RAIZ}/src/core/event_bus.gd"))
        self.assertIn("ucs-level", pedido("ucs-gameplay", file_path=f"{RAIZ}/.claude/worktrees/x/src/world/world.gd"))
        self.assertIsNone(pedido("ucs-gameplay", file_path="/tmp/rascunho.txt"))
        self.assertIsNotNone(pedido("ucs-npc", "NotebookEdit", notebook_path=f"{RAIZ}/src/world/world.gd"))

    def test_terminal(self):
        livres = ("cat src/ui/hud.gd", "grep -rn sinal src | head", "python3 tools/studio/ucs.py conferir", "git status --short",
                  "echo oi > /tmp/x", "cat a | tee /tmp/b", "git log --oneline 2>/dev/null", "godot --headless --path . 2>&1 | tail -3")
        for c in livres:
            self.assertIsNone(pedido("ucs-level", "Bash", command=c), c)
        presos = ("sed -i 's/a/b/' src/ui/hud.gd", "cd src/ui && sed -i 's/a/b/' hud.gd", "cat > src/ui/hud.gd <<'F'\nx\nF",
                  "cp /tmp/x src/ui/hud.gd", "rm src/ui/hud.gd", "timeout 5 tee src/ui/hud.gd < /tmp/x", "git push", "git -C . push",
                  "git checkout -- src/ui/hud.gd", "python3 tools/studio/ucs.py autorizar ucs-level src/ui/hud.gd --motivo x")
        for c in presos:
            self.assertIsNotNone(pedido("ucs-level", "Bash", command=c), c)

    def test_diretor(self):
        self.assertIsNone(pedido("ucs-director", file_path=f"{RAIZ}/{base.ROADMAP}"))
        self.assertIsNone(pedido("ucs-director", "Bash", command="git push -u origin fase-4"))
        self.assertIn("autorizar", pedido("ucs-director", file_path=f"{RAIZ}/src/ui/hud.gd"))

    def test_autorizacao(self):
        with tempfile.TemporaryDirectory() as pasta:
            areas.autorizar("ucs-npc", "src/world/world.gd", "teste", 1, raiz=pasta)
            self.assertTrue(areas.autorizado("ucs-npc", "src/world/world.gd", pasta))
            self.assertFalse(areas.autorizado("ucs-level", "src/world/world.gd", pasta))
            areas.autorizar("ucs-npc", "src/ui/hud.gd", "vencida", -1, raiz=pasta)
            self.assertFalse(areas.autorizado("ucs-npc", "src/ui/hud.gd", pasta))
            self.assertEqual(areas.revogar("ucs-npc", raiz=pasta), 1)

    def test_servidor_mcp(self):
        """Pela ferramenta ou por `ucs chamar`, quem escreve é o dono do arquivo; ler, qualquer um lê."""
        no_porto = {"id": "a_b", "nome": "Lugar", "x": 750, "z": -341}
        chamar = "python3 tools/studio/ucs.py chamar "
        self.assertIn("porto_novo.json é da área de ucs-level", pedido("ucs-npc", "mcp__ucs__registrar_lugar", **no_porto))
        self.assertIn("ucs-level", pedido("ucs-npc", "mcp__ucs__registrar_lugar", x="?"))
        self.assertIn("ucs-level", pedido("ucs-npc", "Bash", command=chamar + 'registrar_lugar id=a_b nome="Um Lugar" x=750 z=-341'))
        self.assertIn("ucs-level", pedido("ucs-npc", "Bash", command="echo '{}' | " + chamar + "registrar_lugar --json"))
        for ferramenta, dados in (("mcp__ucs__registrar_lugar", no_porto), ("mcp__ucs__registrar_defeito", {"o_que": "x"}), ("mcp__ucs__testar", {})):
            self.assertIsNone(pedido("ucs-level", ferramenta, **dados))
            self.assertIsNone(pedido("", ferramenta, **dados))
        for comando in ("chamar", chamar, chamar + "conferir_lugar id=a_b nome=Lugar x=750 z=-341", chamar + "inexistente x=1"):
            self.assertIsNone(pedido("ucs-npc", "Bash", command=comando))

    def test_acentos_como_no_windows(self):
        """Lá, o que passa de um programa a outro não é UTF-8 por padrão: o pedido, a recusa e a resposta têm de chegar inteiros."""
        def rodar(programa, *argumentos, entrada=b""):
            return subprocess.run([sys.executable, str(Path(__file__).with_name(programa)), *argumentos], input=entrada, capture_output=True,
                                  cwd=base.RAIZ, env={**os.environ, "PYTHONUTF8": "0", "PYTHONIOENCODING": "cp1252"}).stdout
        pedido = {"agent_type": "ucs-npc", "tool_name": "Write", "tool_input": {"file_path": "docs/região→mapa.md"}, "cwd": str(base.RAIZ)}
        recusa = json.loads(rodar("guarda.py", entrada=json.dumps(pedido, ensure_ascii=False).encode("utf-8")))
        self.assertIn("docs/região→mapa.md", recusa["hookSpecificOutput"]["permissionDecisionReason"])
        self.assertIn("só lê", rodar("ucs.py", "chamar").decode("utf-8"))

    def test_servidor_mcp_nao_serve_a_worktree(self):
        with tempfile.TemporaryDirectory() as pasta:
            copia = Path(pasta) / "copia"
            (copia / base.AREAS).parent.mkdir(parents=True)
            (copia / base.AREAS).write_text("{}", encoding="utf-8")
            (copia / ".git").write_text("gitdir: x", encoding="utf-8")
            (copia / "src").mkdir()
            for agente in ("", "general-purpose", "ucs-level"):
                self.assertIn("ucs.py chamar validar", pedido(agente, "mcp__ucs__validar", str(copia / "src")))
            self.assertIsNone(pedido("", "mcp__ucs__validar", pasta))      # fora de um repositório não há cópia para confundir

    def test_como_o_claude_chama(self):
        def chamar(texto):
            return subprocess.run([sys.executable, str(Path(__file__).with_name("guarda.py"))], input=texto, capture_output=True,
                                  text=True, timeout=30)
        r = chamar(json.dumps({"agent_type": "ucs-npc", "tool_name": "Write", "cwd": RAIZ, "tool_input": {"file_path": f"{RAIZ}/src/ui/hud.gd"}}))
        self.assertEqual(json.loads(r.stdout)["hookSpecificOutput"]["permissionDecision"], "deny")
        r = chamar("isto não é JSON")
        self.assertEqual((r.returncode, r.stdout), (0, ""))      # defeito do cadeado não para o trabalho


class Conteudo(unittest.TestCase):
    def test_constantes(self):
        texto = 'const A := 2.5   # nota\nconst B := Vector2(1.0, -3)\nconst C := {"x": [1, 2], "y": {"z": deg_to_rad(30.0)}}\n' \
                "const D := A * 2 + 1\nstatic var E := 0.5\nconst F: Array[float] = [\n\t1.0,  # um\n\t2.0,\n]\n"
        self.assertEqual([conteudo.constante(texto, n) for n in "ABDEF"], [2.5, [1.0, -3], 6.0, 0.5, [1.0, 2.0]])
        self.assertEqual(conteudo.constante(texto, "C")["y"]["z"], 30.0)
        with self.assertRaises(base.Aviso):
            conteudo.constante(texto, "NADA")

    def test_fontes(self):
        self.assertEqual(conteudo.valor_da_fonte("src/player/player.gd:WALK"), 1.9)
        with self.assertRaises(base.Aviso):
            conteudo.valor_da_fonte("data/items.json:items.nao_existe")

    def test_id_que_some_fica_aposentado(self):
        guardado = conteudo.ler_csv
        try:
            conteudo.ler_csv = lambda _: [{"tipo": "missao", "id": "m99_antiga", "nome": "Antiga", "arquivo": "x", "estado": "ativo"}]
            self.assertIn("missao,m99_antiga,Antiga,x,aposentado", conteudo.gerar_ids())
        finally:
            conteudo.ler_csv = guardado

    def test_trechos(self):
        texto = "a\n<!-- gerado: valores jogador.andar -->\nvelho\n<!-- fim -->\nb\n"
        novo = conteudo.com_trechos(texto)
        self.assertIn("1.9 m/s", novo)
        self.assertNotIn("velho", novo)
        self.assertEqual(conteudo.com_trechos(novo), novo)


class Registro(unittest.TestCase):
    def test_etapas(self):
        etapas = registro.etapas()
        self.assertEqual(etapas["sair"], ("teste", "exit"))      # com LIMITE= na frente
        self.assertEqual(etapas["bot_plantao"][0], "robo")       # com dois espaços

    def test_dependencias(self):
        self.assertIn("jogo.direcao", registro.dependencias()["jogo.motos"])
        self.assertIn("ui.hud", registro.dependentes("jogo.motos"))

    def test_tabela(self):
        linhas = registro.linhas_de_tabela("| A | B |\n|---|---|\n| `x`, `y` | a \\| b |\n")
        self.assertEqual(linhas[2], (3, ["`x`, `y`", "a | b"]))
        self.assertEqual(registro.lista(linhas[2][1][0]), ["x", "y"])
        self.assertEqual(registro.lista("—"), [])

    def test_secao(self):
        self.assertEqual(registro.secao("## A\nx\n### B — t\ny\n#### c\nz\n### D\nw", "B "), "### B — t\ny\n#### c\nz")


class Conferencia(unittest.TestCase):
    def test_ancora(self):
        self.assertEqual(conferencia.ancora("4. Veículos: `motos` e *carros*"), "4-veículos-motos-e-carros")

    def test_cabecalho(self):
        dados = conferencia.frente('---\nname: x\ndescription: "um: dois"\nskills:\n  - a\n  - b\n---\ntexto')
        self.assertEqual(dados, {"name": "x", "description": "um: dois", "skills": ["a", "b"]})
        self.assertIsNone(conferencia.frente("name: x"))

    def test_ferramenta_que_escreve_e_vigiada(self):
        certo = {"hooks": {"PreToolUse": [{"matcher": "^(Edit|mcp__ucs__.*)$", "hooks": [{"command": "guarda.py"}]}]},
                 "permissions": {"allow": ["mcp__ucs__estado", "mcp__ucs__relatorio"]}}
        self.assertEqual(conferencia._servidor_vigiado("x", certo), [])
        solto = {"hooks": {"PreToolUse": [{"matcher": "Edit|Write", "hooks": [{"command": "guarda.py"}]}]}}
        self.assertEqual(len(conferencia._servidor_vigiado("x", solto)), sum(f.muda is not None for f in servicos.TODAS.values()))
        for regra in ("mcp__ucs", "mcp__ucs__*", "mcp__ucs__registrar_*", "mcp__ucs__registrar_lugar"):
            livre = {**certo, "permissions": {"allow": [regra]}}
            self.assertIn("libera sem perguntar", str(conferencia._servidor_vigiado("x", livre)), regra)

    def test_portao_conhece_todas(self):
        self.assertEqual(set(portao.CRITERIO_DA_CONFERENCIA), set(conferencia.TODAS))

    def test_comando_citado_tem_de_existir(self):
        texto = "\n".join(("Rode `ucs situacao` e `ucs ferramentas --mcp --pasta D:/X`.", "python3 tools/studio/ucs.py foto ui -- toque --qualquer",
                           "`ucs inventado viatura`", "`ucs recursos-exportar <id> --depressa`"))
        with mock.patch.object(conteudo, "documentos", return_value=["x.md"]), mock.patch.object(base, "arquivos", return_value=[]), \
                mock.patch.object(base, "ler", return_value=texto):
            ditos = [(onde, m) for _, onde, m in conferencia.comandos()]
        self.assertEqual(ditos, [("x.md:3", "cita o comando `ucs inventado`, que não existe"),
                                 ("x.md:4", "`ucs recursos-exportar` não tem a opção `--depressa`")])

    def test_codigo(self):
        self.assertIn("src/vehicles/motorcycle.gd", codigo.indice())
        self.assertEqual(codigo.indice()["src/vehicles/motorcycle.gd"].classe, "Motorcycle")


class Ferramentas(unittest.TestCase):
    def test_recomenda_na_ordem(self):
        classes = [list(ferramentas.CLASSES).index(f["classe"]) for f in ferramentas.para("som")]
        self.assertEqual(classes, sorted(classes))
        self.assertEqual([f["id"] for f in ferramentas.para("som", "unity") if f["id"] == "fmod_unreal"], [])
        with self.assertRaises(base.Aviso):
            ferramentas.para("assunto_que_nao_existe")

    def test_a_recusada_nao_se_recomenda(self):
        self.assertEqual(ferramentas.para("jogabilidade")[-1]["id"], "gas")
        por_assunto = {a: quais for a, _, quais in ferramentas.linhas_dos_assuntos()}
        self.assertNotIn("Gameplay Ability System", por_assunto["`jogabilidade`"])
        self.assertIn("Plugin da Unity", por_assunto["`automacao`"])

    def test_procurar(self):
        python = {"nome": "Python", "detectar": {"comandos": [sys.executable], "versao": "--version"}}
        self.assertEqual(ferramentas.achar(python).estado, "sim")
        self.assertRegex(ferramentas.achar(python).versao, r"^3\.\d+")
        self.assertEqual(ferramentas.achar({"nome": "x", "detectar": {"comandos": ["programa-que-nao-existe"]}}).estado, "não")
        self.assertEqual(ferramentas.achar({"nome": "x"}).estado, "")      # serviço: não há o que procurar
        for responde, estado, texto in ((True, "sim", "responde em 127.0.0.1:9876"), (False, "", "nada responde")):      # programa fechado não é programa que falta
            with mock.patch.object(ferramentas, "_responde", return_value=responde):
                achado = ferramentas.achar({"nome": "x", "detectar": {"porta": 9876}})
            self.assertEqual(achado.estado, estado)
            self.assertIn(texto, str(achado))
        parte = ferramentas.achar(ferramentas.ferramenta("nanite"))
        self.assertEqual(parte.estado, ferramentas.achar(ferramentas.ferramenta("unreal")).estado)

    def test_nome_parecido(self):
        with self.assertRaises(base.Aviso) as erro:
            ferramentas.ferramenta("nanit")
        self.assertIn("nanite", str(erro.exception))


class Mcps(unittest.TestCase):
    """O estado de cada servidor e a permissão que ele tem, sem o programa `claude`."""

    def test_estados_em_portugues(self):
        linhas = {
            "vivo: http://127.0.0.1:8000/mcp (HTTP) - √ Connected": ("vivo", "http://127.0.0.1:8000/mcp (HTTP)", "ligado e respondendo", ""),
            "unreal-mcp: http://127.0.0.1:8000/mcp (HTTP) - ⏸ Pending approval (run `claude` here and approve when asked)":
                ("unreal-mcp", "http://127.0.0.1:8000/mcp (HTTP)", "espera a aprovação de quem usa a máquina", "abra o `claude`"),
            "parado: node -e 0 - × Failed to connect — ECONNREFUSED: Unable to connect.": ("parado", "node -e 0", "não respondeu", "(ECONNREFUSED"),
            "local: node a - b.js - - Not checked (folder not trusted; run `claude` here)": ("local", "node a - b.js", "não verificado", "confia nela"),
            "plugin:unity:editor: unity mcp - ! Needs authentication": ("plugin:unity:editor", "unity mcp", "falta entrar", "claude mcp login plugin:unity:editor"),
            "novo: x - ? Estado de uma versão futura": ("novo", "x", "? Estado de uma versão futura", ""),
        }
        for linha, (nome, endereco, estado, fazer) in linhas.items():
            s = mcps.traduzir(linha)
            self.assertEqual((s.nome, s.endereco), (nome, endereco))
            self.assertIn(estado, s.estado)
            self.assertIn(fazer, s.fazer)

    def test_permissao(self):
        def diz(*regras, nome="unreal-mcp"):
            return mcps.permissao(nome, [(acao, regra, "") for acao, regra in regras])
        self.assertEqual(diz(), "pergunta a cada uso")
        self.assertEqual(diz(("allow", "mcp__unreal-mcp__listar")), "pergunta a cada uso; liberadas: listar")
        self.assertIn("LIBERADO INTEIRO", diz(("allow", "mcp__unreal-mcp__*")))
        self.assertIn("proibidas: apagar", diz(("deny", "mcp__unreal-mcp__apagar"), ("allow", "mcp__unreal-mcp__*")))
        self.assertEqual(diz(("ask", "mcp__unreal-mcp__*"), ("allow", "mcp__unreal-mcp__listar")), "pergunta a cada uso")      # perguntar vem antes
        self.assertEqual(diz(("deny", "mcp__*"), ("allow", "mcp__unreal-mcp__listar")), "proibido")
        self.assertEqual(diz(("allow", "mcp__*"), ("allow", "mcp__outro__*")), "pergunta a cada uso")
        self.assertIn("LIBERADO INTEIRO", diz(("allow", "mcp__claude_ai_Google_Drive__*"), nome="claude.ai Google Drive"))

    def test_le_as_configuracoes_da_pasta(self):
        with tempfile.TemporaryDirectory() as pasta, mock.patch.dict("os.environ", {"CLAUDE_CONFIG_DIR": pasta + "/casa"}):
            for nome, dados in ((".claude/settings.json", {"permissions": {"allow": ["Bash(ls)", "mcp__a__ler", "mcp__*", "mcp__a__call_tool"], "defaultMode": "auto"}}),
                                (".claude/settings.local.json", {"permissions": {"deny": ["mcp__a__apagar"]}, "enableAllProjectMcpServers": True}),
                                ("casa/settings.json", {"permissions": {"defaultMode": "bypassPermissions"}}),
                                (".mcp.json", {"mcpServers": {"a": {"command": "node", "args": ["x.js"]}, "b": {"type": "http", "url": "http://x"}}})):
                arquivo = Path(pasta) / nome
                arquivo.parent.mkdir(exist_ok=True)
                arquivo.write_text(json.dumps(dados), encoding="utf-8")
            self.assertEqual([r[:2] for r in mcps.regras(pasta)], [("deny", "mcp__a__apagar"), ("allow", "mcp__a__ler"), ("allow", "mcp__*"),
                                                                   ("allow", "mcp__a__call_tool")])
            self.assertEqual(mcps.declarados(pasta), {"a": "node x.js", "b": "http://x"})
            avisos = " | ".join(mcps.avisos(pasta))
            for trecho in ("entra sem perguntar (só desta máquina)", "`bypassPermissions` (da pessoa)", "a regra `mcp__*` (do projeto) não vale",
                           "`mcp__a__call_tool` (do projeto) libera quase tudo"):
                self.assertIn(trecho, avisos)
            self.assertNotIn("`auto`", avisos)      # no arquivo do projeto este modo não vale
            (Path(pasta) / ".mcp.json").write_text("{", encoding="utf-8")
            with self.assertRaisesRegex(base.Aviso, "não dá para ler"):
                mcps.declarados(pasta)

    def test_o_que_nao_vai_para_o_git(self):
        for s, motivo in (({"command": "npx", "args": ["-y", "@a/b@latest"]}, "sem versão fixa"), ({"command": "npx", "args": ["-y", "b"]}, "sem versão fixa"),
                          ({"command": "C:/node/npx.cmd", "args": ["b"]}, "sem versão fixa"), ({"command": "x", "args": ["--api-key", "abc"]}, "lista de processos"),
                          ({"command": "uvx", "args": ["--from", "git+https://a.b/c.git", "c"]}, "use o commit"),
                          ({"command": "uvx", "args": ["--from", "git+https://a.b/c.git@v1.0.3#subdirectory=d", "c"]}, "use o commit"),
                          ({"command": "x", "env": {"API_KEY": "abc"}}, "vai no Git"), ({"url": "https://a.b", "headers": {"Authorization": "Bearer abc"}}, "vai no Git"),
                          ({"command": "x", "env": {"A_TOKEN": "${A:-abc}"}}, "vai no Git"), ({"url": "http://a.b/mcp"}, "não é https"),
                          ({"url": "http://127.0.0.1.a.b/mcp"}, "não é https")):
            self.assertIn(motivo, " ".join(mcps.problemas("s", s)), s)
        for s in ({"command": "npx", "args": ["-y", "@a/b@1.2.3", "--headless"]}, {"command": "uvx", "args": ["b==0.4.1"]}, {"url": "http://127.0.0.1:8000/mcp"},
                  {"command": "uvx", "args": ["--from", f"git+https://a.b/c.git@{'0a' * 20}#subdirectory=d", "c"]},
                  {"url": "https://a.b/mcp", "headers": {"Authorization": "Bearer ${A_KEY}"}}, {"command": "x", "env": {"A_TOKEN": "${A_TOKEN:-}", "MODO": "1"}}):
            self.assertEqual(list(mcps.problemas("s", s)), [], s)

    def test_a_ficha_e_o_arquivo_dizem_o_mesmo(self):
        def do_git(commit):
            return {"command": "uvx", "args": ["--from", f"git+https://a.b/c.git@{commit * 5}#subdirectory=d", "c"]}
        certos = {".mcp.json": ("ucs", {"command": "python3"}, "1.0.0"), ".claude/mcp/a.json": ("a", {"command": "npx", "args": ["@b/a@1.2.3"]}, "1.2.3"),
                  ".claude/mcp/c.json": ("c", do_git("2cea8d5f"), "1.0.3 (commit 2cea8d5)")}

        def achados(caminho="", caso=None, ask=("mcp__a__rodar",)):
            casos = {**certos, **({caminho: caso} if caminho else {})}
            with tempfile.TemporaryDirectory() as pasta:
                (Path(pasta) / ".claude/mcp").mkdir(parents=True)
                com_arquivo = [c for c, (_, servidor, _) in casos.items() if servidor]
                for c in com_arquivo:
                    (Path(pasta) / c).write_text(json.dumps({"mcpServers": {casos[c][0]: casos[c][1]}}), encoding="utf-8")
                (Path(pasta) / mcps.REGRAS).write_text(json.dumps({"permissions": {"ask": ask}}), encoding="utf-8")
                fichas = {c: {"id": c, "config": c, "versao": versao, "roda_codigo": ["rodar"] * (c == ".claude/mcp/a.json")}
                          for c, (_, _, versao) in casos.items() if versao}
                with mock.patch.object(base, "RAIZ", Path(pasta)), mock.patch.object(base, "arquivos", lambda: com_arquivo), \
                        mock.patch.object(ferramentas, "todas", lambda: fichas):
                    return " | ".join(texto for _, _, texto in mcps.conferir())
        self.assertEqual(achados(), "")
        self.assertIn("`mcp__a__rodar` roda qualquer código", achados(ask=["mcp__c__rodar"]))
        for caminho, caso, motivo in ((".mcp.json", ("outro", {"command": "node"}, "1.0.0"), "pesaria em toda conversa"),
                                      (".claude/mcp/a.json", (*certos[".claude/mcp/a.json"][:2], "1.2.2"), "liga a versão 1.2.3"),
                                      (".claude/mcp/c.json", ("c", do_git("11111111"), "1.0.3 (commit 2cea8d5)"), "liga a versão 1111111"),
                                      (".claude/mcp/a.json", (*certos[".claude/mcp/a.json"][:2], ""), "nenhuma ficha"),
                                      (".claude/mcp/a.json", ("a", None, "1.2.3"), "não existe")):
            self.assertIn(motivo, achados(caminho, caso))


class Laboratorio(unittest.TestCase):
    """O que o laboratório faz antes de abrir o Godot: conferir o que baixou e escrever o projeto."""

    def _zip(self, pasta, **arquivos):
        alvo = Path(pasta) / "plugin.zip"
        with zipfile.ZipFile(alvo, "w") as z:
            for nome, corpo in arquivos.items():
                z.writestr("raiz/" + nome.replace("__", "/"), corpo)
        return alvo

    def test_so_grava_o_codigo_avaliado(self):
        certo = laboratorio.resumo({"x.gd": b"a", "y.gd": b"b"})
        self.assertEqual(certo, laboratorio.resumo({"y.gd": b"b", "x.gd": b"a"}))
        parte = {"url": "https://exemplo", "de": "raiz/", "para": "addons/", "resumo": certo}
        with tempfile.TemporaryDirectory() as pasta:
            self.assertEqual(laboratorio.tirar(self._zip(pasta, **{"x.gd": "a", "y.gd": "b"}), parte), {"addons/x.gd": b"a", "addons/y.gd": b"b"})
            with self.assertRaisesRegex(base.Aviso, "não é o mesmo código"):
                laboratorio.tirar(self._zip(pasta, **{"x.gd": "a", "y.gd": "outra coisa"}), parte)
            fuga = laboratorio.resumo({"../../fora.gd": b"a"})
            with self.assertRaisesRegex(base.Aviso, "para fora da pasta"):
                laboratorio.tirar(self._zip(pasta, **{"..__..__fora.gd": "a"}), {**parte, "resumo": fuga})

    def test_projeto_liga_o_plugin(self):
        texto = laboratorio.projeto("dialogue_manager")
        self.assertIn('DialogueManager="*res://addons/dialogue_manager/dialogue_manager.gd"', texto)
        self.assertIn('enabled=PackedStringArray("res://addons/dialogue_manager/plugin.cfg")', texto)
        self.assertNotIn("[editor_plugins]", laboratorio.projeto("limboai"))      # o editor dele já vem na extensão
        self.assertIn('General/banks_path="res://assets/Banks"', laboratorio.projeto("fmod_godot"))

    def test_nome_que_o_jogo_ja_usa(self):
        self.assertEqual(laboratorio.conflitos("sky3d", ["Sky3D", "TimeOfDay"]), ["TimeOfDay"])
        self.assertEqual(laboratorio.conflitos("dialogue_manager", []), ["DialogueManager"])
        self.assertEqual(laboratorio.conflitos("limboai", ["BTPlayer"]), [])

    def test_conferencia(self):
        self.assertEqual(laboratorio.conferir(), [])
        torto = {**laboratorio.plugins()["sky3d"], "versao": "0.1", "no_jogo": "talvez", "baixar": [{"url": "http://x", "resumo": "1"}]}
        with mock.patch.object(laboratorio, "plugins", return_value={"sky3d": torto, "inventado": torto}):
            ditos = " | ".join(m for _, _, m in laboratorio.conferir())
        for trecho in ("versão 0.1, mas o registro diz", "inventado: não é uma ferramenta", "no_jogo `talvez`", "endereço https", "falta engines/godot/inventado/teste.gd"):
            self.assertIn(trecho, ditos)


class Projetos(unittest.TestCase):
    """O projeto da outra engine é de quem trabalha nele: criar, atualizar e recusar sem estragar nada."""

    def setUp(self):
        guardada = tempfile.TemporaryDirectory()
        self.addCleanup(guardada.cleanup)
        self.pasta = Path(guardada.name)
        self.pacote, self.alvo = self.pasta / "pacote", self.pasta / "jogo"
        self.por("pacote/pacote.json", "{}")
        self.por("pacote/mapa.json", "{}")
        self.por("pacote/audio/passo.wav", "som")

    def por(self, caminho, texto):
        alvo = self.pasta / caminho
        alvo.parent.mkdir(parents=True, exist_ok=True)
        alvo.write_text(texto, encoding="utf-8")
        return alvo

    def levar(self, engine="unreal"):
        return "\n".join(projetos.levar(engine, self.alvo, self.pacote))

    def test_cria_e_so_leva_o_que_mudou(self):
        for engine, script in (("unreal", "Content/Python/ucs_pacote.py"), ("unity", "Packages/com.ucs.recursos/Editor/Importar.cs")):
            self.alvo = self.pasta / engine
            self.assertIn("pacote: 3 arquivo(s) levado(s), 0", self.levar(engine))
            self.assertTrue(any(self.alvo.glob(projetos.engine(engine)["marca"])))
            self.assertTrue((self.alvo / script).is_file() and (self.alvo / "Recursos/audio/passo.wav").is_file())
            self.assertFalse((self.alvo / "ensaio").exists())      # o editor de mentira não vai para o projeto
            de_novo = self.levar(engine)
            self.assertIn("pacote: 0 arquivo(s) levado(s), 3", de_novo)
            self.assertNotIn("criados", de_novo)

    def test_atualizar_nao_toca_no_que_e_da_pessoa(self):
        self.levar()
        dela = [self.por("jogo/Config/DefaultEngine.ini", "[minha]"), self.por("jogo/Content/Mapas/L_Teste.umap", "mapa")]
        nosso, sobra = self.por("jogo/Content/Python/ucs_mapa.py", "velho"), self.por("jogo/Recursos/audio/antigo.wav", "x")
        self.por("pacote/audio/passo.wav", "som novo")
        dito = self.levar()
        self.assertEqual([d.read_text(encoding="utf-8") for d in dela], ["[minha]", "mapa"])
        self.assertNotEqual(nosso.read_text(encoding="utf-8"), "velho")
        self.assertEqual((self.alvo / "Recursos/audio/passo.wav").read_text(encoding="utf-8"), "som novo")
        self.assertTrue(sobra.is_file())
        for trecho in ("mantidos como estão: Config/DefaultEngine.ini", "refeitos: Content/Python/ucs_mapa.py", "1 arquivo(s) levado(s)", "1 arquivo(s) em Recursos/ não são mais"):
            self.assertIn(trecho, dito)

    def test_script_que_saiu_do_modelo_e_apontado(self):
        """Na Unity, o arquivo velho ao lado do novo repete a classe, e nada compila. O .meta é dela e tem de ficar."""
        self.assertNotIn("ATENÇÃO", self.levar("unity"))
        nossa = "jogo/Packages/com.ucs.recursos/Runtime"
        deles = [self.por(f"{nossa}.meta", "guid"), self.por(f"{nossa}/CellStreamer.cs.meta", "guid"), self.por("jogo/Library/Bee/lixo.cs", "x")]
        self.assertNotIn("ATENÇÃO", self.levar("unity"))
        velhos = [self.por(f"{nossa}/Antigo.cs", "class CellStreamer {}"), self.por(f"{nossa}/Antigo.cs.meta", "guid")]
        dito = next(l for l in self.levar("unity").split("\n") if "ATENÇÃO" in l)
        self.assertTrue(dito.endswith("Packages/com.ucs.recursos/Runtime/Antigo.cs, Packages/com.ucs.recursos/Runtime/Antigo.cs.meta"), dito)
        self.assertTrue(all(a.is_file() for a in deles + velhos))

    def test_projeto_com_outro_nome_continua_um_so(self):
        self.por("jogo/MeuJogo.uproject", "{}")
        self.assertIn("mantidos como estão: UCS.uproject", self.levar())
        self.assertEqual([p.name for p in self.alvo.glob("*.uproject")], ["MeuJogo.uproject"])

    def test_recusa_antes_de_escrever(self):
        self.por("jogo/.git/HEAD", "x")      # repositório recém-criado pode
        self.assertIn("projeto novo", self.levar())
        fotos = self.por("fotos/ferias.jpg", "x")
        for alvo, motivo in ((fotos.parent, "tem outras coisas"), (fotos, "é um arquivo"), (base.RAIZ, "fora da pasta do jogo"), (base.RAIZ / "data", "fora da pasta do jogo")):
            with self.assertRaisesRegex(base.Aviso, motivo):
                projetos.levar("unreal", alvo, self.pacote)
        self.assertEqual([p.name for p in fotos.parent.iterdir()], ["ferias.jpg"])
        with self.assertRaisesRegex(base.Aviso, "falta o pacote da Unreal"):
            projetos.levar("unreal", self.pasta / "novo", self.pasta / "vazia")
        self.assertFalse((self.pasta / "novo").exists())

    def test_conferencia(self):
        self.assertEqual(projetos.conferir(), [])
        self.assertIn("duas vezes", projetos._defeito("a.ini", "[x]\nr.Lumen=1\n[y]\nr.Lumen=1\n+Lista=1\n+Lista=2\nr.Lumen=0"))
        self.assertEqual(projetos._defeito("a.ini", "[x]\nr.Lumen=1\n; r.Lumen=0\n[y]\nr.Lumen=1\n+Lista=1\n+Lista=2"), "")
        self.assertIn("linha 2", projetos._defeito("a.json", '{"a": 1\n"b": 2}'))
        self.assertIn("linha 1", projetos._defeito("a.py", "def f(:"))
        with mock.patch.dict(ferramentas.todas()["unreal"], versao="6.0"):
            self.assertIn("o modelo pede a versão 5.8 e o registro diz 6.0", projetos.conferir()[0][2])
        with mock.patch.dict(ferramentas.todas()["unity"], versao="7 LTS (7000.1)"):
            self.assertIn("o modelo pede a versão 6000.7 e o registro diz 7 LTS (7000.1)", projetos.conferir()[0][2])
        with mock.patch.dict(ferramentas.todas()["addressables"], versao="4.3"):
            self.assertIn("`com.unity.addressables` está em 4.2.0 e o registro diz 4.3", projetos.conferir()[0][2])


class Referencia(unittest.TestCase):
    """O projeto da Unreal contra a referência da Epic. Sem rede: páginas no formato do site e um editor de mentira pequeno."""

    EDITOR = """
class EnumBase: ...
class Juntar(EnumBase): ...
Juntar.TUDO, Juntar.SUMIU, Juntar.VELHO = Juntar(), Juntar(), Juntar()
class Ator:
    def mover(self, onde, varrer): ...
class Peca(Ator):
    LIVRES = {"nome": "", "peso": 0, "medida": 0, "guardada": 0, "fantasma": 0}
    SO_LEITURA = ("medida",)
    EDITOR = {"massa": 1, "travada": 2, "apagada": 3, "antiga": 4}
    def __init__(self, cor, forma, _do_ensaio=None): ...
    @staticmethod
    def criar(nome, onde): ...
    def girar(self, graus): ...
    def pintar(self, tinta): ...
class Extinta: ...
def log(texto): ...
def avisar(texto): ...
"""
    PECA = """<p>Bases: <code>Ator</code></p>
<ul><li><p><code>antiga</code> (bool): [Read-Write] Sem uso.</p><p>deprecated: use massa</p></li><li><p><code>guardada</code> (float): [Read-Write] Do editor.</p></li>
<li><p><code>massa</code> (float): [Read-Write] Em quilos.</p></li><li><p><code>travada</code> (bool): [Read-Only] Não sai do lugar.</p></li></ul>
<dt id="unreal.Peca.criar"><em>static </em>criar(nome: Name | str, onde: Array[float, float] = [0, 0]) → Peca<a>¶</a></dt><dd>Cria uma.</dd>
<dt id="unreal.Peca.girar">girar(angulo) → None<a>¶</a></dt><dt id="unreal.Peca.pintar">pintar(tinta, camada) → None<a>¶</a></dt>
<dt id="unreal.Peca.medida"><em>property </em>medida<em>: float</em><a>¶</a></dt><dd><p>[Read-Only] Em metros.</p></dd>
<dt id="unreal.Peca.nome"><em>property </em>nome<em>: str</em><a>¶</a></dt><dd><p>[Read-Write] O nome.</p></dd>
<dt id="unreal.Peca.peso"><em>property </em>peso<em>: float</em><a>¶</a></dt><dd><p>[Read-Only] Calculado.</p></dd>"""
    ESPERADO = [
        "Extinta: a classe não existe",
        "Juntar.SUMIU: não existe. Há: TUDO, VELHO",
        "Juntar.VELHO: aposentado. use TUDO",
        "Peca.peso: só se lê",
        "Peca.guardada: não se alcança com ponto, só com get/set_editor_property",
        "Peca.fantasma: não se alcança com ponto: não existe",
        "Peca.travada: só se lê, no editor",
        "Peca.apagada: não existe entre as propriedades do editor",
        "Peca.antiga: aposentado. use massa",
        "Peca(): usa (cor, forma), e a referência diz (cor, tamanho)",
        "Peca.girar(): usa (graus), e a referência diz (angulo)",
        "Peca.pintar(): usa (tinta), e a referência diz (tinta, camada)",
        "avisar(): não existe no módulo",
        "plugin Sumido: não está no índice de plugins",
        "r.Sumida: não está na lista de variáveis de console",
    ]

    def setUp(self):
        guardada = tempfile.TemporaryDirectory()
        self.addCleanup(guardada.cleanup)
        self.pasta, self.pedidos = Path(guardada.name), []
        forma = importlib.util.spec_from_file_location("documentacao", base.RAIZ / "engines/unreal/ensaio/documentacao.py")
        self.d = importlib.util.module_from_spec(forma)
        forma.loader.exec_module(self.d)
        self.editor = types.ModuleType("unreal")
        exec(self.EDITOR, vars(self.editor))
        self.site = {
            "python-api/class/Juntar": self.classe("Juntar", "", '<dt id="unreal.Juntar.TUDO">TUDO: Juntar = Ellipsis<a>¶</a></dt><dd>Numa só.</dd>'
                                                   '<dt id="unreal.Juntar.VELHO">VELHO: Juntar = Ellipsis<a>¶</a></dt><dd><p>deprecated: use TUDO</p></dd>'),
            "python-api/class/Ator": self.classe("Ator", "", '<dt id="unreal.Ator.mover">mover(onde, varrer) → bool<a>¶</a></dt>'),
            "python-api/class/Peca": self.classe("Peca", "cor: str = 'azul', tamanho: float = 1.0", self.PECA),
            "python-api/class/_ObjectBase": self.classe("_ObjectBase", "", ""),
            "python-api/module/unreal": self.pagina("unreal", "<dt>unreal.log(arg: Any) → None -- log<a>¶</a></dt>"),
            "API/PluginIndex/PCG": self.pagina("PCG", "<td>Engine\\Plugins\\PCG\\PCG.uplugin</td>"),
            "API/PluginIndex/Sumido": self.pagina("Sumido", ""),
            "unreal-engine-console-variables-reference": self.pagina("Console", "<tr><td>r.Nanite</td><td>1</td></tr>"),
        }
        (self.pasta / "Config").mkdir()
        (self.pasta / "X.uproject").write_text('{"Plugins": [{"Name": "PCG"}, {"Name": "Sumido"}]}', encoding="utf-8")
        (self.pasta / "Config/DefaultEngine.ini").write_text("[x]\nr.Nanite=1\nr.Sumida=1\nbOutra=True\n", encoding="utf-8")

    @staticmethod
    def pagina(titulo, corpo, versao="5.9"):
        return f"<title>{titulo} — Unreal {versao}</title><script>id=\"unreal.Falsa\"</script>{corpo}"

    def classe(self, nome, construtor, corpo):
        return self.pagina(nome, f'<dt id="unreal.{nome}">class unreal.{nome}({construtor})<a>¶</a></dt>{corpo}')

    def baixar(self, endereco):
        self.pedidos.append(endereco)
        return self.site.get(endereco[len(self.d.SITIO):].removesuffix("?application_version=5.9"))

    def referencia(self, pasta="lidas"):
        return self.d.Referencia("5.9", self.pasta / pasta, self.baixar)

    def test_acha_o_que_mudou_e_so_isso(self):
        fora, total = self.d.conferir(self.editor, self.referencia(), self.pasta)
        self.assertEqual(fora, self.ESPERADO)
        self.assertEqual(total, 27)
        lidas = len(self.pedidos)
        self.assertEqual(self.d.conferir(self.editor, self.referencia(), self.pasta), (fora, total))
        self.assertEqual(len(self.pedidos), lidas, "a segunda vez lê do disco, inclusive o que não existe")

    def test_pagina_estranha_nunca_vira_certo(self):
        for endereco, texto in (("python-api/class/Peca", self.pagina("Peca", self.PECA, "5.8")), ("python-api/class/Peca", self.pagina("Peca", "Volte mais tarde")),
                                ("unreal-engine-console-variables-reference", self.pagina("Console", "", "6.0"))):
            with self.subTest(endereco), mock.patch.dict(self.site, {endereco: texto}), self.assertRaises(self.d.NaoLeu):
                self.d.conferir(self.editor, self.referencia(texto[7:40]), self.pasta)

    def test_codigo_de_saida(self):
        casos = (([], {"return_value": ([], 3)}, 2), (["5"], {"return_value": ([], 3)}, 2), (["5.9"], {"return_value": ([], 3)}, 0),
                 (["5.9"], {"return_value": (["Peca: mudou"], 3)}, 1), (["5.9"], {"side_effect": self.d.NaoLeu("o site respondeu 503")}, 2))
        with mock.patch.dict(sys.modules, unreal=self.editor), mock.patch.object(sys, "path", list(sys.path)):
            for argumentos, resposta, saida in casos:
                with mock.patch.object(self.d, "conferir", **resposta), contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    self.assertEqual(self.d.main(argumentos), saida, argumentos)
        with mock.patch.object(projetos.subprocess, "run") as rodar:
            rodar.return_value.returncode = 1
            self.assertEqual(projetos.documentacao("unreal", "5.9"), 1)
            self.assertEqual(rodar.call_args[0][0][1:], [str(base.RAIZ / "engines/unreal/ensaio/documentacao.py"), "5.9"])
            with self.assertRaisesRegex(base.Aviso, "a Unity não precisa desta conferência"):
                projetos.documentacao("unity", "6000.7")


class Biblioteca(unittest.TestCase):
    """As fichas, sem Blender nem Godot. A esteira inteira se prova em tools/pipeline/teste_esteira.py."""

    def reclama(self, categoria="objetos_urbanos", **campos):
        ficha = {"id": "peca", "categoria": categoria, "nome": "Peça", "descricao": "x", "origem": "externo", "fonte": "https://exemplo.invalid/peca",
                 "licenca": "cc0", "formato": "blend", "depende": [], "engines": ["unreal", "unity"], "estado": "provisorio", **campos}
        return " / ".join([*recursos._da_licenca(ficha, recursos.licencas()), *recursos._da_receita(ficha)])

    def test_licenca_manda(self):
        receita = {"de": "arquivo", "arquivo": "library/privado/peca.fbx"}
        self.assertEqual(self.reclama(receita=receita), "")
        self.assertIn("não permite unity", self.reclama(licenca="fab_ue_only", receita=receita))
        self.assertIn("não está em", self.reclama(licenca="qualquer", receita=receita))
        self.assertIn("pede crédito", self.reclama(licenca="cc_by", receita=receita))
        self.assertEqual(self.reclama(licenca="cc_by", credito="Autora, Peça", receita=receita), "")
        self.assertIn("endereço", self.reclama(fonte="uma loja", receita=receita))
        solto = {"de": "arquivo", "arquivo": "README.md"}      # qualquer arquivo que esteja no Git
        self.assertIn("não deixa o arquivo solto", self.reclama(licenca="mixamo", receita=solto))

    def test_receita(self):
        self.assertIn("falta a `receita`", self.reclama())
        self.assertIn("precisa de `type`", self.reclama(receita={"de": "objeto"}))
        self.assertIn("não existe", self.reclama(receita={"de": "sorte"}))
        self.assertIn("não existe", self.reclama(receita={"de": "arquivo", "arquivo": "library/objetos_urbanos/fontes/sumiu.blend"}))

    def test_eixos_do_documento(self):
        """O exemplo de CROSS_PLATFORM.md, seção 5: o pátio da Base."""
        self.assertEqual(recursos.na_engine("unity", (-245.0, 0.0, -200.0)), [-245.0, 0.0, 200.0])
        self.assertEqual(recursos.na_engine("unreal", (-245.0, 0.0, -200.0)), [20000.0, -24500.0, 0.0])

    def test_catalogo_grava_igual(self):
        for categoria, livro in recursos.catalogos().items():
            with self.subTest(categoria):
                antes = base.ler(f"library/{categoria}/catalogo.json")
                recursos.gravar_catalogo(categoria, livro)
                self.assertEqual(base.ler(f"library/{categoria}/catalogo.json"), antes)

    def test_nome_da_textura(self):
        regras = {e: r["texturas"] for e, r in recursos.perfis()["engines"].items()}
        self.assertEqual(pacote.nome_na_engine("tijolo_acabamento", regras["unity"]), "tijolo_metal_liso")
        self.assertEqual(pacote.nome_na_engine("tijolo_acabamento", regras["unreal"]), "T_tijolo_acabamento")
        self.assertEqual(pacote.filtros("cor", 1024, 1024, regras["unity"]), [])
        self.assertIn("scale=1024:512", pacote.filtros("cor", 2048, 1024, regras["unity"])[0])


def relatorio(ms=12.0, placa=8.0, jogo=3.0, perfil="alto", sistema="Windows", por_software=False, **trocas):
    """Um relatório como o que o jogo grava, com duas cenas iguais."""
    faixa = lambda v: {"media": v, "p95": v * 1.1, "pior": v * 2}      # noqa: E731
    cena = {"quadros": 500, "segundos": 6.0, "fps": 1000 / ms, "fps_piores_1": 800 / ms, "quadro_ms": faixa(ms), "jogo_ms": faixa(jogo),
            "desenho_ms": faixa(1.0), "placa_ms": faixa(placa), "acima_de_34_ms": 0.0, "acima_de_50_ms": 0.0,
            **{c: {"media": 300, "maior": 400} for c in ("desenhos", "objetos", "triangulos", "gente", "figurantes", "carros", "celulas")}}
    cenas = [{"id": i, "nome": i, "montar_ms": 50.0, "memoria_mb": 1500, "video_mb": 380, **cena, **trocas} for i in ("orla", "feira")]
    return {"formato": 1, "quando": "", "jogo": "0", "engine": "x", "abrir_s": 9.0, "cenas": cenas, "total": cena,
            "aparelho": {"sistema": sistema, "plataforma": sistema, "modelo": "", "processador": "p", "nucleos": 8, "memoria_mb": 16000, "placa": "g",
                         "api": "", "por_software": por_software},
            "ajuste": {"perfil": perfil, "renderizador": "forward_plus", "tela": [1920, 1080], "escala": 1.0, "hz": 60, "sem_vsync": True,
                       "versao_exportada": True}}


class Desempenho(unittest.TestCase):
    def fora(self, r, alvo=""):
        return {a.nome: a.mexer for a in desempenho.conferir(r, desempenho.classe(alvo) if alvo else desempenho.classe_do(r)) if not a.passou}

    def test_classe_certa(self):
        self.assertEqual(desempenho.classe_do(relatorio())["id"], "pc_recomendado")
        self.assertEqual(desempenho.classe_do(relatorio(perfil="baixo"))["id"], "pc_minimo")
        self.assertEqual(desempenho.classe_do(relatorio(perfil="medio", sistema="Android"))["id"], "android_recomendado")
        self.assertEqual(desempenho.classe_do(relatorio(perfil="ultra", sistema="Android"))["id"], "android_minimo")

    def test_dentro_da_meta(self):
        self.assertEqual(self.fora(relatorio()), {})

    def test_diz_quem_segura(self):
        self.assertEqual(self.fora(relatorio(ms=25, placa=22)), {"quadros por segundo": "placa", "placa, em 95% dos quadros": "placa"})
        self.assertEqual(self.fora(relatorio(ms=25, placa=5, jogo=20)), {"quadros por segundo": "jogo", "jogo, em 95% dos quadros": "jogo"})

    def test_engasgo_so_conta_quando_a_media_passa(self):
        self.assertEqual(self.fora(relatorio(fps_piores_1=12.0, acima_de_50_ms=0.02)),
                         {"quadros por segundo nos 1% piores": "engasgo", "quadros de mais de 50 ms": "engasgo"})

    def test_celular_tem_limite_de_contagem(self):
        muito = {"desenhos": {"media": 400, "maior": 620}, "triangulos": {"media": 600000, "maior": 693201}}
        r = relatorio(ms=30, placa=15, perfil="baixo", sistema="Android", memoria_mb=900, **muito)
        self.assertEqual(self.fora(r), {"desenhos por quadro": "contagem", "triângulos por quadro": "contagem"})
        self.assertEqual(self.fora(relatorio(**muito)), {})      # no PC, não

    def test_sem_placa_so_as_contagens(self):
        r = relatorio(ms=900, placa=700, por_software=True)
        self.assertEqual({a.nome for a in desempenho.conferir(r, desempenho.classe("android_minimo"))},
                         {"memória de vídeo", "desenhos por quadro", "triângulos por quadro"})

    def test_le_relatorio_colado_e_recusa_o_resto(self):
        with tempfile.TemporaryDirectory() as pasta:
            colado, outro = Path(pasta) / "colado.txt", Path(pasta) / "outro.json"
            colado.write_text("Segue o relatório:\n```json\n" + json.dumps(relatorio(), indent=1) + "\n```\nvaleu", encoding="utf-8")
            self.assertEqual(len(desempenho.ler(colado)["cenas"]), 2)
            for ruim in ("", "[]", "{}", '{"formato": 99, "cenas": [1]}', "{quebrado"):
                outro.write_text(ruim, encoding="utf-8")
                with self.assertRaises(base.Aviso):
                    desempenho.ler(outro)
            with self.assertRaises(base.Aviso):
                desempenho.ler(Path(pasta) / "nao_existe.json")

    def test_compara(self):
        with mock.patch("builtins.print"):
            linhas = desempenho.comparar(relatorio(), relatorio(ms=10.0))
        self.assertEqual([l[0] for l in linhas], ["cena", "orla", "feira"])
        self.assertIn("(+20%)", linhas[1][1])

    def test_numeros(self):
        self.assertEqual([desempenho._br(n) for n in (1234567.8, 12.34, 60, 0.85, 0.7)], ["1.234.568", "12,3", "60", "0,85", "0,7"])

    def test_pedidos_que_nao_existem(self):
        for pedido in ({"aparelho": "xpto"}, {"aparelho": "pc_minimo", "cenas": ["xpto"]}, {"aparelho": "pc_minimo", "jogo": "/nao/existe"}):
            with self.assertRaises(base.Aviso):
                desempenho.avaliar(**pedido)


class Mapa(unittest.TestCase):
    """As contas do mapa, sem abrir o jogo. O relevo e as células de verdade se provam em tools/pipeline/teste_esteira.py."""

    def test_para_onde_a_peca_olha(self):
        """O giro de cada engine leva a frente dela para onde a do jogo aponta (jogo: 0 norte, 90 oeste)."""
        for giro in (0.0, 90.0, 180.0, -90.0, 37.5):
            t = math.radians(giro)
            devia = (-math.sin(t), 0.0, -math.cos(t))
            unity = math.radians(mapa.no_lugar("unity", {"pos": [0, 0, 0], "giro": giro})["giro"])
            unreal = math.radians(mapa.no_lugar("unreal", {"pos": [0, 0, 0], "giro": giro})["giro"])
            for engine, frente in (("unity", (math.sin(unity), 0.0, math.cos(unity))), ("unreal", (100.0 * math.cos(unreal), 100.0 * math.sin(unreal), 0.0))):
                for veio, certo in zip(frente, recursos.na_engine(engine, devia)):
                    self.assertAlmostEqual(veio, certo, places=3, msg=f"{engine}, giro {giro}")

    def test_inicio_e_cameras_saem_nos_eixos_da_engine(self):
        """O início e as câmeras do teste de desempenho têm de cair no mesmo lugar nas três versões."""
        cena = {"id": "praca", "nome": "Praça", "camera": [[-245, 5, -200], [0, 0, 0]], "olhar": [[0, 1, 0], [1, 2, 3]]}
        do_jogo = {"recursos": {"banco": [{"pos": [1, 2, 3], "giro": 90.0, "id": "largo:banco"}]}, "inicio": {"pos": [-245, 0, -200], "giro": 90.0}, "perfis": [],
                   "controles": {"acoes": [{"id": "jump"}]}, "cenas": {"aquecer_s": 7, "campo_de_visao": 72, "lista": [cena]}}
        with tempfile.TemporaryDirectory() as pasta, mock.patch.object(recursos, "pasta", return_value=Path(pasta)), \
                mock.patch.object(mapa, "_arquivo", side_effect=lambda nome: Path(pasta) / nome):
            (Path(pasta) / "colocacoes.json").write_text(json.dumps(do_jogo), encoding="utf-8")
            for engine, lugar, camera in (("unreal", [20000.0, -24500.0, 0.0], [20000.0, -24500.0, 500.0]), ("unity", [-245.0, 0.0, 200.0], [-245.0, 5.0, 200.0])):
                (Path(pasta) / "mapa.json").unlink(missing_ok=True)
                mapa._montar(engine, None, ["colocacoes"])
                m = json.loads((Path(pasta) / "mapa.json").read_text(encoding="utf-8"))
                self.assertEqual(m["inicio"], {"pos": lugar, "giro": -90.0})
                self.assertEqual(m["cenas"]["lista"][0]["camera"][0], camera)
                self.assertEqual((m["cenas"]["aquecer_s"], m["cenas"]["lista"][0]["nome"]), (7, "Praça"))
                self.assertEqual(m["controles"], do_jogo["controles"])      # tecla e botão não têm eixo: vão iguais
            do_jogo["recursos"]["mesa"] = do_jogo["recursos"]["banco"]
            (Path(pasta) / "colocacoes.json").write_text(json.dumps(do_jogo), encoding="utf-8")
            with self.assertRaisesRegex(base.Aviso, "mesmo nome: largo:banco"):
                mapa._montar("unity", None, ["colocacoes"])

    def test_placa_diz_que_texto_vai_nela(self):
        """A placa de esquina tem um texto de cada lado: sem o campo, as duas ruas sairiam com o mesmo nome."""
        lista = [{"texto": "RUA A", "largura": 1, "altura": 0.2, "cor": "ffffff", "pos": [0, 2, 0.1], "giro": 0.0},
                 {"texto": "PARE", "largura": 1, "altura": 0.2, "cor": "ffffff", "pos": [0, 2, 0], "giro": 90.0}]
        rua, pare = pacote._letreiros("unreal", lista, {"de": "peca", "name_x": "Rua A", "name_z": "Rua B"})
        self.assertEqual((rua["campo"], rua["pos"]), ("name_x", [10.0, 0.0, 200.0]))
        self.assertNotIn("campo", pare)
        self.assertEqual(rua["olha"], [1.0, 0.0, 0.0])      # a frente do jogo é a frente da Unreal

    def test_cor_de_cada_chao(self):
        self.assertEqual([n for n, _ in mapa._cores()], [*mapa.CAMADAS, "cidade"])
        for _, cor in mapa._cores():
            self.assertRegex(cor, "^#[0-9A-F]{6}$")

    def test_imagem_de_16_bits(self):
        with tempfile.TemporaryDirectory() as pasta:
            arquivo = Path(pasta) / "grade.png"
            numeros = array.array("H", [0, 1, 256, 65535])
            mapa.gravar_png(arquivo, 2, [mapa._bytes(numeros[:2], "big"), mapa._bytes(numeros[2:], "big")], bits=16)
            dados = arquivo.read_bytes()
            self.assertEqual(pacote.lado(arquivo), (2, 2))
            i = dados.index(b"IDAT")
            corpo = zlib.decompress(dados[i + 4:i + 4 + int.from_bytes(dados[i - 4:i], "big")])
            self.assertEqual(corpo, b"\0\0\0\0\1" + b"\0\1\0\xff\xff")

    def test_altura_que_nao_cabe(self):
        menor, maior = mapa.faixa()
        self.assertEqual(list(mapa.em_inteiros([menor, maior])), [0, 65535])
        with self.assertRaisesRegex(base.Aviso, "não cabe"):
            mapa.em_inteiros([0.0, maior + 1.0])

    def test_relevo_de_artista_precisa_de_ficha(self):
        def com(ficha):
            livro = {f"texturas/{recursos.RELEVO}": {"id": recursos.RELEVO, "categoria": "texturas", "estado": "provisorio", **ficha}} if ficha else {}
            with mock.patch.object(recursos, "fichas", return_value=livro):
                return mapa.refeito()
        self.assertIsNone(com(None))
        self.assertIsNone(com({"estado": "planejado"}))
        self.assertEqual(com({"receita": {"de": "arquivo", "arquivo": "README.md"}}), base.RAIZ / "README.md")
        with self.assertRaisesRegex(base.Aviso, "não está nesta máquina"):
            com({"receita": {"de": "arquivo", "arquivo": "library/texturas/fontes/sumiu.png"}})
        with tempfile.NamedTemporaryFile(suffix=".png") as ponteiro:
            ponteiro.write(b"version https://git-lfs.github.com/spec/v1\noid sha256:0\nsize 1\n")
            ponteiro.flush()
            with self.assertRaisesRegex(base.Aviso, "git lfs pull"):
                com({"receita": {"de": "arquivo", "arquivo": ponteiro.name}})

    def test_desenho_do_qgis(self):
        metros = {"type": "name", "properties": {"name": "urn:ogc:def:crs:EPSG::3857"}}

        def ler(geometria, crs=None, **dado):
            with tempfile.TemporaryDirectory() as pasta:
                arquivo = Path(pasta) / "desenho.geojson"
                arquivo.write_text(json.dumps({"type": "FeatureCollection", **({"crs": crs} if crs else {}),
                                               "features": [{"type": "Feature", "properties": dado, "geometry": geometria}]}), encoding="utf-8")
                return mapa.ler_desenho(arquivo)
        self.assertEqual(ler({"type": "Point", "coordinates": [-245, 200]}, metros, id="a", nada=None), [{"id": "a", "pos": [-245.0, -200.0]}])
        self.assertEqual(ler({"type": "MultiLineString", "coordinates": [[[0, 10], [5, 10]]]}, metros), [{"plan": [[0.0, -10.0], [5.0, -10.0]]}])
        self.assertEqual(ler({"type": "Polygon", "coordinates": [[[0, 0], [8, 0], [8, 6], [0, 6], [0, 0]]]}, metros), [{"rect": [0.0, -6.0, 8.0, 0.0]}])
        graus = math.degrees(-245 / mapa.RAIO_DA_TERRA), math.degrees(2 * math.atan(math.exp(200 / mapa.RAIO_DA_TERRA)) - math.pi / 2)
        self.assertEqual(ler({"type": "Point", "coordinates": graus}), [{"pos": [-245.0, -200.0]}])
        with self.assertRaisesRegex(base.Aviso, "longe do mapa"):
            ler({"type": "Point", "coordinates": [-43.2, -22.9]})      # o Rio de verdade não é este mapa


class Importar(unittest.TestCase):
    def test_so_o_que_o_godot_enxerga_pede_importacao(self):
        """Pasta com .gdignore não é do jogo: os scripts dela nunca ganham .uid, e pediriam importação para sempre."""
        with tempfile.TemporaryDirectory() as pasta, mock.patch.object(base, "RAIZ", Path(pasta)):
            for nome in (".godot/global_script_class_cache.cfg", "engines/.gdignore", "engines/godot/teste.gd", "engines/fora.png"):
                (Path(pasta) / nome).parent.mkdir(parents=True, exist_ok=True)
                (Path(pasta) / nome).touch()
            with mock.patch.object(base, "arquivos", return_value=("engines/.gdignore", "engines/fora.png", "engines/godot/teste.gd")):
                self.assertEqual(godot.falta_importar(), "")
            (Path(pasta) / "novo.gd").touch()
            with mock.patch.object(base, "arquivos", return_value=("engines/.gdignore", "engines/godot/teste.gd", "novo.gd")):
                self.assertEqual(godot.falta_importar(), "novo.gd é novo")


class Jogo(unittest.TestCase):
    """O comando que chegaria ao Godot, sem abrir o jogo."""

    def setUp(self):
        self.comando = []
        self.antes = godot.rodar, godot.executavel, os.environ.get("DISPLAY")
        godot.rodar = lambda comando, *_, **__: self.comando.append([str(c) for c in comando])
        godot.executavel = lambda: "godot"
        os.environ["DISPLAY"] = ":0"      # com monitor: sem ele, o comando passa pelo xvfb-run

    def tearDown(self):
        godot.rodar, godot.executavel, tela = self.antes
        if tela is None:
            os.environ.pop("DISPLAY", None)
        else:
            os.environ["DISPLAY"] = tela

    def test_vaga_emprestada(self):
        """Etapa da bateria que abre jogos: com as vagas todas presas, ela segue na dela em vez de esperar para sempre."""
        with tempfile.TemporaryDirectory() as pasta, mock.patch.object(godot.tempfile, "gettempdir", return_value=pasta), \
                mock.patch.dict(os.environ):
            os.environ.pop(godot.EMPRESTADA, None)      # este teste também roda dentro da bateria
            with godot.Vagas(godot.VAGAS) as todas:
                self.assertEqual(len(todas.presas), godot.VAGAS)
                os.environ[godot.EMPRESTADA] = "7"
                with godot.Vagas(3) as dela:
                    self.assertEqual(len(dela.presas), 1)

    def test_robo_so_desenha_para_fotografar(self):
        godot.robo(["--missao=m01_boa_mare"])
        self.assertIn("--headless", self.comando[-1])
        with tempfile.TemporaryDirectory() as raiz, mock.patch.object(base, "RAIZ", Path(raiz)):
            godot.robo(["--planos=sim", "--capturas=build/planos"])
            godot.robo(["--planos=sim", "--capturas=docs/fotos"])
            self.assertTrue((Path(raiz) / "build/planos/.gdignore").is_file())      # as fotos não podem ir no pacote do jogo
            self.assertFalse((Path(raiz) / "docs/fotos/.gdignore").exists())
        self.assertNotIn("--headless", self.comando[-2])
        self.assertIn("--capturas=" + os.path.join(raiz, "build", "planos"), self.comando[-2])

    def test_foto_de_celular_sem_otimizar(self):
        ambientes = []
        godot.rodar = lambda *_, **resto: ambientes.append(resto.get("ambiente"))
        with tempfile.TemporaryDirectory() as pasta:
            godot.foto("vehicle", [], pasta=pasta, renderizador="mobile")
            godot.foto("vehicle", [], pasta=pasta)
        self.assertEqual(ambientes, [godot.SEM_OTIMIZAR, None])

    def test_medir_com_perfil(self):
        godot.medir("crowd", [], "baixo")
        self.assertEqual(self.comando[-1][-1], "baixo")
        for nome, perfil in (("crowd", "inexistente"), ("vehicle", "baixo"), ("inexistente", "")):
            with self.assertRaises(base.Aviso):
                godot.medir(nome, [], perfil)


class Lugares(unittest.TestCase):
    """Procurar no mapa e pôr um lugar novo. O mapa de verdade só se lê: gravar é numa pasta de mentira."""

    def test_bairro_e_agua_como_no_jogo(self):
        """Conferido com CityLayout.district_at: o morro é redondo, e a região nova vale por cima da antiga."""
        for ident, bairro in (("associacao", "sabia"), ("entrada_sabia", "princesa"), ("viatura_sabia", "princesa"), ("arcos", "centro"), ("posto5", "praia"),
                              ("hospital_porto", "porto"), ("mirante_estiva", "porto")):
            self.assertEqual(next(l["bairro"] for l in lugares.lugares() if l["id"] == ident), bairro, ident)
        self.assertTrue(lugares.na_agua(0, 420))
        self.assertFalse(lugares.na_agua(-150, -400))

    def test_procurar(self):
        todos = lugares.lugares()
        self.assertEqual([l["id"] for l in lugares.procurar(todos, "PRACA rosario")], ["praca_rosario"])      # sem acento, sem maiúscula
        self.assertEqual({l["bairro"] for l in lugares.procurar(todos, tipo="hospital")}, {"princesa", "porto"})
        perto = lugares.procurar(todos, perto=(750, -500), raio=60)
        self.assertEqual(perto[0]["id"], "feira_elevado")
        self.assertEqual([l["distancia"] for l in perto], sorted(l["distancia"] for l in perto))

    def test_o_que_nao_se_registra(self):
        def erros(ident="padaria_nova", nome="Padaria Nova", x=-178, z=60, tipo="shop"):
            return " ".join(lugares.conferir_novo(ident, nome, x, z, tipo)[0])
        self.assertEqual(erros(), "")
        for dados, motivo in (({"ident": "Padaria"}, "minúsculas"), ({"ident": "arcos"}, "permanente"), ({"ident": "npc_rosa"}, "permanente"),
                              ({"ident": "viatura"}, "permanente"), ({"nome": "arcos"}, "já existe"), ({"nome": "a\nb"}, "numa linha só"),
                              ({"tipo": "padaria"}, "não tem ícone"), ({"x": 5000}, "fora do mapa"), ({"z": float("nan")}, "fora do mapa")):
            self.assertIn(motivo, erros(**dados), dados)
        self.assertIn("a 0.8 m de", " ".join(lugares.conferir_novo("padaria_nova", "Padaria Nova", -178, 21, "shop")[1]))

    def test_so_a_linha_nova_muda(self):
        novo = lugares.ficha("padaria_nova", "Padaria [Nova], \"a\" boa", -178.004, 60.0, "shop")
        self.assertEqual(novo["pos"], [-178, 60])
        for arquivo in lugares.regioes():
            antes = base.ler(arquivo)
            depois = lugares.inserir(antes, novo)
            a, d = antes.split("\n"), depois.split("\n")
            onde = lugares.linha_de(depois, novo) - 1
            self.assertEqual(d[:onde - 1] + [d[onde - 1].rstrip(",")] + d[onde + 1:], a, arquivo)
        self.assertEqual(json.loads(lugares.inserir('{\n  "pois": [],\n  "b": 1\n}', novo)), {"pois": [novo], "b": 1})
        with self.assertRaisesRegex(base.Aviso, "não achei a lista"):
            lugares.inserir("{}", novo)

    def test_registrar_guarda_como_estava(self):
        with tempfile.TemporaryDirectory() as pasta:
            for arquivo in (*lugares.regioes(), lugares.ICONES, base.IDS):
                (Path(pasta) / arquivo).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(base.RAIZ / arquivo, Path(pasta) / arquivo)
            with mock.patch.object(base, "RAIZ", Path(pasta)):
                antes = base.ler(lugares.MUNDO)
                arquivo, linha, copia = lugares.registrar("padaria_nova", "Padaria Nova", -178, 60, "shop")
                self.assertEqual((arquivo, base.ler(copia)), (lugares.MUNDO, antes))
                self.assertIn('"padaria_nova"', base.ler(arquivo).split("\n")[linha - 1])
                with self.assertRaisesRegex(base.Aviso, "já existe um lugar"):
                    lugares.registrar("padaria_dois", "Padaria Nova", -170, 90, "shop")
                self.assertEqual([p.name for p in (Path(pasta) / "data/world").iterdir() if p.name.startswith(".")], [])


class Defeitos(unittest.TestCase):
    """O registro de defeitos, numa pasta de mentira."""

    NOVO = {"o_que": "O parceiro fica parado", "repetir": "entrar no carro\n2 de 10", "esperado": "ele entra", "gravidade": "atrapalha", "sistema": "jogo.parceiro"}

    def setUp(self):
        registro.sistemas()      # lido uma vez só, e do projeto de verdade
        self.pasta = tempfile.TemporaryDirectory()
        arquivo = Path(self.pasta.name) / defeitos.ARQUIVO
        arquivo.parent.mkdir(parents=True)
        arquivo.write_text(defeitos._texto({"_doc": ["x"], "defeitos": []}), encoding="utf-8")
        troca = mock.patch.object(base, "RAIZ", Path(self.pasta.name))
        troca.start()
        self.addCleanup(self.pasta.cleanup)
        self.addCleanup(troca.stop)

    def test_do_registro_ao_conserto(self):
        d, copia = defeitos.registrar(self.NOVO)
        self.assertEqual((d["id"], d["estado"], d["repetir"]), ("BUG-001", "aberto", "entrar no carro 2 de 10"))
        self.assertEqual(json.loads(base.ler(copia))["defeitos"], [])
        pior, _ = defeitos.registrar({**self.NOVO, "o_que": "Trava ao salvar", "gravidade": "trava o jogo"})
        self.assertEqual([x["id"] for x in defeitos.abertos()], [pior["id"], "BUG-001"])
        with self.assertRaisesRegex(base.Aviso, "consertado sem `teste`"):
            defeitos.registrar({"estado": "consertado"}, "BUG-001")
        with self.assertRaisesRegex(base.Aviso, "descartado sem `causa`"):
            defeitos.registrar({"estado": "descartado"}, "bug-001")
        defeitos.registrar({"estado": "consertado", "teste": "partner _entra"}, "BUG-001")
        self.assertEqual([x["id"] for x in defeitos.abertos()], ["BUG-002"])
        self.assertIn("Teste: partner _entra", defeitos.ficha(defeitos.achar("BUG-001")))
        self.assertEqual(defeitos.conferir(), [])

    def test_recusas(self):
        defeitos.registrar(self.NOVO)
        antes = base.ler(defeitos.ARQUIVO)
        for campos, motivo in ((self.NOVO, "já está registrado: BUG-001"), ({**self.NOVO, "o_que": "Outro", "sistema": "parceiro"}, "jogo.parceiro"),
                               ({"o_que": "Só isto"}, "falta `repetir`"), ({**self.NOVO, "o_que": "x" * 401}, "401 letras")):
            with self.assertRaisesRegex(base.Aviso, motivo):
                defeitos.registrar(campos)
        with self.assertRaisesRegex(base.Aviso, "não há defeito"):
            defeitos.registrar({"causa": "x"}, "BUG-009")
        self.assertEqual(base.ler(defeitos.ARQUIVO), antes)

    def test_conferencia(self):
        dados = {"_doc": ["x"], "defeitos": [{"id": "BUG-002", "estado": "aberto", "data": "2026-01-01", **self.NOVO, "repetir": "x", "desde": "ontem"},
                                             {"id": "BUG-002", "estado": "sumiu", "data": "2026-01-01", **self.NOVO, "repetir": "x", "quem": "eu"}]}
        base.gravar(defeitos.ARQUIVO, defeitos._texto(dados))
        achados = str(defeitos.conferir())
        for motivo in ("fora de ordem ou repetido", "estado `sumiu` não existe"):
            self.assertIn(motivo, achados)
        base.gravar(defeitos.ARQUIVO, json.dumps({**dados, "defeitos": dados["defeitos"][:1]}))
        self.assertIn("fora do formato", str(defeitos.conferir()))


class Servicos(unittest.TestCase):
    """As ferramentas do servidor, chamadas daqui mesmo."""

    def test_como_se_declaram(self):
        for d in servicos.declaracoes():
            self.assertRegex(d["name"], r"^[a-z_]{3,30}$")
            self.assertLessEqual(len(json.dumps(d, ensure_ascii=False)), 1500, d["name"])      # cada letra daqui entra na conversa
            self.assertFalse(d["inputSchema"]["additionalProperties"])
            for campo, c in d["inputSchema"]["properties"].items():
                self.assertTrue(c["description"], (d["name"], campo))
        self.assertLessEqual(len(servidor.INSTRUCOES), 900)      # esta parte entra em toda conversa, com ou sem uso
        escrevem = {n for n, f in servicos.TODAS.items() if not f.so_le}
        self.assertEqual(escrevem, {"registrar_lugar", "registrar_defeito", "testar", "relatorio"})
        self.assertEqual({n for n, f in servicos.TODAS.items() if f.muda}, {"registrar_lugar", "registrar_defeito"})

    def test_pedido_errado_ensina(self):
        def recusa(ferramenta, **dados):
            with self.assertRaises(base.Aviso) as erro:
                servicos.chamar(ferramenta, dados)
            return str(erro.exception)
        self.assertIn("Campos: texto, tipo, bairro", recusa("buscar_lugar", nome="x"))
        self.assertIn("Use: porto, praia", recusa("buscar_lugar", bairro="copacabana"))
        self.assertIn("`x` é um número", recusa("buscar_lugar", x="dez", z=1))
        self.assertIn("`avisos` é true ou false", recusa("validar", avisos="sim"))
        self.assertIn("falta `nome`", recusa("testar"))
        self.assertIn("só letras", recusa("testar", nome="../x; ls"))
        self.assertIn("Existem: estado", recusa("apagar"))
        self.assertIn("mande `x` e `z`", recusa("buscar_lugar", x=1))

    def test_campo_nao_vira_opcao(self):
        """Texto com cara de opção, de comando ou de caminho de fora é só um texto que não existe: nada roda com ele."""
        alvo = "zz_injecao.txt"
        for ferramenta, campo in (("relatorio", "desde"), ("tarefas", "id"), ("recursos", "id"), ("dependencias", "alvo"),
                                  ("defeitos", "id"), ("fases", "fase"), ("validar", "assuntos"), ("testar", "nome")):
            for texto in (f"--output={alvo}", f"../{alvo}", f"$(touch {alvo})"):
                dados = {campo: [texto] if campo == "assuntos" else texto, **({"tipo": "mudancas"} if ferramenta == "relatorio" else {})}
                try:
                    codigo = servicos.chamar(ferramenta, dados)[0]
                except base.Aviso:
                    codigo = 2
                self.assertEqual(codigo, 2, (ferramenta, texto))
        self.assertFalse((base.RAIZ / alvo).exists() or (base.RAIZ.parent / alvo).exists())

    def test_do_terminal(self):
        self.assertEqual(servicos.do_terminal("buscar_lugar", ["texto=a=b", "x=-1.5"]), {"texto": "a=b", "x": -1.5})
        self.assertEqual(servicos.do_terminal("validar", ["assuntos=ids, numeros", "avisos=não"]), {"assuntos": ["ids", "numeros"], "avisos": False})
        for ruim in ("texto", "x=dez"):
            with self.assertRaises(base.Aviso):
                servicos.do_terminal("buscar_lugar", [ruim])

    def test_respostas(self):
        codigo, texto = servicos.chamar("buscar_lugar", {"texto": "terminal do porto"})
        self.assertEqual(codigo, 0)
        self.assertIn("terminal_porto", texto)
        self.assertEqual(servicos.chamar("tarefas", {"id": "F9"})[0], 2)
        self.assertIn("não há tarefa `F9`", servicos.chamar("tarefas", {"id": "F9"})[1])      # o motivo, e não uma resposta vazia
        self.assertIn("usa: ", servicos.chamar("dependencias", {"alvo": "jogo.parceiro"})[1])
        self.assertEqual(servicos.chamar("validar", {"assuntos": ["ids"]})[0], 0)
        self.assertIn("nada foi gravado", servicos.chamar("conferir_lugar", {"id": "padaria_nova", "nome": "Padaria Nova", "x": -178, "z": 60})[1])

    def test_resposta_comprida_e_cortada(self):
        longa = "\n".join(f"linha {i}" for i in range(2000))
        curta = servicos.cortar(longa)
        self.assertLess(len(curta), servicos.TAMANHO + 100)
        self.assertRegex(curta.split("\n")[-1], r"^\[cortado: mais \d+ letras")
        self.assertEqual(servicos.cortar("a"), "a")


class ServidorMcp(unittest.TestCase):
    """O protocolo, com o servidor de pé, como um cliente o vê."""

    MODERNO = {servidor.META + "protocolVersion": "2026-07-28", servidor.META + "clientCapabilities": {}}
    LENTA = """import sys, time
sys.dont_write_bytecode = True
sys.path.insert(0, {estudio!r})
import servicos

@servicos.ferramenta("Lenta", "Demora, e marca que mandaram parar.")
def lenta():
    try:
        open({marca!r} + ".comecou", "w").close()
        time.sleep(30)
    except KeyboardInterrupt:
        open({marca!r}, "w").close()
        raise

sys.exit(servicos.atender_servidor(sys.argv[2]))
"""

    def abrir(self):
        """Um servidor ligado a dois canos: (escrever um pedido, esperar a próxima resposta, fechar a entrada)."""
        ler_pedido, por_pedido = os.pipe()
        ler_resposta, por_resposta = os.pipe()
        respostas, entrada = queue.Queue(), os.fdopen(por_pedido, "wb", 0)

        def servir():
            with os.fdopen(ler_pedido, "rb") as pedidos, os.fdopen(por_resposta, "wb") as saida:
                servidor.Servidor(pedidos, saida).atender()

        def escutar():
            with os.fdopen(ler_resposta, "rb") as linhas:
                for linha in linhas:
                    respostas.put(json.loads(linha))
        servindo = [threading.Thread(target=f, daemon=True) for f in (servir, escutar)]
        for s in servindo:
            s.start()

        def fechar():
            entrada.close()
            for s in servindo:
                s.join(15)
                self.assertFalse(s.is_alive())
        self.addCleanup(fechar)

        def mandar(metodo, ident=None, **params):
            entrada.write(json.dumps({"jsonrpc": "2.0", **({"id": ident} if ident is not None else {}), "method": metodo, "params": params}).encode() + b"\n")
            return respostas.get(timeout=30) if ident is not None and metodo != "tools/call" else None
        return mandar, respostas, entrada, fechar

    def test_as_duas_geracoes(self):
        mandar, respostas, _, _ = self.abrir()
        r = mandar("server/discover", 1, _meta=self.MODERNO)["result"]
        self.assertEqual((r["resultType"], r["supportedVersions"], r["_meta"][servidor.META + "serverInfo"]["name"]), ("complete", ["2026-07-28"], "ucs"))
        novas = mandar("tools/list", 2, _meta=self.MODERNO)["result"]
        self.assertEqual((novas["resultType"], novas["cacheScope"]), ("complete", "private"))
        r = mandar("initialize", 3, protocolVersion="2025-06-18", capabilities={}, clientInfo={"name": "t", "version": "0"})["result"]
        self.assertEqual((r["protocolVersion"], r["capabilities"]), ("2025-06-18", {"tools": {}}))
        mandar("notifications/initialized")
        self.assertEqual(mandar("tools/list", 4)["result"], {"tools": novas["tools"]})
        self.assertEqual(novas["tools"], servicos.declaracoes())
        self.assertEqual(mandar("ping", 5)["result"], {})
        self.assertEqual(mandar("initialize", 6, protocolVersion="1999-01-01")["result"]["protocolVersion"], "2025-11-25")
        for ident, nome, dados, erro, trecho in ((7, "buscar_lugar", {"texto": "terminal"}, False, "terminal_porto"),
                                                 (8, "buscar_lugar", {"bairro": "lapa"}, True, "não pode ser `lapa`"),
                                                 (9, "defeitos", {"id": "BUG-999"}, True, "não há defeito")):
            mandar("tools/call", ident, name=nome, arguments=dados)
            r = respostas.get(timeout=30)
            self.assertEqual((r["id"], r["result"]["isError"]), (ident, erro))
            self.assertIn(trecho, r["result"]["content"][0]["text"])

    def test_pedidos_que_nao_servem(self):
        mandar, respostas, entrada, _ = self.abrir()
        self.assertEqual(mandar("tools/list", 1)["error"]["code"], -32602)      # nem versão, nem `initialize` antes
        r = mandar("server/discover", 2, _meta={**self.MODERNO, servidor.META + "protocolVersion": "1900-01-01"})["error"]
        self.assertEqual((r["code"], r["data"]), (-32022, {"supported": ["2026-07-28"], "requested": "1900-01-01"}))
        self.assertEqual(mandar("resources/list", 3, _meta=self.MODERNO)["error"]["code"], -32601)
        mandar("tools/call", 4, name="apagar_tudo", arguments={}, _meta=self.MODERNO)
        self.assertEqual(respostas.get(timeout=30)["error"]["code"], -32602)
        for linha, codigo in ((b"nada\n", -32700), (b"[]\n", -32600), (b'{"id": true, "method": "x"}\n', -32600)):
            entrada.write(linha)
            r = respostas.get(timeout=30)
            self.assertEqual((r["error"]["code"], "id" in r), (codigo, False))

    def test_desistir_encerra_o_que_abriu(self):
        """Cancelar e fechar a conversa param o processo da ferramenta, e de um pedido cancelado não vem resposta."""
        with tempfile.TemporaryDirectory() as pasta:
            falso, marca = Path(pasta) / "a/b/ucs.py", Path(pasta) / "parou"
            falso.parent.mkdir(parents=True)
            falso.write_text(self.LENTA.format(estudio=str(Path(servidor.UCS).parent), marca=str(marca)), encoding="utf-8")

            def comecar(mandar):
                mandar("initialize", 1, protocolVersion="2025-11-25")
                mandar("tools/call", 2, name="lenta")
                self.esperar(Path(str(marca) + ".comecou"))
            with mock.patch.object(servidor, "UCS", falso):
                mandar, respostas, _, _ = self.abrir()
                comecar(mandar)
                mandar("notifications/cancelled", requestId=2)
                self.esperar(marca)
                self.assertEqual(mandar("ping", 3)["id"], 3)
                self.assertTrue(respostas.empty())
                for feito in (marca, Path(str(marca) + ".comecou")):
                    feito.unlink()
                mandar, respostas, _, fechar = self.abrir()
                comecar(mandar)
                fechar()
                self.assertTrue(marca.exists())

    def esperar(self, arquivo):
        limite = time.monotonic() + 20
        while not arquivo.exists():
            self.assertLess(time.monotonic(), limite, f"{arquivo.name} não apareceu")
            time.sleep(0.02)


if __name__ == "__main__":
    unittest.main()
