using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using UCS;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.SceneManagement;
using static Provas;

/// <summary>O jogo andando: a cidade chega e sai em volta de quem anda, e a medição da base roda igual.</summary>
static class NoJogo
{
    static CellStreamer carregador;

    static T Peca<T>() where T : Component => UnityEngine.Object.FindObjectsByType<T>().Single();

    static void Esperar(string quando)
    {
        int quadros = 0;
        do
            Relogio.Quadro();
        while ((carregador.PendingCount > 0 || quadros < 60) && quadros++ < 4000);
        Confere(quadros < 4000, $"{quando}: a cidade não acaba de chegar ({carregador.PendingCount} quadrados)");
        for (int i = 0; i < 40; i++)
            Relogio.Quadro();
    }

    /// <summary>Tudo o que está ao alcance está aqui, e nada além de onde se solta.</summary>
    static void Alcance(string quando, double aperto = 1.0)
    {
        var perfil = mapa["perfis"][QualitySettings.GetQualityLevel()];
        double carrega = (double)perfil["carregar_m"] * aperto, solta = (double)perfil["soltar_m"] * aperto;
        var olho = Camera.main.transform.position;
        var aqui = SceneManager.abertas.Select(c => c.nome).Where(n => n.StartsWith("detalhe_")).ToHashSet();
        foreach (string nome in SceneManager.gravadas.Keys.Where(c => c.StartsWith(ACidade.CELULAS)).Select(Path.GetFileNameWithoutExtension))
        {
            int[] q = nome.Split('_').Skip(1).Select(n => int.Parse(n.Replace("m", "-"))).ToArray();
            double x = Math.Max(0.0, Math.Max(q[0] * 128.0 - olho.x, olho.x - q[0] * 128.0 - 128.0)), z = Math.Max(0.0, Math.Max(q[1] * 128.0 + olho.z, -olho.z - q[1] * 128.0 - 128.0));
            double longe = Math.Sqrt(x * x + z * z);
            Confere(longe > carrega || aqui.Contains(nome), $"{quando}: {nome} está a {longe:0} m e não chegou");
            Confere(longe <= solta || !aqui.Contains(nome), $"{quando}: {nome} está a {longe:0} m e não saiu");
        }
        Igual(carregador.LoadedCount, aqui.Count, quando + ": quadrados contados");
    }

#if UCS_ADDRESSABLES
    public static void PorAddressables()
    {
        var grupos = UnityEngine.AddressableAssets.Addressables.enderecos;
        grupos.UnionWith(SceneManager.gravadas.Keys.Where(c => c.StartsWith(ACidade.CELULAS)));
        Carregamento();
        UnityEngine.AddressableAssets.Addressables.abertos = 0;
        UmQueNaoVem(nome => grupos.Remove(ACidade.CELULAS + nome + ".unity"), nome => grupos.Add(ACidade.CELULAS + nome + ".unity"));
        Igual(UnityEngine.AddressableAssets.Addressables.abertos, SceneManager.abertas.Count(c => c.nome.StartsWith("detalhe_")), "pedidos ao Addressables que ficaram abertos");
    }
#endif

    public static void DoAplicativo()
    {
        Carregamento();
        var lista = SceneManager.naLista;
        UmQueNaoVem(nome => SceneManager.naLista = lista.Where(c => c != ACidade.CELULAS + nome + ".unity").ToArray(), _ => SceneManager.naLista = lista);
    }

    /// <summary>Um quadrado que não vem, por falta de internet ou de cuidado: os outros chegam, e ele é pedido de novo de vez em quando.</summary>
    static void UmQueNaoVem(Action<string> tirar, Action<string> devolver)
    {
        string falta = Path.GetFileNameWithoutExtension(ACidade.CenaDe(mapa["inicio"]["pos"].Select(v => (double)v).ToArray(), false));
        bool Veio() => SceneManager.abertas.Any(c => c.nome == falta);
        int Queixas() => Debug.erros.Concat(Debug.avisos).Count(t => t.StartsWith("[ucs]") && t.Contains(falta));
        EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        carregador = Peca<CellStreamer>();
        tirar(falta);
        Relogio.Comecar();
        Esperar("com um quadrado que não vem");
        Confere(!Veio() && carregador.LoadedCount > 5, $"com um quadrado que não vem, chegaram {carregador.LoadedCount}");
        int antes = Queixas();
        for (int i = 0; i < 60 * 30; i++)
            Relogio.Quadro();
        Confere(antes == 1 && Queixas() is 3 or 4, $"em meio minuto, o quadrado que não vem foi pedido {Queixas()} vezes");
        devolver(falta);
        for (int i = 0; i < 60 * 11; i++)
            Relogio.Quadro();
        Confere(Veio(), "o quadrado que faltava está lá, e não foi pedido de novo");
        Relogio.Parar();
        Debug.erros.Clear();
    }

