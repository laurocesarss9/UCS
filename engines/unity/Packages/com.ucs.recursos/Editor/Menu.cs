using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEngine;

namespace UCS.Ferramentas
{
    /// <summary>
    /// O menu UCS. Cada passo também roda sem janela, para o servidor de build e para o Claude:
    /// `Unity -batchmode -quit -projectPath . -executeMethod UCS.Ferramentas.Menu.ImportarTudo`.
    /// </summary>
    public static class Menu
    {
        const string PASTA = "Recursos", PEDIDO = "-ucs";       // o que vem depois de -ucs na linha de comando são IDs e categorias

        [MenuItem("UCS/1. Preparar o projeto", priority = 1)]
        public static void Preparar() => Rodar("preparo.txt", livro => Projeto.Preparar(livro));

        [MenuItem("UCS/2. Importar a calibração", priority = 2)]
        public static void ImportarCalibracao() => Importar("calibracao");

        [MenuItem("UCS/3. Importar tudo", priority = 3)]
        public static void ImportarTudo() => Importar();

        [MenuItem("UCS/4. Montar a cidade", priority = 4)]
        public static void Montar() => Rodar("cidade.txt", livro => Contada(new Cidade(livro), c => c.Montar()));

        [MenuItem("UCS/Escolher o que importar e montar…", priority = 20)]
        static void Escolher() => EditorWindow.GetWindow<Painel>("UCS");

        /// <summary>Os IDs e as categorias de `-ucs viatura manequim`.</summary>
        public static void ImportarPedidos() => Importar(Environment.GetCommandLineArgs().SkipWhile(a => a != PEDIDO).Skip(1).TakeWhile(a => !a.StartsWith("-")).ToArray());

        public static void Importar(params string[] pedidos) => Rodar("importacao.txt", livro => new Importador(livro).Importar(pedidos));

        /// <summary>`x` e `z` em metros, como na base do jogo.</summary>
        public static void MontarPerto(float x, float z, float raio) =>
            Rodar("cidade.txt", livro => Contada(new Cidade(livro), c => c.Montar(Pacote.DoJogo(x, z), raio)));

        static Relatorio Contada(Cidade c, Func<Cidade, Relatorio> montar)
        {
            var fora = montar(c);
            Debug.Log($"[ucs] {c.celulas} células, {c.pecas} peças ({c.nomes} com nome) e {c.letreiros} letreiros");
            return fora;
        }

        static void Rodar(string relatorio, Func<Pacote, Relatorio> fazer)
        {
            int erros = 1;
            try
            {
                var fora = fazer(new Pacote(Path.GetFullPath(PASTA)));
                fora.Gravar(relatorio);
                erros = fora.erros.Count;
            }
            catch (Erro erro)
            {
                Debug.LogError("[ucs] " + erro.Message);
            }
            if (Application.isBatchMode && erros > 0)
                EditorApplication.Exit(1);
        }

        /// <summary>Uma peça, uma categoria ou um pedaço da cidade, sem linha de comando.</summary>
        sealed class Painel : EditorWindow
        {
            string pedidos = "viatura banca_jornal";
            float x = -252f, z = -205f, raio = 150f;

            void OnGUI()
            {
                EditorGUILayout.LabelField("IDs ou categorias, separados por espaço");
                pedidos = EditorGUILayout.TextField(pedidos);
                if (GUILayout.Button("Importar"))
                    Importar(pedidos.Split(new[] { ' ', ',' }, StringSplitOptions.RemoveEmptyEntries));
                EditorGUILayout.Space();
                EditorGUILayout.LabelField("Um ponto da base (x e z, em metros) e um raio");
                x = EditorGUILayout.FloatField("x", x);
                z = EditorGUILayout.FloatField("z", z);
                raio = EditorGUILayout.FloatField("raio", raio);
                if (GUILayout.Button("Montar em volta"))
                    MontarPerto(x, z, raio);
            }
        }
    }
}
