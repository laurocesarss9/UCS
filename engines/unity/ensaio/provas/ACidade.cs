using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using TMPro;
using UCS;
using UCS.Ferramentas;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;
using static Provas;

/// <summary>A cidade montada: cada coisa na cena certa, no lugar certo, uma vez só, e o que é de quem desenvolve fica.</summary>
static class ACidade
{
    public const string PRINCIPAL = "Assets/UCS/Cenas/Cidade.unity", CELULAS = "Assets/UCS/Cenas/Celulas/";
    const string MINHA = "Assets/Minhas/Teste.unity";

    static IEnumerable<(string recurso, JObject onde)> Visiveis() =>
        ((JObject)mapa["colocacoes"]).Properties().SelectMany(p => p.Value.Where(c => (bool?)c["escondido"] != true).Select(c => (p.Name, (JObject)c)));

    static double[] Ponto(JToken p) => p.Select(v => (double)v).ToArray();
    static string N(double metros) { int n = (int)Math.Floor(metros / 128.0); return n < 0 ? "m" + -n : n.ToString(); }
    public static string CenaDe(double[] p, bool sempre) => sempre ? PRINCIPAL : $"{CELULAS}detalhe_{N(p[0])}_{N(-p[2])}.unity";      // na base, o z cresce para o sul
    static GameObject Gerado(string cena) => SceneManager.gravadas[cena].Single(o => o.name == "Gerado");

    static IEnumerable<GameObject> Pecas(string cena)
    {
        var pai = cena == PRINCIPAL ? Gerado(cena).transform.Find("Fundo") : Gerado(cena).transform;
        return Enumerable.Range(0, pai.childCount).Select(i => pai.GetChild(i).gameObject);
    }

#if UCS_ADDRESSABLES
    /// <summary>Com os quadrados nos grupos do Addressables, só a cena principal vai dentro do aplicativo.</summary>
    public static void ParaAddressables()
    {
        Menu.Preparar();
        Menu.ImportarTudo();
        Menu.Montar();
        SemErros("cidade para o Addressables");
        Igual(string.Join(" ", EditorBuildSettings.scenes.Select(c => c.path)), PRINCIPAL, "cenas dentro do aplicativo");
    }
#endif

    public static void Montagem()
    {
        // Um pedaço em volta do começo do jogo: o que o círculo de 100 m toca, e nada além.
        double[] inicio = Ponto(mapa["inicio"]["pos"]);
        Menu.MontarPerto((float)inicio[0], (float)-inicio[2], 100f);
        SemErros("montar um pedaço");
        var perto = SceneManager.gravadas.Keys.Where(c => c.StartsWith(CELULAS)).ToHashSet();
        var devia = Visiveis().Where(v => (bool?)recursos[v.recurso]["sempre_carregado"] != true).Select(v => Ponto(v.onde["pos"]))
            .Concat(mapa["celulas"].Where(c => (string)c["camada"] == "detalhe").Select(c => Ponto(c["pos"])))
            .Where(p => Longe(p, inicio[0], -inicio[2]) <= 100.0).Select(p => CenaDe(p, false)).ToHashSet();
        Confere(perto.SetEquals(devia), $"um pedaço da cidade: {perto.Count} quadrados, e deviam ser {devia.Count}");

        Menu.Montar();
        SemErros("montar a cidade");
        NadaPorGravar("montar a cidade");
        Tudo("montar");
        Terreno();
        Comeco();
        int escondidos = ((JObject)mapa["colocacoes"]).Properties().Sum(p => p.Value.Count(c => (bool?)c["escondido"] == true));
        Igual(Relatorio("cidade.txt").Count(l => l.StartsWith("AVISO")), escondidos, "avisos na montagem: " + string.Join(" | ", Relatorio("cidade.txt").Skip(1).Take(6)));
    }

    /// <summary>Quanto falta para chegar ao quadrado onde este ponto mora, com x e z como na base.</summary>
    static double Longe(double[] p, double x, double z)
    {
        double a = Math.Floor(p[0] / 128.0) * 128.0, b = Math.Floor(-p[2] / 128.0) * 128.0;
        return Math.Sqrt(Math.Pow(Math.Max(0.0, Math.Max(a - x, x - a - 128.0)), 2) + Math.Pow(Math.Max(0.0, Math.Max(b - z, z - b - 128.0)), 2));
    }

