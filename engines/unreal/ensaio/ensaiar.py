#!/usr/bin/env python3
"""Ensaia a importação e a montagem da cidade sem a Unreal, com o editor de mentira de unreal.py:

    python3 engines/unreal/ensaio/ensaiar.py <pasta do pacote> [ids ou categorias]

Prova que os scripts funcionam até o fim com o pacote de verdade, que as medidas, os materiais e os ossos batem, que a segunda
importação não refaz nada, que montar de novo não duplica nem apaga o que é seu, e que cada defeito conhecido é percebido. O
comportamento da engine é imitado: aprovado aqui quer dizer "pronto para tentar no editor", não "funciona na Unreal".

O que se espera é calculado aqui, direto do pacote.json e do mapa.json, sem usar as contas do importador: conta que se
confere com ela mesma aprova qualquer erro.
"""

import cmath
import json
import math
import random
import runpy
import sys
import tempfile
from collections import Counter
from pathlib import Path

sys.dont_write_bytecode = True
AQUI = Path(__file__).resolve().parent
sys.path[:0] = [str(AQUI), str(AQUI.parent / "Content/Python"), str(AQUI.parents[1])]

import unreal  # noqa: E402  (o de mentira, desta pasta)
import ucs_importar  # noqa: E402
import ucs_mapa  # noqa: E402
import ucs_pacote as pacote  # noqa: E402

DEFEITOS = {                # o que a engine pode fazer de errado: o que tem de aparecer no relatório
    "escala": "a medida não bate",
    "eixo": "a medida não bate",
    "sem_colisao": "a colisão do arquivo não entrou",
    "sem_fbx": "depois de importar não existe",
    "movimento_curto": "o movimento dura",
}


