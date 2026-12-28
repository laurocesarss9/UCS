using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using UCS.Ferramentas;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using static Provas;

/// <summary>Preparar o projeto e importar, o que se faz no menu UCS.</summary>
static class NoEditor
{
    // --- preparar ---

    static UniversalRenderPipelineAsset Ajuste(string id) => Achar<UniversalRenderPipelineAsset>($"Assets/UCS/Qualidade/URP_{id}.asset");

    public static void Preparo()
    {
        Menu.Preparar();
        SemErros("preparar");
        NadaPorGravar("preparar");
        var perfis = (JArray)mapa["perfis"];
        Confere(QualitySettings.names.SequenceEqual(perfis.Select(p => (string)p["nome"])), "níveis de qualidade: " + string.Join(", ", QualitySettings.names));
        for (int i = 0; i < perfis.Count; i++)
        {
            string id = (string)perfis[i]["id"];
            var a = Ajuste(id);
            Confere(a != null, $"falta o ajuste da URP do perfil {id}");
            if (a == null)
                continue;
            Perto(a.renderScale, (double)perfis[i]["escala"], 1e-4, id + ": escala da imagem");
            Perto(a.shadowDistance, (double)perfis[i]["sombra_m"], 1e-3, id + ": alcance da sombra");
            Igual(a.msaaSampleCount, (int)Math.Pow(2, (int)perfis[i]["msaa"]), id + ": MSAA");
            Igual(a.mainLightShadowmapResolution, (int)perfis[i]["sombra_px"], id + ": sombra");
            Igual(a.shadowCascadeCount, (int)perfis[i]["cascatas"], id + ": cascatas");
            Igual(a.m_SoftShadowsSupported, i > 0, id + ": sombra macia");
            var desenho = (UniversalRendererData)a.desenho;
            Igual(desenho.renderingMode, i == 0 ? RenderingMode.Forward : RenderingMode.ForwardPlus, id + ": modo de desenho");
            Confere(desenho.postProcessData != null, id + ": o Renderer está sem os dados de pós-processamento, e a tela sairia preta");
            var nivel = Folha.Qualidade.conteudo.campos["m_QualitySettings"].itens[i].campos;
            Confere(ReferenceEquals(nivel["customRenderPipeline"].valor, a), id + ": o nível de qualidade não usa o ajuste dele");
            Perto((float)nivel["lodBias"].valor, (double)perfis[i]["detalhe"], 1e-4, id + ": lodBias");
            Igual((int)nivel["maximumLODLevel"].valor, 0, id + ": maximumLODLevel");
            Igual(nivel["excludedTargetPlatforms"].itens.Count, 0, id + ": plataformas de fora");
        }
        Igual(ResourceReloader.chamadas, 4, "Renderers com os sombreadores da URP preenchidos");
        Igual(QualitySettings.GetQualityLevel(), 2, "nível no editor");
        Confere(GraphicsSettings.defaultRenderPipeline == Ajuste("alto"), "o ajuste padrão da URP não é o do perfil alto");
        var fabrica = Folha.Qualidade.conteudo.campos["m_PerPlatformDefaultQuality"].itens.ToDictionary(n => (string)n.campos["first"].valor, n => (int)n.campos["second"].valor);
        Igual(string.Join(" ", fabrica.OrderBy(f => f.Key, StringComparer.Ordinal).Select(f => f.Key + f.Value)), "Android0 Standalone2 iPhone0", "nível de fábrica por aparelho");
        Igual(PlayerSettings.colorSpace, ColorSpace.Linear, "espaço de cor");
        Confere(PlayerSettings.enableFrameTimingStats && PlayerSettings.bakeCollisionMeshes, "tempo da placa e colisão pronta ligados");
        Igual(PlayerSettings.Android.targetArchitectures, AndroidArchitecture.ARM64, "arquitetura do Android");
        Igual((int)PlayerSettings.Android.targetSdkVersion, 36, "API do Android");
        Igual(PlayerSettings.porAparelho["Android apis"], "Vulkan OpenGLES3", "APIs gráficas do Android");
        Igual(PlayerSettings.porAparelho["Android backend"], ScriptingImplementation.IL2CPP, "IL2CPP");
        Confere(PlayerSettings.allowedAutorotateToLandscapeLeft && !PlayerSettings.allowedAutorotateToPortrait, "o jogo só deita, não fica em pé");
        Igual((int)Folha.Jogo.conteudo.campos["activeInputHandler"].valor, 1, "Input System");
        Confere(Resources.Load<UnityEngine.Object>("TMP Settings") != null, "os recursos do TextMeshPro entraram");

        // De novo: não cria outro, e o que foi mudado à mão fica.
        var medio = Ajuste("medio");
        medio.renderScale = 0.9f;
        QualitySettings.vSyncCount = 0;
        Menu.Preparar();
        SemErros("preparar de novo");
        Confere(Ajuste("medio") == medio && medio.renderScale == 0.9f, "preparar de novo desfez o que foi mudado à mão");
        Confere(Relatorio("preparo.txt")[0].StartsWith("0 prontos"), "preparar de novo refez: " + Relatorio("preparo.txt")[0]);
        medio.renderScale = 0.85f;
    }