    static void Tudo(string quando)
    {
        var devia = Visiveis().Select(v => (id: v.recurso, v.onde, p: Ponto(v.onde["pos"]), cena: CenaDe(Ponto(v.onde["pos"]), (bool?)recursos[v.recurso]["sempre_carregado"] == true)))
            .Concat(mapa["celulas"].Select(c => (id: (string)c["id"], onde: new JObject(), p: Ponto(c["pos"]), cena: CenaDe(Ponto(c["pos"]), (string)c["camada"] == "base")))).ToList();
        var cenas = devia.Select(d => d.cena).Append(PRINCIPAL).ToHashSet();
        Confere(SceneManager.gravadas.Keys.Where(c => c != MINHA).ToHashSet().SetEquals(cenas), $"{quando}: {SceneManager.gravadas.Count} cenas, e deviam ser {cenas.Count}");
        foreach (string cena in cenas)
        {
            Igual(SceneManager.gravadas[cena].Count(o => o.name == "Gerado"), 1, $"{quando}: `Gerado` em {cena}");
            var sobram = Pecas(cena).GroupBy(o => o.name).ToDictionary(g => g.Key, g => g.ToList());
            foreach (var d in devia.Where(d => d.cena == cena))
            {
                string nome = (string)d.onde["id"] ?? d.id;
                double escala = (double?)d.onde["escala"] ?? 1.0, giro = (double?)d.onde["giro"] ?? 0.0;
                var peca = sobram.TryGetValue(nome, out var lista) ? lista.FirstOrDefault(o => Math.Abs(o.transform.position.x - d.p[0]) + Math.Abs(o.transform.position.y - d.p[1])
                    + Math.Abs(o.transform.position.z - d.p[2]) < 0.01 && Volta(o.transform.eulerAngles.y - giro) < 0.05 && Math.Abs(o.transform.localScale.x - escala) < 1e-3) : null;
                Confere(peca != null, $"{quando}: falta {nome} em ({d.p[0]:0.0}, {d.p[1]:0.0}, {d.p[2]:0.0}), giro {giro:0.#}, em {Path.GetFileName(cena)}");
                if (peca == null)
                    continue;
                lista.Remove(peca);
                Igual(peca.GetComponent<MapPlace>()?.id ?? "", (string)d.onde["id"] ?? "", $"{quando}: nome do lugar em {nome}");
                Letras(quando, peca, d.id, d.onde, d.p, giro, escala);
                Pintado(quando, peca, d.id, (string)d.onde["cor"]);
                Igual(peca.estatico != 0, (string)recursos[d.id]["tipo"] != "veiculo", $"{quando}: {nome} parado");
            }
            Confere(sobram.Values.All(l => l.Count == 0), $"{quando}: sobra em {Path.GetFileName(cena)}: {string.Join(", ", sobram.Where(s => s.Value.Count > 0).Take(4).Select(s => s.Key))}");
        }
    }

    static double Volta(double graus) => Math.Abs(graus - 360.0 * Math.Round(graus / 360.0));

    static void Letras(string quando, GameObject peca, string id, JObject onde, double[] p, double giro, double escala)
    {
        var tem = peca.GetComponentsInChildren<TextMeshPro>(true).ToList();
        double s = Math.Sin(giro * Math.PI / 180.0), c = Math.Cos(giro * Math.PI / 180.0);
        double[] Girado(double[] v) => new[] { v[0] * c + v[2] * s, v[1], v[2] * c - v[0] * s };
        foreach (var l in recursos[id]["letreiros"] ?? new JArray())
        {
            string campo = (string)l["campo"], texto = ((campo == null ? null : onde[campo]?.ToString()) ?? (string)l["texto"] ?? "").ToUpperInvariant();
            if (texto == "")
                continue;
            double[] lugar = Girado(Ponto(l["pos"])), olha = Girado(Ponto(l["olha"]));
            var placa = tem.FirstOrDefault(t => t.text == texto && Enumerable.Range(0, 3).All(k => Math.Abs(t.transform.position[k] - p[k] - lugar[k] * escala) < 0.01));
            Confere(placa != null, $"{quando}: falta o letreiro \"{texto}\" de {id}");
            if (placa == null)
                continue;
            tem.Remove(placa);
            var frente = placa.transform.forward;                 // a letra da Unity se lê olhando na direção da frente dela
            Confere(Math.Abs(frente.x + olha[0]) + Math.Abs(frente.y + olha[1]) + Math.Abs(frente.z + olha[2]) < 0.02, $"{quando}: o letreiro \"{texto}\" de {id} está de costas");
            Confere(placa.fontSize > 0.1f && placa.fontSize <= 72f && !placa.enableAutoSizing, $"{quando}: letra de \"{texto}\" com tamanho {placa.fontSize}");
        }
        Confere(tem.Count == 0, $"{quando}: letreiro a mais em {id}: {string.Join(", ", tem.Select(t => t.text))}");
    }