    static void Carregamento()
    {
        QualitySettings.SetQualityLevel(0);
        EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        carregador = Peca<CellStreamer>();
        var olho = Camera.main.transform;
        double[] p = mapa["inicio"]["pos"].Select(v => (double)v).ToArray();
        var inicio = olho.position = new Vector3((float)p[0], 2f, (float)p[2]);
        Relogio.Comecar();
        SceneManager.maisCarregando = 0;
        Esperar("no começo");
        Alcance("no começo");
        Igual(SceneManager.maisCarregando, 2, "quadrados chegando ao mesmo tempo no começo");
        Confere(MapPlace.Find("inicio") != null, "o lugar `inicio` não se acha pelo nome");
        Confere(MapPlace.Find("lugar_que_nao_existe") == null, "achou um lugar que não existe");

        // Um lugar com nome num quadrado daqui: some com o quadrado e volta com ele.
        var nome = SceneManager.abertas.Where(c => c.nome.StartsWith("detalhe_")).SelectMany(c => c.raizes).SelectMany(r => r.GetComponentsInChildren<MapPlace>(true)).First().id;
        Confere(MapPlace.Find(nome) != null, $"o lugar {nome} não se acha pelo nome");
        foreach (int nivel in new[] { 3, 1, 0 })
        {
            QualitySettings.SetQualityLevel(nivel);
            Esperar($"no nível {nivel}");
            Alcance($"no nível {nivel}");
        }
        foreach (var ponto in new[] { new Vector3(485f, 2f, -20f), new Vector3(760f, 20f, -540f), new Vector3(-600f, 60f, 300f), new Vector3(5000f, 2f, 5000f) })
        {
            olho.position = ponto;
            Esperar($"em {ponto}");
            Alcance($"em {ponto}");
        }
        Confere(MapPlace.Find(nome) == null, $"o lugar {nome} continua achado com o quadrado dele fora da memória");
        olho.position = inicio;
        Esperar("de volta");
        Alcance("de volta");
        Confere(MapPlace.Find(nome) != null, $"o lugar {nome} não voltou com o quadrado dele");

        // Andando sem parar, a 60 km/h: nunca mais de dois quadrados chegando ao mesmo tempo.
        SceneManager.maisCarregando = 0;
        for (int i = 0; i < 1800; i++)
        {
            olho.position = olho.position + new Vector3(16.7f / 60f, 0f, 0f);
            Relogio.Quadro();
        }
        Confere(SceneManager.maisCarregando is > 0 and <= 2, $"{SceneManager.maisCarregando} quadrados chegando ao mesmo tempo");
        Esperar("depois de andar");
        Alcance("depois de andar");

        // O aparelho avisou que a memória acabou.
        int antes = carregador.LoadedCount;
        Application.FaltouMemoria();
        Esperar("sem memória");
        Alcance("sem memória", 0.8);
        Confere(carregador.LoadedCount < antes && Resources.limpezas == 1, $"sem memória: ficou com {carregador.LoadedCount} quadrados de {antes}");
        for (int i = 0; i < 10; i++)
            Application.FaltouMemoria();
        Esperar("sem memória nenhuma");
        Alcance("sem memória nenhuma", 0.5);
        SemErros("carregamento");
        Relogio.Parar();
    }