    // --- importar ---

    public static void Importacao()
    {
        Menu.ImportarCalibracao();
        SemErros("calibração");
        Confere(Modelo("calibracao") != null && Modelo("viatura") == null, "a calibração tem de entrar sozinha");
        AssetDatabase.importados.Clear();
        Menu.ImportarTudo();
        SemErros("importar tudo");
        NadaPorGravar("importar tudo");
        var linhas = Relatorio("importacao.txt");
        Igual(linhas.Length, 1, "avisos na importação de tudo: " + string.Join(" | ", linhas.Skip(1).Take(5)));
        var vezes = AssetDatabase.importados.GroupBy(o => o).ToDictionary(g => g.Key, g => g.Count());
        Confere(vezes.Values.All(v => v <= 2), "importado mais de duas vezes: " + string.Join(", ", vezes.Where(v => v.Value > 2).Take(4).Select(v => v.Key)));
        AssetDatabase.importados.Clear();
        AssetDatabase.Refresh();
        Igual(AssetDatabase.importados.Count, 0, "arquivos que a Unity importaria outra vez ao atualizar");
        foreach (string id in recursos.Keys)
            Confere(AssetImporter.GetAtPath("Assets/UCS/" + (string)recursos[id]["arquivos"][0]["arquivo"])?.userData.StartsWith("ucs:") == true, id + " ficou sem a marca");
        Materiais();
        Texturas();
        Sons();
        Niveis();
        Colisores();
        Gente();
        Movimentos();
    }

    static void Materiais()
    {
        var campos = new Dictionary<string, (string campo, string chave)>
        {
            ["cor"] = ("_BaseMap", "_BASEMAP"), ["acabamento"] = ("_MetallicGlossMap", "_METALLICSPECGLOSSMAP"), ["mascara"] = ("_TintMask", "_TINT_MASK"), ["luz"] = ("_NightMap", "_NIGHT_MAP"),
        };
        var usados = recursos.Values.SelectMany(r => ((JObject)r["materiais"]).Properties().Select(p => (string)p.Value)).ToHashSet();
        var tem = Directory.GetFiles("Assets/UCS/materiais", "*.mat").Select(Path.GetFileNameWithoutExtension).ToHashSet();
        Confere(tem.SetEquals(usados), "materiais a mais ou a menos: " + string.Join(", ", tem.Except(usados).Concat(usados.Except(tem)).Take(6)));
        foreach (var par in ((JObject)pacote["materiais"]).Properties().Where(p => usados.Contains(p.Name)).Select(p => (Key: p.Name, p.Value)))
        {
            var m = Achar<Material>($"Assets/UCS/materiais/{par.Key}.mat");
            Confere(m != null, $"falta o material {par.Key}");
            if (m == null)
                continue;
            Igual(m.shader.name, "UCS/Surface", par.Key + ": sombreador");
            Igual(m.GetColor("_BaseColor").ToString(), ((string)par.Value["cor"]).ToUpperInvariant(), par.Key + ": cor");
            foreach (var (tipo, (campo, chave)) in campos)
            {
                string nome = (string)par.Value["texturas"][tipo];
                Igual(m.GetTexture(campo)?.name, nome == null ? null : Path.GetFileNameWithoutExtension(Arquivo(nome)), $"{par.Key}: textura de {tipo}");
                Igual(m.IsKeywordEnabled(chave), nome != null, $"{par.Key}: chave {chave}");
            }
            bool vidro = (bool)par.Value["transparente"];
            Igual(m.IsKeywordEnabled("_VERTEX_COLOR"), (bool)par.Value["cor_do_vertice"], par.Key + ": cor do vértice");
            Igual((int)m.GetFloat("_Cull"), (bool)par.Value["dois_lados"] ? 0 : 2, par.Key + ": lados");
            Igual(m.renderQueue, vidro ? 3000 : 2000, par.Key + ": fila");
            Igual((int)m.GetFloat("_ZWrite"), vidro ? 0 : 1, par.Key + ": profundidade");
            Igual(m.passesDesligados.Contains("ShadowCaster"), vidro, par.Key + ": vidro não faz sombra");
            double liso = par.Value["texturas"]["acabamento"] != null ? 1.0 : 1.0 - (double)par.Value["aspereza"];
            Perto(m.GetFloat("_Smoothness"), liso, 1e-4, par.Key + ": lisura");
            Perto(m.GetFloat("_Metallic"), (double)par.Value["metal"], 1e-4, par.Key + ": metal");
            Confere(m.enableInstancing, par.Key + ": instâncias desligadas");
        }
    }