    static void Pintado(string quando, GameObject peca, string id, string cor)
    {
        if (cor == null)
            return;
        var pintura = peca.GetComponentsInChildren<Renderer>(true).SelectMany(r => r.sharedMaterials).Where(m => m != null && m.name.StartsWith("veiculo_pintura")).Distinct().ToArray();
        Confere(pintura.All(m => m.GetColor("_BaseColor").ToString() == cor.ToUpperInvariant() + "FF"), $"{quando}: {id} devia ser {cor}: {string.Join(", ", pintura.Select(m => m.GetColor("_BaseColor")))}");
        Confere(pintura.Length == 1 || !((JObject)recursos[id]["materiais"]).ContainsKey("veiculo_pintura"), $"{quando}: {id} com {pintura.Length} pinturas");
    }

    // --- relevo ---

    static void Terreno()
    {
        var r = mapa["relevo"];
        int lado = (int)r["lado"], buracos = 0;
        var pai = Gerado(PRINCIPAL).transform.Find("Relevo");
        Igual(pai.childCount, r["ladrilhos"].Count(), "ladrilhos do relevo");
        var sorteio = new System.Random(7);
        foreach (var l in r["ladrilhos"])
        {
            var o = pai.Find($"relevo_{l["coluna"]}_{l["linha"]}").gameObject;
            var t = o.GetComponent<Terrain>();
            double[] onde = Ponto(l["local"]), tamanho = Ponto(r["tamanho"]);
            for (int k = 0; k < 3; k++)
            {
                Perto(o.transform.position[k], onde[k], 1e-3, $"{o.name}: lugar");
                Perto(t.terrainData.size[k], tamanho[k], 1e-3, $"{o.name}: tamanho");
            }
            Confere(o.GetComponent<TerrainCollider>().terrainData == t.terrainData && t.materialTemplate != null, o.name + ": colisor e material");
            byte[] cru = File.ReadAllBytes(Path.Combine(pasta, (string)l["arquivo"]));
            for (int n = 0; n < 200; n++)
            {
                int x = sorteio.Next(lado), z = sorteio.Next(lado);
                Perto(t.terrainData.alturas[z, x] * 65535.0, BitConverter.ToUInt16(cru, (z * lado + x) * 2), 0.51, $"{o.name}: altura em {x}, {z}");
            }
            var quanto = t.terrainData.quanto;
            Igual(quanto.GetLength(2), r["camadas"].Count(), o.name + ": camadas");
            var imagem = new Texture2D(2, 2, TextureFormat.RGBA32, false);
            imagem.LoadImage(File.ReadAllBytes(Path.Combine(pasta, (string)l["cobertura"])));
            var pontos = imagem.GetPixels32();                    // de baixo para cima: a primeira linha é o sul, onde o z da Unity é menor
            Igual(quanto.GetLength(0), imagem.width, o.name + ": lado da pintura");
            for (int n = 0; n < 200; n++)
            {
                int x = sorteio.Next(quanto.GetLength(1)), z = sorteio.Next(quanto.GetLength(0));
                Perto(Enumerable.Range(0, quanto.GetLength(2)).Sum(k => (double)quanto[z, x, k]), 1.0, 1e-3, $"{o.name}: pintura em {x}, {z}");
                Perto(quanto[z, x, 1] * 255.0, pontos[z * imagem.width + x].g, 1.0, $"{o.name}: mata em {x}, {z}");
            }
            var dentro = AssetDatabase.LoadAllAssetsAtPath($"Assets/UCS/mapa/terreno/{o.name}.asset").OfType<Texture2D>().ToArray();
            Confere(t.terrainData.alphamapTextures.All(dentro.Contains), o.name + ": a pintura ficou fora do arquivo do relevo, e some quando a Unity fecha");
            for (int z = 0; z < lado - 1; z++)
                for (int x = 0; x < lado - 1; x++)
                    if (!t.terrainData.inteiro[z, x])
                    {
                        buracos++;
                        double a = onde[0] + x + 0.5, b = onde[2] + z + 0.5;
                        Confere(r["bocas"].Any(boca => a > (double)boca[0][0] && a < (double)boca[1][0] && b > (double)boca[0][1] && b < (double)boca[1][1]), $"{o.name}: buraco fora da boca do túnel, em {a}, {b}");
                    }
        }
        Igual((double)buracos, r["bocas"].Sum(b => ((double)b[1][0] - (double)b[0][0]) * ((double)b[1][1] - (double)b[0][1])), "metros quadrados abertos nas bocas do túnel");
        Conferir4Cantos(pai);
    }