    public static void Medicao()
    {
        QualitySettings.SetQualityLevel(1);
        QualitySettings.vSyncCount = 1;
        EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        (carregador, Relogio.quadroMs) = (Peca<CellStreamer>(), 40f);
        var medicao = Peca<PerformanceTest>();
        var avisos = new List<(float, string)>();
        PerformanceTest.Staging += (hora, clima) => avisos.Add((hora, clima));
        PerformanceTest.People = () => 12;
        Relogio.Comecar();
        Esperar("antes de medir");
        Confere(!medicao.Running, "a medição começou sozinha");
        var (lugar, campo) = (Camera.main.transform.position, Camera.main.fieldOfView);
        medicao.Begin();
        int quadros = 0;
        do
            Relogio.Quadro();
        while (medicao.Running && quadros++ < 20000);
        Relogio.quadroMs = 1000f / 60f;
        Confere(!medicao.Running, "a medição não acaba");
        SemErros("medição");
        Igual(Camera.main.transform.position, lugar, "a câmera depois da medição");
        Igual(QualitySettings.vSyncCount, 1, "a sincronia depois da medição");
        Igual(Unity.Profiling.ProfilerRecorder.abertos, 0, "contadores que ficaram abertos");
        var lista = (JArray)mapa["cenas"]["lista"];
        Confere(avisos.Select(a => a.Item1).SequenceEqual(lista.Select(c => (float)c["hora"])), "a hora de cada lugar não foi avisada");

        string arquivo = Directory.GetFiles("dados_do_jogo/desempenho", "desempenho_medio_*.json").Single();
        var r = JObject.Parse(File.ReadAllText(arquivo));
        Igual(GUIUtility.systemCopyBuffer, File.ReadAllText(arquivo), "o que foi copiado");
        Confere(r["cenas"].Select(c => (string)c["id"]).SequenceEqual(lista.Select(c => (string)c["id"])), "lugares medidos");
        // Os mesmos campos do relatório da base (src/gameplay/benchmark.gd): é a mesma ferramenta que lê os três.
        const string CAMPOS = "acima_de_34_ms acima_de_50_ms carros celulas desenho_ms desenhos figurantes fps fps_piores_1 gente id jogo_ms memoria_mb montar_ms nome nucleos "
            + "objetos placa_ms quadro_ms quadros segundos triangulos video_mb";
        foreach (var c in r["cenas"].Append(r["total"]))
        {
            string id = (string)c["id"];
            Igual(string.Join(" ", ((JObject)c).Properties().Select(p => p.Name).OrderBy(n => n, StringComparer.Ordinal)), CAMPOS, id + ": campos do relatório");
            Perto((double)c["fps"], 25.0, 0.1, id + ": quadros por segundo");
            Perto((double)c["quadro_ms"]["p95"], 40.0, 0.01, id + ": p95");
            Igual((int)c["desenhos"]["maior"], 420, id + ": desenhos");
            Igual((int)c["gente"]["media"], 12, id + ": gente");
            Perto((double)c["acima_de_34_ms"], 1.0, 1e-6, id + ": quadros lentos");
            if (id != "total")
                Perto((double)c["segundos"], (double)lista.Single(l => (string)l["id"] == id)["segundos"], 0.05, id + ": segundos");
            if (id != "total")
                Confere((int)c["celulas"]["maior"] > 0 && (int)c["objetos"]["maior"] > 100, $"{id}: {c["celulas"]["maior"]} quadrados e {c["objetos"]["maior"]} objetos");
        }
        Igual((string)r["ajuste"]["perfil"], "medio", "perfil no relatório");
        Confere((bool)r["aparelho"]["por_software"], "não percebeu que o desenho é por software");
        Relogio.Parar();
    }