class Ensaio:
    def __init__(self, pasta, pedidos=()):
        self.pasta, self.pedidos, self.falhas, self.feitas = Path(pasta), list(pedidos), [], 0
        self.dados = json.loads((self.pasta / "pacote.json").read_text(encoding="utf-8"))
        self.ficha = {r["id"]: r for r in self.dados["recursos"]}

    def confere(self, certo, texto):
        self.feitas += 1
        if not certo:
            self.falhas.append(texto)
            print("  FALHOU  " + texto)

    def zerar(self):
        unreal.zerar(tempfile.mkdtemp(prefix="ucs-unreal-"))
        self.livro = pacote.Pacote(self.pasta)

    def com_o_que_ainda_nao_ha(self):
        """O importador aceita mapa de relevo em material e carro com nome e cor. O pacote de hoje não tem nenhum dos dois: aqui
        eles são postos à mão, para essa parte não chegar ao editor sem nunca ter rodado."""
        d = self.livro.dados
        emprestada = next(t for t in d["texturas"] if t["tipo"] == "acabamento" and t["nome"] not in self.livro.sem_filtro())
        d["texturas"].append({**emprestada, "nome": "T_ensaio_normal", "tipo": "normal"})
        self.livro.texturas["T_ensaio_normal"] = d["texturas"][-1]
        dono = next(m for m in d["materiais"].values() if emprestada["nome"] in m["texturas"].values())
        dono["texturas"]["normal"] = "T_ensaio_normal"
        self.dados = d
        if "hatch" in self.livro.recursos:
            self.livro.mapa["colocacoes"].setdefault("hatch", []).append(
                {"pos": [20000.0, -24500.0, 16.0], "giro": 30.0, "escala": 1.1, "id": "ensaio:carro", "cor": "#2F6DB5"})

    def importar(self, pedidos=None):
        return ucs_importar.Importador(self.livro).importar(self.pedidos if pedidos is None else pedidos)

    # --- importar ---
    def importacao(self):
        self.zerar()
        self.com_o_que_ainda_nao_ha()
        fora = self.importar()
        quantos = sum(len(r["arquivos"]) for r in self.livro.escolher(self.pedidos))
        print(f"importação: {fora.resumo()}")
        self.confere(not fora.erros and not fora.avisos, f"a importação limpa reclamou: {(fora.erros + fora.avisos)[:3]}")
        self.confere(fora.certos >= quantos, f"{fora.certos} prontos para {quantos} arquivos de malha e movimento")
        self.confere(not [t for tipo, t in unreal.registro if tipo == "erro"], f"o editor reclamou: {unreal.registro[:3]}")
        soltos = sorted(set(unreal.disco) - unreal.gravados - {"/Interchange/Pipelines/DefaultAssetsPipeline", "/Engine/EngineMaterials/DefaultNormal"})
        self.confere(not soltos, f"ficou sem gravar: {soltos[:3]}")
        de_novo = self.importar()
        self.confere(de_novo.certos == 0 and de_novo.iguais == fora.certos, f"a segunda importação refez {de_novo.certos}")
        manequim = unreal.disco.get(f"{pacote.RAIZ}/personagens/SK_manequim")
        for r in self.livro.escolher(self.pedidos):
            for a in r["arquivos"]:
                nome = f"{self.livro.destino(r)}/{Path(a['arquivo']).stem}"
                ativo = unreal.disco[nome]
                if a["preparo"] == "unido":
                    self.malha(r, ativo, unreal.disco.get(nome + pacote.VIDRO))
                elif r["tipo"] == "movimento":
                    self.confere(ativo._esqueleto is manequim.skeleton, f"{nome}: o movimento não é do esqueleto da gente")
                elif a["preparo"] in pacote.ESQUELETO:
                    self.vestida(r, nome, ativo.materials, ativo._malha.materiais)
                    comum = ativo.skeleton is manequim.skeleton and ativo.physics_asset is manequim.physics_asset if manequim else False
                    self.confere(comum == (r["tipo"] == "pessoa"), f"{nome}: esqueleto trocado")
        self.texturas()
        self.sons()

    def vestida(self, r, nome, lugares, no_arquivo):
        certos = [m.material_interface is unreal.disco.get(f"{pacote.RAIZ}/materiais/MI_{r['materiais'][lugar]}", "não entrou")
                  for m, lugar in zip(lugares, no_arquivo)]
        self.confere(len(lugares) == len(no_arquivo) and all(certos), f"{nome}: material trocado ou faltando")

    def texturas(self):
        """Cor é sRGB e máscara não; paleta não borra com o vizinho; o que se repete, repete."""
        paletas = {t for m in self.dados["materiais"].values() if m["sem_filtro"] for t in m["texturas"].values()}
        for t in self.dados["texturas"]:
            ativo = unreal.disco.get(f"{pacote.RAIZ}/texturas/{t['nome']}")
            if ativo is None:
                continue
            paleta = t["nome"] in paletas
            borda = unreal.TextureAddress.TA_WRAP if t["repete"] else unreal.TextureAddress.TA_CLAMP
            self.confere(ativo.srgb is t["srgb"] and ativo.srgb is (t["tipo"] in ("cor", "luz")), f"{t['nome']}: cor lida como número, ou o contrário")
            self.confere(ativo.address_x is borda and ativo.address_y is borda, f"{t['nome']}: a borda não é a do pacote")
            self.confere((ativo.filter is unreal.TextureFilter.TF_NEAREST) == paleta, f"{t['nome']}: paleta com filtro, ou textura sem")
            self.confere((ativo.mip_gen_settings is unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS) == paleta, f"{t['nome']}: redução no lugar errado")
            self.confere((ativo.compression_settings is unreal.TextureCompressionSettings.TC_NORMALMAP) == (t["tipo"] == "normal"),
                         f"{t['nome']}: relevo comprimido como cor, ou o contrário")

    def sons(self):
        for s in self.dados["audio"]:
            som = unreal.disco.get(f"{pacote.RAIZ}/audio/{s['id']}")
            if som is not None:
                self.confere(som.get_editor_property("looping") is s["ciclo"], f"{s['id']}: o som que se repete, não repete")
                self.confere(som.sound_class_object is unreal.disco[f"{pacote.RAIZ}/audio/SC_{s['uso']}"], f"{s['id']}: na classe errada")

    def malha(self, r, malha, vidro):
        nome = malha.get_name()
        self.vestida(r, nome, malha.static_materials, malha._malha.materiais)
        self.confere(malha._nanite.enabled and not (vidro and vidro._nanite.enabled), f"{nome}: Nanite no lugar errado")
        self.confere(malha._uv_inteiro or r["tipo"] != "celula", f"{nome}: textura do piso guardada com meia precisão")
        if r["tipo"] == "celula" and len(r["arquivos"]) > 1:
            simples = malha.get_editor_property("complex_collision_mesh")
            usa = malha.get_editor_property("body_setup").get_editor_property("collision_trace_flag")
            self.confere(simples is not None and usa is unreal.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE, f"{nome}: sem chão para pisar")

    # --- a conta dos materiais ---
    def materiais(self):
        """Percorre os nós do material-pai com valores sorteados e compara com a conta escrita no ASSET_PIPELINE.md."""
        sorte = random.Random(7)
        for ident, m in self.livro.materiais.items():
            instancia = unreal.disco.get(f"{pacote.RAIZ}/materiais/MI_{ident}")
            if instancia is None:
                continue
            tintas = {t: [sorte.random() for _ in range(4)] for t in ("cor", "acabamento", "mascara", "luz", "normal")}
            amostra = {"texturas": {f"{pacote.RAIZ}/texturas/{nome}": tintas[tipo] for tipo, nome in m["texturas"].items() if tipo in tintas},
                       "vertice": [sorte.random() for _ in range(4)], "ator": None}
            cor = _linear(m["cor"])
            esperado = [c * (t if "cor" in m["texturas"] else 1.0) for c, t in zip(cor, tintas["cor"])][:3]
            lados = instancia.get_editor_property("base_property_overrides")
            dois = lados.get_editor_property("override_two_sided") and lados.get_editor_property("two_sided")
            self.confere(dois == m["dois_lados"], f"{ident}: o avesso some, ou aparece sem precisar")
            if m["cor_do_vertice"]:
                onde = tintas["mascara"][0] if "mascara" in m["texturas"] else 1.0
                esperado = [c * (1.0 + (v ** 2.2 - 1.0) * onde) for c, v in zip(esperado, amostra["vertice"])]
            sai = conta(instancia, amostra)
            self.confere(_perto(sai["MP_BASE_COLOR"], esperado), f"{ident}: a cor sai {sai['MP_BASE_COLOR']}, e era {esperado}")
            tem = "acabamento" in m["texturas"]
            self.confere(_perto(sai["MP_ROUGHNESS"], [m["aspereza"] * (tintas["acabamento"][1] if tem else 1.0)]), f"{ident}: aspereza errada")
            self.confere(_perto(sai["MP_METALLIC"], [m["metal"] * (tintas["acabamento"][2] if tem else 1.0)]), f"{ident}: metal errado")
            if m["transparente"]:
                self.confere(_perto(sai["MP_OPACITY"], [cor[3]]), f"{ident}: transparência errada")
                continue
            self.confere(_perto(sai["MP_AMBIENT_OCCLUSION"], [tintas["acabamento"][0] if tem else 1.0]), f"{ident}: sombra de canto errada")
            self.confere(_perto(sai["MP_EMISSIVE_COLOR"], [0.0, 0.0, 0.0]), f"{ident}: janela acesa de dia")
            self.confere(_perto(sai["MP_NORMAL"], tintas["normal"][:3] if "normal" in m["texturas"] else [0.0, 0.0, 1.0]), f"{ident}: relevo errado")
            if m["nome"] == ucs_importar.PINTURA:
                tinta = [0.8, 0.1, 0.05, 1.0]
                sai = conta(instancia, {**amostra, "ator": tinta})
                self.confere(_perto(sai["MP_BASE_COLOR"], [c * t for c, t in zip(tinta, tintas["cor"])][:3]), f"{ident}: a cor do ator não manda")

    # --- montar ---
    def cidade(self):
        """A cidade inteira, com tudo importado; depois outra vez, com coisas postas à mão no meio."""
        m = ucs_mapa.Montagem(self.livro)
        fora = m.montar()
        mapa = self.livro.mapa
        todas = [(i, c) for i, lista in mapa["colocacoes"].items() for c in lista]
        com_nome = [c for _, c in todas if "id" in c and not c.get("escondido")]
        de_longe = [c for i, c in todas if self.ficha[i].get("sempre_carregado") and not c.get("escondido")]
        mundo = unreal.UnrealEditorSubsystem.aberto
        print(f"cidade: {m.contas['celulas']} células, {m.contas['instancias']} repetidos em {len(mundo._instancias)} tipos, {m.contas['atores']} com nome ou de longe, "
              f"{m.contas['textos']} letreiros")
        self.confere(not fora.erros, f"a montagem reclamou: {fora.erros[:3]}")
        self.confere(mundo._particionado, "o mapa não nasceu com World Partition")
        self.confere(m.contas["celulas"] == len(mapa["celulas"]), "falta célula")
        self.confere(m.contas["atores"] == len(com_nome) + len([c for c in de_longe if "id" not in c]), "falta lugar com nome, ou peça que se vê de longe")
        self.confere(m.contas["atores"] + m.contas["instancias"] == len([1 for _, c in todas if not c.get("escondido")]), "falta peça repetida")
        corpos = {k: v for k, v in mundo._instancias.items() if pacote.VIDRO not in k}
        self.confere(sum(map(len, corpos.values())) == m.contas["instancias"], "instância que não corresponde a peça nenhuma")
        self.confere(all(any(f"ucs:{c['id']}" in a.tags for a in mundo._atores) for c in com_nome), "lugar com nome sem a marca dele")
        base = [a for a in mundo._atores if a._pasta == "UCS/Celulas/base"]
        self.confere(base and not any(a.get_editor_property("is_spatially_loaded") for a in base), "a camada de longe sumiria ao se afastar")
        firmes = {tuple(round(v) for v in (a._lugar.x, a._lugar.y, a._lugar.z)) for a in mundo._atores if not a.get_editor_property("is_spatially_loaded")}
        self.confere(de_longe and all(tuple(round(v) for v in c["pos"]) in firmes for c in de_longe), "guindaste ou navio sumiria ao se afastar")
        self.pinturas(mundo, todas)
        self.lugares(mundo, todas)
        self.placas(mundo)
        self.cenario(mundo)
        antes = (len(mundo._atores), {k: len(v) for k, v in mundo._instancias.items()})
        meu = unreal.EditorActorSubsystem.spawn_actor_from_class(unreal.PlayerStart, unreal.Vector())
        sol = next(a for a in mundo._atores if a._nome == "sol")
        sol.__dict__["_giro"] = unreal.Rotator(0.0, -10.0, 90.0)
        ucs_mapa.Montagem(self.livro).montar()
        mundo = unreal.UnrealEditorSubsystem.aberto
        self.confere((len(mundo._atores) - 1, {k: len(v) for k, v in mundo._instancias.items()}) == antes, "montar de novo mudou a quantidade de coisas")
        self.confere(any(a is meu for a in mundo._atores), "montar de novo apagou o que foi posto à mão")
        self.confere(next(a for a in mundo._atores if a._nome == "sol")._giro.yaw == 90.0, "montar de novo desfez a luz")
        perto = ucs_mapa.Montagem(self.livro)
        perto.montar(pacote.Pacote.do_jogo(-252.0, -205.0), 15000.0)
        self.confere(0 < perto.contas["celulas"] < m.contas["celulas"] / 4 and 0 < perto.contas["instancias"] < m.contas["instancias"] / 4, "o pedaço em volta de um ponto não é um pedaço")

    def lugares(self, mundo, todas):
        """Cada coisa no lugar, no giro e no tamanho que o mapa diz."""
        def marca(p, giro, escala):
            return tuple(round(v) for v in p), round(giro % 360.0, 1) % 360.0, round(escala, 3)

        def de(v):
            return v.x, v.y, v.z

        esperadas = Counter((i, marca(c["pos"], c["giro"], c.get("escala", 1.0))) for i, c in todas
                            if "id" not in c and not self.ficha[i].get("sempre_carregado") and not c.get("escondido"))
        achadas = Counter()
        for tipo, lista in mundo._instancias.items():
            t = unreal.disco[f"{pacote.RAIZ}/Mapas/Tipos/{tipo}"]
            solido = t.get_editor_property("body_instance").get_editor_property("collision_profile_name") == "BlockAll"
            self.confere(solido and not t.get_editor_property("enable_density_scaling"), f"{tipo}: atravessa parede, ou some em máquina fraca")
            if pacote.VIDRO not in tipo:
                achadas.update((t.mesh.get_name()[3:], marca(de(x.translation), x.rotation.yaw, x.scale3d.x)) for x in lista)
        self.confere(achadas == esperadas, f"peça repetida fora do lugar: {list((achadas - esperadas).items())[:2]} e era {list((esperadas - achadas).items())[:2]}")
        por_nome = {a._nome: a for a in mundo._atores}
        for ident, c in todas:
            if "id" not in c or c.get("escondido"):
                continue
            a = por_nome[c["id"]]
            self.confere(marca(de(a._lugar), a._giro.yaw, a._escala.x) == marca(c["pos"], c["giro"], c.get("escala", 1.0)), f"{c['id']}: fora do lugar")
            tem_vidro = f"{self.livro.destino(self.ficha[ident])}/SM_{ident}{pacote.VIDRO}" in unreal.disco
            vidro = por_nome.get(f"{c['id']}_vidro")
            self.confere(vidro._pai is a and de(vidro._lugar) == de(a._lugar) if tem_vidro else vidro is None, f"{c['id']}: vidro solto ou faltando")
            pintada = [n for n, m in enumerate(a.static_mesh_component.static_mesh.static_materials) if m.material_slot_name == ucs_importar.PINTURA]
            if c.get("cor") and pintada:
                pintura = a.static_mesh_component._por_cima.get(pintada[0])
                cor = pintura._valores["Cor"] if pintura else unreal.LinearColor()
                self.confere(_perto([cor.r, cor.g, cor.b], _linear(c["cor"])[:3]), f"{c['id']}: sem a cor do mapa")
        for c in self.livro.mapa["celulas"]:
            self.confere(de(por_nome[c["id"]]._lugar) == tuple(c["pos"]), f"{c['id']}: célula fora do lugar")

    def placas(self, mundo):
        """Cada letreiro na placa dele: a conta do giro é refeita com números complexos."""
        esperados = Counter()
        fachadas = [(c["id"], [{"pos": c["pos"], "giro": 0.0}]) for c in self.livro.mapa["celulas"]]
        for ident, lista in [*self.livro.mapa["colocacoes"].items(), *fachadas]:
            for c in lista:
                for l in self.ficha[ident].get("letreiros", ()) if not c.get("escondido") else ():
                    vira, k = cmath.exp(1j * math.radians(c["giro"])), c.get("escala", 1.0)
                    p, olha = complex(*l["pos"][:2]) * vira * k + complex(*c["pos"][:2]), complex(*l["olha"][:2]) * vira
                    texto = str(c[l["campo"]]) if l.get("campo") in c else l["texto"]
                    esperados[(texto.upper(), round(p.real), round(p.imag), round(l["pos"][2] * k + c["pos"][2]), l["cor"].lower(),
                               round(olha.real, 2) + 0.0, round(olha.imag, 2) + 0.0)] += 1
                    self.maior = max(getattr(self, "maior", 0.0), l["altura"] * 100.0 * k)
        achados, tamanhos = Counter(), []
        for a in mundo._atores:
            if isinstance(a, unreal.TextRenderActor):
                t, c, olha = a.text_render, a.text_render.text_render_color, cmath.exp(1j * math.radians(a._giro.yaw))
                achados[(t.text, round(a._lugar.x), round(a._lugar.y), round(a._lugar.z), f"{c.r:02x}{c.g:02x}{c.b:02x}",
                         round(olha.real, 2) + 0.0, round(olha.imag, 2) + 0.0)] += 1
                tamanhos.append(t.world_size)
        self.confere(achados == esperados, f"letreiro errado: {list((achados - esperados))[:2]}, e era {list((esperados - achados))[:2]}")
        self.confere(self.maior * 0.3 < max(tamanhos) <= self.maior and min(tamanhos) > 1.0, f"letra de {min(tamanhos):.1f} a {max(tamanhos):.1f} cm: não cabe na placa ou não se lê")

    def cenario(self, mundo):
        por_nome = {a._nome: a for a in mundo._atores}
        falta = [n for n in ("sol", "atmosfera", "luz do ceu", "nuvens", "maresia", "inicio") if n not in por_nome]
        self.confere(not falta, f"falta no cenário: {falta}")
        for c in json.loads((self.pasta / "mapa.json").read_text(encoding="utf-8"))["cenas"]["lista"]:
            a = por_nome[f"medir_{c['id']}"]
            campo = math.tan(math.radians(a.camera_component.field_of_view) / 2.0) / math.tan(math.radians(self.livro.mapa["cenas"]["campo_de_visao"]) / 2.0)
            alvo = [q - p for p, q in zip(c["camera"][0], c["olhar"][0])]
            giro, sobe = math.radians(a._giro.yaw), math.radians(a._giro.pitch)
            mira = [math.cos(sobe) * math.cos(giro), math.cos(sobe) * math.sin(giro), math.sin(sobe)]
            certo = sum(p * q for p, q in zip(alvo, mira)) / math.hypot(*alvo)
            self.confere(abs(campo - 16.0 / 9.0) < 0.01 and certo > 0.99999, f"medir_{c['id']}: a câmera não vê o que a da base vê")
        self.confere(pacote.Pacote.do_jogo(-245.0, -200.0) == [20000.0, -24500.0], "o ponto dito como na base cai em outro lugar")

    def comandos(self, amostra):
        """Os mesmos comandos que se digitam no editor, com o relatório que eles deixam."""
        self.zerar()
        onde = f"--pacote={self.pasta}"
        relatorio = Path(unreal.Paths.projeto) / "Saved/UCS/importacao.txt"
        self.digitar("ucs_importar.py", amostra, onde)
        self.confere(relatorio.is_file() and "0 aviso(s), 0 erro(s)" in relatorio.read_text(encoding="utf-8"), "o comando não deixou relatório")
        self.digitar("ucs_mapa.py", "relevo", onde)
        self.confere(ucs_importar.principal(["nao_existe", onde]) is None and "nao_existe" in unreal.registro[-1][1], "ID errado passou sem aviso")
        self.confere(ucs_importar.principal([amostra]) is None and "pacote.json" in unreal.registro[-1][1], "pasta sem pacote passou sem aviso")
        linhas = ucs_mapa.principal(["relevo", onde])
        r = self.livro.mapa["relevo"]
        self.confere(any(f"{r['componentes']} x {r['componentes']}" in l for l in linhas), "os números do Landscape não saíram")
        chao = unreal.disco.get(f"{pacote.RAIZ}/materiais/M_UCS_Chao")
        self.confere(chao is not None, "o material do chão não nasceu")
        self.confere(chao and chao.blend_mode == unreal.BlendMode.BLEND_MASKED and "MP_OPACITY_MASK" in chao._saidas, "o chão não tem como abrir a boca do túnel")
        self.confere(len(r["bocas"]) == 2 and all(any(f"X {de[0]:g} a {ate[0]:g}" in l for l in linhas) for de, ate in r["bocas"]), "faltou dizer onde o túnel abre")
        self.confere(ucs_mapa.principal(["--perto=longe", onde]) is None and "--perto=x,z" in unreal.registro[-1][1], "ponto mal escrito passou sem aviso")

    @staticmethod
    def digitar(script, *argumentos):
        """Como o editor faz com `py script.py argumentos`: o arquivo roda inteiro, com o nome de programa principal."""
        caminho = str(AQUI.parent / "Content/Python" / script)
        antes, sys.argv = sys.argv, [caminho, *argumentos]
        try:
            runpy.run_path(caminho, run_name="__main__")
        finally:
            sys.argv = antes

    def pinturas(self, mundo, todas):
        """Cada carro parado com a cor que o mapa diz, contada pelas cores do mapa e pelas do que foi montado."""
        esperadas, achadas = {}, {}
        for ident, c in todas:
            if c.get("cor") and "id" not in c and not c.get("escondido") and "veiculo_pintura" in self.livro.recursos[ident]["materiais"]:
                chave = (ident, c["cor"].upper())
                esperadas[chave] = esperadas.get(chave, 0) + 1
        for tipo, lugares in mundo._instancias.items():
            t = unreal.disco[f"{pacote.RAIZ}/Mapas/Tipos/{tipo}"]
            for n, slot in enumerate(t.mesh.static_materials if t.override_materials else ()):
                if slot.material_slot_name == ucs_importar.PINTURA:
                    c = t.override_materials[n]._valores["Cor"]
                    chave = (t.mesh.get_name()[3:], "#" + "".join(f"{round(_srgb(v) * 255):02X}" for v in (c.r, c.g, c.b)))
                    achadas[chave] = achadas.get(chave, 0) + len(lugares)
        self.confere(achadas == esperadas, f"cor de carro trocada: {sorted(set(achadas.items()) ^ set(esperadas.items()))[:4]}")

    # --- os defeitos ---
    def defeitos(self, amostra):
        for defeito, mensagem in DEFEITOS.items():
            self.zerar()
            unreal.defeitos.add(defeito)
            fora = self.importar(amostra)
            self.confere(any(mensagem in t for t in fora.erros + fora.avisos), f"defeito `{defeito}` passou sem ninguém ver")
            sem_marca = [e.partition(":")[0] for e in fora.erros]
            prontos = [i for i in sem_marca if ucs_importar.MARCA in unreal.disco.get(f"{self.livro.destino(self.livro.recursos[i])}/SM_{i}", unreal.Object()).__dict__.get("_marcas", {})]
            self.confere(defeito == "sem_fbx" or not prontos, f"defeito `{defeito}`: {prontos} entrou como pronto")
        # a engine deu outro nome a tudo, ou guardou o número do material em vez do nome: dá para consertar sozinho
        for defeito in ("outro_nome", "lugar_numerado"):
            self.zerar()
            unreal.defeitos.add(defeito)
            sozinhas = [i for i in amostra if not any("vidro" in m for m in self.livro.recursos[i]["materiais"])] if defeito == "outro_nome" else amostra
            fora = self.importar(sozinhas)
            self.confere(not fora.erros, f"defeito `{defeito}` não foi contornado: {fora.erros[:2]}")
            for r in self.livro.escolher(sozinhas):
                nome = f"{self.livro.destino(r)}/SM_{r['id']}"
                if nome in unreal.disco:
                    self.malha(r, unreal.disco[nome], unreal.disco.get(nome + pacote.VIDRO))
        # uma entrada de nó que mudou de nome: nada de material pela metade no projeto, e a forma entra assim mesmo
        self.zerar()
        unreal.defeitos.add("entrada:Alpha")
        fora = self.importar(amostra)
        self.confere(any("não deu para ligar" in e for e in fora.erros), "nó de material sem ligar passou sem ninguém ver")
        self.confere(f"{pacote.RAIZ}/materiais/{ucs_importar.PAI}" not in unreal.disco, "ficou meio material no projeto")
        unreal.defeitos.clear()
        self.confere(not self.importar([*amostra, "materiais"]).erros, "consertado o material, a importação não se recupera")

    def tudo(self, amostra):
        self.importacao()
        self.materiais()
        if not self.pedidos:
            self.cidade()
        self.comandos(amostra[0])
        self.defeitos(amostra)
        print(f"{self.feitas} conferências, {len(self.falhas)} falha(s)")
        return 1 if self.falhas else 0