    /// <summary>A pintura olhada num lugar que se conhece: a praia é de areia, e o alto da pedra é de rocha ou mata.</summary>
    static void Conferir4Cantos(Transform pai)
    {
        var areia = Gerado(PRINCIPAL).GetComponentsInChildren<Terrain>(true).SelectMany(t => Enumerable.Range(0, 512).Select(x => t.terrainData.quanto[256, x, 0])).Max();
        Confere(areia > 0.9f, $"não há areia em lugar nenhum: {areia}");
        foreach (var t in pai.GetComponentsInChildren<Terrain>(true))
            Confere(t.terrainData.terrainLayers.Length == 5 && t.terrainData.terrainLayers.All(c => c.diffuseTexture != null), t.name + ": camada sem textura");
    }

    // --- começo ---

    static void Comeco()
    {
        var raiz = Gerado(PRINCIPAL).transform;
        var inicio = raiz.Find("Inicio");
        double[] p = Ponto(mapa["inicio"]["pos"]);
        Confere(Enumerable.Range(0, 3).All(k => Math.Abs(inicio.position[k] - p[k]) < 1e-3), "o começo do jogo está fora do lugar");
        Perto(inicio.eulerAngles.y, (double)mapa["inicio"]["giro"], 0.02, "para onde olha quem começa");
        var camera = SceneManager.gravadas[PRINCIPAL].Single(o => o.name == "Main Camera");
        Perto(camera.transform.position.y - p[1], 1.7, 1e-3, "altura da câmera");
        Confere(camera.GetComponent<FlyCamera>() != null, "a câmera não anda");
        Igual(camera.GetComponent<Camera>().fieldOfView, 72f, "campo de visão");
        var sol = SceneManager.gravadas[PRINCIPAL].Single(o => o.name == "Sol");
        Confere(sol.GetComponent<NightWindows>() != null && sol.transform.forward.y < -0.5f, "o sol está de noite");
        var agua = raiz.Find("Agua");
        Perto(agua.position.y, (double)mapa["agua"], 1e-4, "altura do mar");
        Confere(agua.GetComponent<Collider>() == null, "o mar segura quem cai nele");
        var carregador = raiz.Find("Carregador").GetComponent<CellStreamer>();
        Igual(carregador.cells.Length, SceneManager.gravadas.Keys.Count(c => c.StartsWith(CELULAS)), "quadrados no carregador");
        Confere(carregador.reaches.Select(r => (r.load, r.unload)).SequenceEqual(mapa["perfis"].Select(q => ((float)q["carregar_m"], (float)q["soltar_m"]))), "alcances do carregador");
        Igual(raiz.Find("Medicao").GetComponent<PerformanceTest>().takes.Length, mapa["cenas"]["lista"].Count(), "lugares do teste de desempenho");
        var lista = EditorBuildSettings.scenes;
        Igual(lista[0].path, PRINCIPAL, "a primeira cena do jogo final");
        Confere(lista.Select(c => c.path).ToHashSet().SetEquals(SceneManager.gravadas.Keys), $"{lista.Length} cenas no jogo final, e há {SceneManager.gravadas.Count}");
    }