    static string Arquivo(string textura) => (string)pacote["texturas"].First(t => (string)t["nome"] == textura)["arquivo"];

    static void Texturas()
    {
        var semFiltro = pacote["materiais"].Values().Where(m => (bool)m["sem_filtro"]).SelectMany(m => ((JObject)m["texturas"]).Properties().Select(p => (string)p.Value)).ToHashSet();
        foreach (var t in pacote["texturas"])
        {
            string nome = (string)t["nome"];
            var i = (TextureImporter)AssetImporter.GetAtPath("Assets/UCS/" + (string)t["arquivo"]);
            Confere(i != null, "falta a textura " + nome);
            if (i == null)
                continue;
            bool paleta = semFiltro.Contains(nome);
            Igual(i.sRGBTexture, (bool)t["srgb"], nome + ": sRGB");
            Igual(i.wrapMode, (bool)t["repete"] ? TextureWrapMode.Repeat : TextureWrapMode.Clamp, nome + ": repetição");
            Igual(i.filterMode, paleta ? FilterMode.Point : FilterMode.Bilinear, nome + ": filtro");
            Igual(i.mipmapEnabled, !paleta, nome + ": reduções");
            Confere(!i.isReadable && i.aparelhos["Android"].overridden, nome + ": ajuste do Android");
            Igual(i.aparelhos["Android"].format == TextureImporterFormat.RGBA32, paleta, nome + ": formato no Android");
        }
    }

    static void Sons()
    {
        foreach (var s in pacote["audio"])
        {
            var i = (AudioImporter)AssetImporter.GetAtPath("Assets/UCS/" + (string)s["arquivo"]);
            Confere(i != null, "falta o som " + s["id"]);
            if (i == null)
                continue;
            bool longo = (string)s["uso"] == "musica" || (string)s["uso"] == "ambiente";
            Igual(i.defaultSampleSettings.loadType == AudioClipLoadType.Streaming, longo, s["id"] + ": toca do disco");
            Igual(i.forceToMono, (string)s["uso"] == "mundo", s["id"] + ": um canal");
        }
    }

    /// <summary>Volta da altura na tela para metros e compara com as distâncias da base.</summary>
    static void Niveis()
    {
        foreach (var r in recursos.Values.Where(r => (int)r["niveis"] > 1))
        {
            string id = (string)r["id"];
            var grupo = Modelo(id).GetComponent<LODGroup>();
            Confere(grupo != null, id + " não tem LODGroup");
            if (grupo == null)
                continue;
            var caixa = r["arquivos"][0]["caixa"];
            double maior = Enumerable.Range(0, 3).Max(k => (double)caixa["max"][k] - (double)caixa["min"][k]);
            Confere(grupo.size > maior - 0.01 && grupo.size < maior * 1.01, $"{id}: tamanho medido: {grupo.size:0.000}, e devia ser {maior:0.000}");      // os níveis de longe passam um pouco
            string categoria = (string)r["categoria"];
            double[] metros = categoria == "veiculos" ? new[] { 10.0, 26.0, 85.0, 320.0 } : categoria == "personagens" ? new[] { 44.0, 160.0 } : new[] { 60.0, 0.0 };
            double porte = categoria != "veiculos" ? 1.0 : maior < 2.6 ? 0.75 : Math.Clamp(maior / 4.8, 1.0, 1.7);
            var alturas = grupo.GetLODs().Select(n => (double)n.screenRelativeTransitionHeight).ToArray();
            Igual(alturas.Length, metros.Length, id + ": níveis");
            for (int n = 0; n < Math.Min(alturas.Length, metros.Length); n++)
            {
                double certo = metros[n] == 0.0 ? 0.0 : maior / (2.0 * metros[n] * porte * Math.Tan(36.0 * Math.PI / 180.0));
                Perto(alturas[n], Math.Min(certo, 0.99), Math.Max(0.002, certo * 0.02), $"{id}: altura do nível {n}");
            }
        }
        Igual(recursos.Keys.Count(id => Modelo(id).GetComponent<LODGroup>() != null), recursos.Values.Count(r => (int)r["niveis"] > 1), "modelos com LODGroup");
    }