def _srgb(v):
    return v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055


def _linear(texto):
    """`#RRGGBBAA` em números lineares; à parte de ucs_pacote.cor_linear, de propósito."""
    n = [int(texto[i:i + 2], 16) / 255.0 for i in range(1, len(texto), 2)]
    return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in n[:3]] + (n[3:] or [1.0])


def _perto(a, b):
    a = a if isinstance(a, list) else [a]
    a = a * len(b) if len(a) == 1 else a
    return len(a) >= len(b) and all(abs(x - y) < 1e-6 for x, y in zip(a, b))


def conta(instancia, amostra):
    """{propriedade: valor} que o material daria num ponto, seguindo as ligações dos nós."""
    valores, pai = {}, instancia
    while isinstance(pai, unreal.MaterialInstanceConstant):
        valores = {**pai._valores, **valores}
        pai = pai._pai

    def cor(v, saida):
        return v[:3] if saida == "" else [v["RGBA".index(saida)]]

    def ajustado(n, padrao):
        return valores.get(n.get_editor_property("parameter_name"), n.get_editor_property(padrao))

    def no(n, saida):
        entra = {k: no(*de) for k, de in n._entradas.items() if not isinstance(n, unreal.MaterialExpressionStaticSwitchParameter)}
        if isinstance(n, unreal.MaterialExpressionConstant):
            return [n.r]
        if isinstance(n, unreal.MaterialExpressionConstant3Vector):
            return [n.constant.r, n.constant.g, n.constant.b]
        if isinstance(n, unreal.MaterialExpressionVertexColor):
            return cor(amostra["vertice"], saida)
        if isinstance(n, unreal.MaterialExpressionTextureSampleParameter2D):
            t = ajustado(n, "texture")
            return cor(amostra["texturas"].get(t.get_path_name().partition(".")[0], [0.123] * 4), saida)
        if isinstance(n, unreal.MaterialExpressionScalarParameter):
            return [ajustado(n, "default_value")]
        if isinstance(n, unreal.MaterialExpressionVectorParameter):
            v = ajustado(n, "default_value")
            v = amostra["ator"] if n.get_editor_property("use_custom_primitive_data") and amostra["ator"] else [v.r, v.g, v.b, v.a]
            return cor(v, saida)
        if isinstance(n, unreal.MaterialExpressionStaticSwitchParameter):
            return no(*n._entradas["True" if ajustado(n, "default_value") else "False"])
        if isinstance(n, unreal.MaterialExpressionPower):
            return [v ** n.get_editor_property("const_exponent") for v in entra["Base"]]
        a, b = entra["A"], entra["B"]
        tamanho = max(len(a), len(b))
        a, b = (v * tamanho if len(v) == 1 else v for v in (a, b))
        if isinstance(n, unreal.MaterialExpressionMultiply):
            return [x * y for x, y in zip(a, b)]
        k = entra["Alpha"][0]
        return [x + (y - x) * k for x, y in zip(a, b)]
    return {nome: no(*de) for nome, de in pai._saidas.items()}


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    ensaio = Ensaio(sys.argv[1], sys.argv[2:])
    sys.exit(ensaio.tudo(["calibracao", "viatura", "banca_jornal", "manequim", "andar"]))