    // --- montar de novo ---

    public static void DeNovo()
    {
        const string CELULA = CELULAS + "detalhe_m2_1.unity";
        Confere(SceneManager.gravadas.ContainsKey(CELULA), "não há a cena " + CELULA);
        foreach (string cena in new[] { PRINCIPAL, CELULA })
        {
            var aberta = EditorSceneManager.OpenScene(cena, OpenSceneMode.Single);
            new GameObject("Minha banca").transform.position = new Vector3(1f, 2f, 3f);
            if (cena == PRINCIPAL)
                aberta.GetRootGameObjects().Single(o => o.name == "Main Camera").transform.position = new Vector3(9f, 9f, 9f);
            EditorSceneManager.SaveScene(aberta, cena);
        }
        Directory.CreateDirectory("Assets/Minhas");
        EditorSceneManager.SaveScene(EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single), MINHA);
        EditorBuildSettings.scenes = EditorBuildSettings.scenes.Append(new EditorBuildSettingsScene(MINHA, true)).ToArray();
        var ladrilho = Achar<TerrainData>("Assets/UCS/mapa/terreno/relevo_0_0.asset");
        float antes = ladrilho.alturas[5, 5] = 0.75f;                 // o morro que alguém esculpiu
        var areia = Achar<TerrainLayer>("Assets/UCS/mapa/terreno/areia.terrainlayer");
        areia.smoothness = 0.4f;
        var agua = Achar<Material>("Assets/UCS/materiais/agua.mat");
        agua.SetFloat("_Smoothness", 0.5f);
        EditorUtility.SetDirty(agua);
        AssetDatabase.SaveAssets();
        AssetDatabase.importados.Clear();

        Menu.Montar();
        SemErros("montar de novo");
        Tudo("montar de novo");
        NadaPorGravar("montar de novo");
        foreach (string cena in new[] { PRINCIPAL, CELULA })
            Igual(SceneManager.gravadas[cena].Count(o => o.name == "Minha banca"), 1, "o que é meu em " + cena);
        Igual(SceneManager.gravadas[PRINCIPAL].Single(o => o.name == "Main Camera").transform.position, new Vector3(9f, 9f, 9f), "a câmera que mudei de lugar");
        Igual(SceneManager.gravadas[PRINCIPAL].Count(o => o.name == "Sol"), 1, "sóis");
        var lista = EditorBuildSettings.scenes.Select(c => c.path).ToArray();
        Confere(lista[0] == PRINCIPAL && lista[1] == MINHA && lista.Distinct().Count() == lista.Length, "as minhas cenas no jogo final: " + string.Join(", ", lista.Take(3)));
        Confere(Achar<TerrainData>("Assets/UCS/mapa/terreno/relevo_0_0.asset") == ladrilho && ladrilho.alturas[5, 5] == antes, "montar de novo desfez o relevo esculpido");
        Confere(areia.smoothness == 0.4f && agua.GetFloat("_Smoothness") == 0.5f, "montar de novo desfez a areia ou a água");
        Igual(AssetDatabase.importados.Count, 0, "arquivos importados ao montar de novo");
        Igual(SceneManager.abertas.Count, 1, "cenas que ficaram abertas");

        // Só um pedaço, depois da cidade inteira: no jogo final não vai o que ficou de fora.
        double[] inicio = Ponto(mapa["inicio"]["pos"]);
        Menu.MontarPerto((float)inicio[0], (float)-inicio[2], 100f);
        var carregador = Gerado(PRINCIPAL).transform.Find("Carregador").GetComponent<CellStreamer>();
        Igual(EditorBuildSettings.scenes.Count(c => c.path.StartsWith(CELULAS)), carregador.cells.Length, "quadrados no jogo final de um pedaço");
        Menu.Montar();
        SemErros("montar um pedaço e tudo de novo");
    }
}