    static void Colisores()
    {
        foreach (string id in recursos.Keys.Where(id => (string)recursos[id]["tipo"] != "movimento"))
        {
            var colisores = Modelo(id).GetComponentsInChildren<MeshCollider>(true);
            Igual(colisores.Length, (int)recursos[id]["colisao"], id + ": colisores");
            Confere(colisores.All(c => c.convex != c.name.Contains("_col_malha_")), id + ": o que é de malha não é convexo, e o resto é");
            Confere(colisores.All(c => c.GetComponent<Renderer>() == null && c.GetComponent<MeshFilter>() == null), id + ": colisão que aparece na tela");
            Confere(colisores.Where(c => c.convex).All(c => c.sharedMesh.GetIndexCount(0) / 3 <= 255), id + ": colisão convexa com mais de 255 faces, que a Unity simplifica");
            var importador = (ModelImporter)AssetImporter.GetAtPath(AssetDatabase.GetAssetPath(Modelo(id)));
            Confere(!importador.isReadable, id + ": malha legível gasta o dobro");
            Confere(!importador.bakeAxisConversion, id + ": o arquivo já vem virado para a Unity, e ela viraria outra vez");
        }
    }

    static void Gente()
    {
        foreach (string id in Da("personagens"))
        {
            var avatar = AssetDatabase.LoadAllAssetsAtPath("Assets/UCS/" + (string)recursos[id]["arquivos"][0]["arquivo"]).OfType<Avatar>().SingleOrDefault();
            Confere(avatar != null && avatar.isValid && avatar.isHuman, id + ": sem avatar Humanoid");
            Igual(Modelo(id).GetComponentsInChildren<SkinnedMeshRenderer>(true).All(p => p.bones.Length == 30), true, id + ": 30 ossos");
        }
    }

    static void Movimentos()
    {
        foreach (string id in Da("animacoes"))
        {
            var clipes = AssetDatabase.LoadAllAssetsAtPath($"Assets/UCS/animacoes/{id}.fbx").OfType<AnimationClip>().Where(c => !c.name.StartsWith("__")).ToArray();
            Igual(clipes.Length, 1, id + ": movimentos");
            Igual(clipes[0].isLooping, (bool)recursos[id]["ciclo"], id + ": repete");
            Perto(clipes[0].length, (double)recursos[id]["segundos"], 0.02, id + ": duração");
        }
    }

    // --- importar de novo ---

    public static void DeNovo()
    {
        int tudo = recursos.Count + pacote["texturas"].Count() + pacote["audio"].Count();
        AssetDatabase.importados.Clear();
        Menu.ImportarTudo();
        SemErros("importar de novo");
        Igual(AssetDatabase.importados.Count, 0, "importados de novo sem precisar");
        Confere(Relatorio("importacao.txt")[0].StartsWith($"0 prontos e conferidos, {tudo} já estavam em dia"), "importar de novo: " + Relatorio("importacao.txt")[0]);

        // O pacote mudou só num arquivo.
        const string BANCA = "Assets/UCS/objetos_urbanos/banca_jornal.fbx";
        Importador.Marcar(BANCA, "ucs:de outro dia");
        Menu.ImportarTudo();
        Confere(Relatorio("importacao.txt")[0].StartsWith($"1 prontos e conferidos, {tudo - 1} já"), "um arquivo novo no pacote: " + Relatorio("importacao.txt")[0]);
        Confere(AssetDatabase.importados.Distinct().SequenceEqual(new[] { BANCA }), "importou mais que o arquivo novo: " + string.Join(", ", AssetDatabase.importados.Distinct().Take(4)));

        // A Unity caiu depois de importar e antes de conferir.
        Directory.CreateDirectory("Library/UCS");
        File.WriteAllLines("Library/UCS/por_conferir.txt", new[] { BANCA });
        Menu.ImportarTudo();
        Confere(Relatorio("importacao.txt")[0].StartsWith("1 prontos"), "o que ficou por conferir não entrou de novo: " + Relatorio("importacao.txt")[0]);
        Confere(!File.Exists("Library/UCS/por_conferir.txt"), "a lista do que falta conferir ficou para trás");
        NadaPorGravar("importar de novo");

        // Trocar um material à mão no Inspector: a chave acompanha a textura.
        var parede = Achar<Material>("Assets/UCS/materiais/veiculo_opaco_veiculos.mat");
        parede.SetTexture("_BumpMap", new Texture2D(4, 4, TextureFormat.RGBA32, false));
        new Superficie().ValidateMaterial(parede);
        Confere(parede.IsKeywordEnabled("_NORMALMAP"), "pôr um mapa de relevo à mão não liga a chave dele");
        Menu.Importar("materiais");
        Confere(!parede.IsKeywordEnabled("_NORMALMAP") && parede.GetTexture("_BumpMap") == null, "importar os materiais não os deixa como no pacote");
        NadaPorGravar("importar os materiais");
    }