    public static void Resto()
    {
        EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        Relogio.Comecar();

        // O que cada nível de qualidade pede.
        var s = Shader.Find("UCS/Surface");
        int[] quadros = { 30, 60, -1, -1 };
        for (int nivel = 3; nivel >= 0; nivel--)
        {
            QualitySettings.SetQualityLevel(nivel);
            Igual(Application.targetFrameRate, quadros[nivel], $"limite de quadros no nível {nivel}");
            Confere(nivel == 0 ? s.maximumLOD is >= 150 and < 300 : s.maximumLOD >= 300, $"nível {nivel}: o sombreador ficou com LOD {s.maximumLOD}");
        }
        Igual(QualityExtras.Limit(0, true), 60, "limite no celular sem limite");

        // As janelas acendem quando o sol baixa.
        var sol = Peca<NightWindows>();
        Relogio.Quadro();
        Igual(Shader.globais["_UcsNight"], 0f, "janelas de dia");
        sol.transform.rotation = Quaternion.Euler(-20f, 0f, 0f);
        Relogio.Quadro();
        Igual(Shader.globais["_UcsNight"], sol.strength, "janelas de noite");

        // O estoque de objetos: guarda até `keep`, destrói o resto, e o que não é dele não volta para ele.
        var estoque = new GameObject("Estoque").AddComponent<PrefabPool>();
        estoque.keep = 3;
        var modelo = Modelo("manequim");
        estoque.Prewarm(modelo, 3);
        Igual(estoque.transform.childCount, 3, "criados antes");
        var gente = Enumerable.Range(0, 5).Select(i => estoque.Get(modelo, new Vector3(i, 0f, 0f), Quaternion.identity)).ToArray();
        Igual(estoque.ActiveCount, 5, "em cena");
        Confere(gente.Distinct().Count() == 5 && gente.All(g => g.activeSelf) && gente[4].transform.position.x == 4f, "saíram repetidos, apagados ou fora do lugar");
        foreach (var g in gente)
            estoque.Release(g);
        Igual(estoque.ActiveCount, 0, "em cena depois de devolver");
        Igual(gente.Count(g => g != null), 3, "guardados");
        Confere(gente.Contains(estoque.Get(modelo, Vector3.zero, Quaternion.identity)), "criou outro com três guardados");
        var estranho = new GameObject("De fora");
        estoque.Release(estranho);
        Confere(estranho == null, "o que não é do estoque ficou perdido na cena");
        Application.FaltouMemoria();
        Igual(gente.Count(g => g != null), 1, "guardados sem memória");

        // A câmera solta anda com o controle, que é também o direcional da tela de toque.
        var olho = Camera.main.transform;
        olho.SetPositionAndRotation(Vector3.zero, Quaternion.identity);
        var voo = olho.GetComponent<FlyCamera>();
        voo.enabled = false;
        voo.gameObject.SetActive(false);
        voo.gameObject.SetActive(true);
        voo.enabled = true;
        Gamepad.current = new Gamepad();
        Gamepad.current.leftStick.valor = new Vector2(0f, 1f);
        for (int i = 0; i < 60; i++)
            Relogio.Quadro();
        Perto(olho.position.z, 8.0, 0.05, "um segundo para a frente");
        Gamepad.current.leftStick.valor = Vector2.zero;
        Gamepad.current.rightStick.valor = new Vector2(1f, 0f);
        for (int i = 0; i < 60; i++)
            Relogio.Quadro();
        Perto(olho.eulerAngles.y, voo.turn, 1.0, "um segundo virando para a direita");
        olho.SetPositionAndRotation(Vector3.zero, Quaternion.Euler(0f, 90f, 0f));
        voo.gameObject.SetActive(false);
        voo.gameObject.SetActive(true);
        Gamepad.current.rightStick.valor = Vector2.zero;
        Gamepad.current.leftStick.valor = new Vector2(0f, 1f);
        for (int i = 0; i < 60; i++)
            Relogio.Quadro();
        Perto(olho.position.x, 8.0, 0.05, "virado para o leste, a frente é o leste");
        Gamepad.current = null;
        Relogio.Parar();

        // No aparelho, a tela de toque aparece sozinha, e o teste de desempenho começa pelo pedido que abriu o jogo.
        Application.celular = true;
        foreach (string pedido in new[] { null, "-systemallocator", "-teste-desempenho" })
        {
            UnityEngine.Android.AndroidApplication.extras.Clear();
            if (pedido != null)
                UnityEngine.Android.AndroidApplication.extras["unity"] = pedido;
            EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
            carregador = Peca<CellStreamer>();
            Relogio.Comecar();
            Esperar("no celular");
            Igual(Peca<PerformanceTest>().Running, pedido == "-teste-desempenho", $"medindo, com o pedido {pedido}");
            Confere(TouchControls.Current.area.activeInHierarchy, "no celular a tela de toque não apareceu");
            Relogio.Parar();
        }
        Application.celular = false;
        SemErros("o resto do jogo");
        Relogio.Parar();
    }
}
