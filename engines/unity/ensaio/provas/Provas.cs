// O ensaio do projeto da Unity (ver ../ensaiar.py). O que se espera é calculado aqui, direto do pacote.json e do mapa.json, sem
// usar as contas do importador: conta que se confere com ela mesma aprova qualquer erro.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Newtonsoft.Json.Linq;
using UCS.Ferramentas;
using UnityEditor;
using UnityEngine;
using Debug = UnityEngine.Debug;

static class Provas
{
    static int feitas;
    static readonly List<string> falhas = new List<string>();
    public static JObject pacote, mapa;
    public static string pasta;
    public static readonly Dictionary<string, JObject> recursos = new Dictionary<string, JObject>();

    public static void Confere(bool certo, string texto)
    {
        feitas++;
        if (certo)
            return;
        falhas.Add(texto);
        if (falhas.Count <= 40)
            Console.WriteLine("  FALHOU  " + texto);
    }

    public static void Igual<T>(T tem, T devia, string oque) => Confere(EqualityComparer<T>.Default.Equals(tem, devia), $"{oque}: {tem}, e devia ser {devia}");
    public static void Perto(double tem, double devia, double folga, string oque) => Confere(Math.Abs(tem - devia) <= folga, $"{oque}: {tem:0.###}, e devia ser {devia:0.###}");

    static int Main(string[] a)
    {
        pasta = a[0];
        pacote = JObject.Parse(File.ReadAllText(Path.Combine(pasta, "pacote.json")));
        mapa = JObject.Parse(File.ReadAllText(Path.Combine(pasta, "mapa.json")));
        foreach (JObject r in pacote["recursos"])
            recursos[(string)r["id"]] = r;
        Lido.todos = JObject.Parse(File.ReadAllText(a[1])).ToObject<Dictionary<string, Lido>>();
        Lido.ossos = pacote["ossos"].ToDictionary(o => (string)o["osso"], o => (string)o["unity"]);
        LerSombreador(Path.Combine(a[3], "Packages/com.ucs.recursos/Runtime/Shaders/Surface.shader"));
        Projeto(a[2]);
        try
        {
#if UCS_ADDRESSABLES
            Etapa("cidade para o Addressables", ACidade.ParaAddressables);
            Etapa("carregamento pelo Addressables", NoJogo.PorAddressables);
#else
            Etapa("preparo do projeto", NoEditor.Preparo);
            Etapa("comandos", OToque.Comandos);
            Etapa("importação", NoEditor.Importacao);
            Etapa("importar de novo", NoEditor.DeNovo);
            Etapa("cidade", ACidade.Montagem);
            Etapa("montar de novo", ACidade.DeNovo);
            Etapa("tela de toque no editor", OToque.Montada);
            Etapa("tela de toque mudada à mão", OToque.MeuPrefab);
            Etapa("tela de toque", OToque.NaTela);
            Etapa("carregamento", NoJogo.DoAplicativo);
            Etapa("medição", NoJogo.Medicao);
            Etapa("o resto do jogo", NoJogo.Resto);
            Etapa("defeitos", NoEditor.ComDefeito);
#endif
        }
        catch (Exception erro)
        {
            Confere(false, "parou no meio: " + (erro.InnerException ?? erro));
        }
        Console.WriteLine(falhas.Count == 0 ? $"ensaio da Unity: {feitas} verificações, nenhuma falha" : $"ensaio da Unity: {falhas.Count} falha(s) em {feitas} verificações");
        return falhas.Count == 0 ? 0 : 1;
    }

    static void Etapa(string nome, Action fazer)
    {
        var relogio = Stopwatch.StartNew();
        int antes = feitas;
        Debug.erros.Clear();
        Debug.avisos.Clear();
        fazer();
        Confere(!EditorUtility.barra, $"{nome}: a barra de progresso ficou aberta");
        Console.WriteLine($"{nome}: {feitas - antes} verificações em {relogio.Elapsed.TotalSeconds:0.0} s");
    }

    /// <summary>Um projeto novo, com o pacote do lado de fora de Assets, como `ucs projeto unity` deixa.</summary>
    public static void Projeto(string onde)
    {
        Directory.SetCurrentDirectory(Path.GetTempPath());
        if (Directory.Exists(onde))
            Directory.Delete(onde, true);
        foreach (string p in new[] { "Assets", "ProjectSettings", "Library", "Packages/com.unity.ugui/Package Resources" })
            Directory.CreateDirectory(Path.Combine(onde, p));
        File.WriteAllText(Path.Combine(onde, "Packages/com.unity.ugui/Package Resources/TMP Essential Resources.unitypackage"), "");
        Directory.CreateSymbolicLink(Path.Combine(onde, "Recursos"), pasta);
        Directory.SetCurrentDirectory(onde);
    }

    /// <summary>As propriedades, as chaves e os passes que o arquivo .shader declara de verdade.</summary>
    static void LerSombreador(string arquivo)
    {
        string texto = File.ReadAllText(arquivo);
        var s = new Shader { name = Regex.Match(texto, "^Shader \"([^\"]+)\"").Groups[1].Value };
        foreach (Match m in Regex.Matches(texto, @"^\s*(?:\[[^\]]*\]\s*)*(_\w+)\s*\(""[^""]*"",\s*(\w+)", RegexOptions.Multiline))
            s.propriedades[m.Groups[1].Value] = m.Groups[2].Value;
        foreach (Match m in Regex.Matches(texto, @"#pragma shader_feature_local(?:_fragment)?((?: \w+)+)"))
            s.chaves.UnionWith(m.Groups[1].Value.Split(' ', StringSplitOptions.RemoveEmptyEntries));
        foreach (Match m in Regex.Matches(texto, @"""LightMode"" = ""(\w+)"""))
            s.passes.Add(m.Groups[1].Value);
        Shader.todos[s.name] = s;
        Confere(s.propriedades.Count >= 12 && s.chaves.Count >= 8 && s.passes.Count == 4, $"li {s.propriedades.Count} propriedades, {s.chaves.Count} chaves e {s.passes.Count} passes do sombreador");
    }

    // --- atalhos ---

    public static T Achar<T>(string onde) where T : UnityEngine.Object => AssetDatabase.LoadAssetAtPath<T>(onde);
    public static GameObject Modelo(string id) => Achar<GameObject>("Assets/UCS/" + (string)recursos[id]["arquivos"][0]["arquivo"]);
    public static IEnumerable<string> Da(string categoria) => recursos.Values.Where(r => (string)r["categoria"] == categoria).Select(r => (string)r["id"]);
    public static string[] Relatorio(string nome) => File.ReadAllLines("Logs/UCS/" + nome);
    public static void NadaPorGravar(string quando) => Confere(!AssetDatabase.PorGravar().Any(), $"{quando}: mudou e não foi gravado: {string.Join(", ", AssetDatabase.PorGravar().Take(5))}");

    public static void SemErros(string quando)
    {
        Confere(Debug.erros.Count == 0, $"{quando}: {Debug.erros.Count} erro(s) no Console: {string.Join(" | ", Debug.erros.Take(4))}");
        Confere(EditorApplication.saida == null, $"{quando}: saiu com código {EditorApplication.saida}");
        Debug.erros.Clear();
        EditorApplication.saida = null;
    }
}