    // --- estragar uma coisa por vez ---

    static readonly (string defeito, string pedido, string texto)[] DEFEITOS =
    {
        ("escala", "viatura", "mede de"), ("espelho", "calibracao", "mede de"), ("nivel", "conteiner", "nível"), ("colisao", "viatura", "colisor"), ("triangulos", "viatura", "triângulos"),
        ("material", "viatura", "material que não é do pacote"), ("textura", "viatura", "não virou textura"), ("som", "audio", "não virou som"), ("avatar", "manequim", "a Unity não montou o Humanoid"),
        ("duracao", "andar", "dura"), ("ciclo", "andar", "não se repete"),
    };

    public static void ComDefeito()
    {
        foreach (var (defeito, pedido, texto) in DEFEITOS)
        {
            DoZero();
            Defeitos.ligados.Add(defeito);
            Menu.Importar(pedido);
            Confere(Relatorio("importacao.txt").Any(l => l.StartsWith("ERRO") && l.Contains(texto)), $"defeito `{defeito}`: o relatório não diz \"{texto}\": {string.Join(" | ", Relatorio("importacao.txt").Take(3))}");
            Igual(EditorApplication.saida, 1, $"defeito `{defeito}`: código de saída");
            Defeitos.ligados.Clear();
            (EditorApplication.saida, AssetDatabase.sujos) = (null, new HashSet<UnityEngine.Object>());
            Debug.erros.Clear();
            Menu.Importar(pedido);
            Confere(Relatorio("importacao.txt").Length == 1, $"defeito `{defeito}`: consertado, continua: {string.Join(" | ", Relatorio("importacao.txt").Take(3))}");
            SemErros($"depois do defeito `{defeito}`");
        }

        // Osso trocado a Unity erra e o importador conserta, sem erro nenhum.
        DoZero();
        Defeitos.ligados.Add("ossos");
        Menu.Importar("manequim", "andar");
        Defeitos.ligados.Clear();
        SemErros("ossos trocados");
        var avatar = AssetDatabase.LoadAllAssetsAtPath("Assets/UCS/personagens/manequim.fbx").OfType<Avatar>().Single();
        Confere(avatar.humanDescription.human.All(h => Lido.ossos[h.boneName] == h.humanName), "osso trocado continuou trocado");

        DoZero();
        OToque.ComDefeito();

        // Pedido errado: uma linha que diz o que foi, e nada importado.
        DoZero();
        Menu.Importar("viatura", "nave_espacial");
        Confere(Debug.erros.Count == 1 && Debug.erros[0].Contains("nave_espacial") && Modelo("viatura") == null, "pedido que não existe: " + string.Join(" | ", Debug.erros));
        Menu.Montar();
        Confere(Debug.erros.Count == 2 && Debug.erros[1].Contains("ainda não entraram"), "montar sem importar: " + string.Join(" | ", Debug.erros.Skip(1)));
        Debug.erros.Clear();
        EditorApplication.saida = null;
    }

    static void DoZero()
    {
        foreach (string onde in AssetDatabase.banco.Keys.Where(o => o.StartsWith("Assets/")).ToArray())
            AssetDatabase.banco.Remove(onde);
        Directory.Delete("Assets", true);
        Directory.CreateDirectory("Assets");
        if (File.Exists("Library/UCS/por_conferir.txt"))
            File.Delete("Library/UCS/por_conferir.txt");
    }
}
