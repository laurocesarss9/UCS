using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using UnityEditor;
using UnityEngine;

namespace UCS.Ferramentas
{
    /// <summary>
    /// O que o nome de cada malha pede, feito a cada importação de um modelo de Assets/UCS: `_col_` vira colisor e `_LOD`
    /// vira nível de detalhe. Depende só do arquivo, como a Unity exige de quem mexe na importação.
    /// </summary>
    public sealed class Modelos : AssetPostprocessor
    {
        public const float CampoDeVisao = 72f;               // o da câmera da base: é com ele que metro vira altura na tela

        /// <summary>Até quantos metros cada nível aparece, por pasta; a última distância é onde o objeto some, e 0 é nunca. São as
        /// medidas da base (`src/vehicles/fleet.gd`, `src/npc/crowd.gd`), que o perfil de qualidade estica ou encolhe.</summary>
        static readonly Dictionary<string, float[]> Alcances = new Dictionary<string, float[]>
        {
            ["veiculos"] = new[] { 10f, 26f, 85f, 320f },    // o primeiro só vale a pena de perto: é o carro que se dirige
            ["personagens"] = new[] { 44f, 160f },
            ["objetos_urbanos"] = new[] { 60f, 0f },
        };

        static readonly Regex Nivel = new Regex(@"_LOD(\d+)$"), Solido = new Regex(@"_col_(malha_)?\d+$");

        public override uint GetVersion() => 1;

        void OnPostprocessModel(GameObject raiz)
        {
            if (!assetPath.StartsWith(Pacote.Raiz + "/"))
                return;
            Colisores(raiz);
            Niveis(raiz, assetPath.Substring(Pacote.Raiz.Length + 1).Split('/')[0]);
        }

        static void Colisores(GameObject raiz)
        {
            foreach (var filtro in raiz.GetComponentsInChildren<MeshFilter>(true))
            {
                var nome = Solido.Match(filtro.name);
                if (!nome.Success)
                    continue;
                var colisor = filtro.gameObject.AddComponent<MeshCollider>();
                colisor.sharedMesh = filtro.sharedMesh;
                colisor.convex = !nome.Groups[1].Success;
                Object.DestroyImmediate(filtro.GetComponent<MeshRenderer>());
                Object.DestroyImmediate(filtro);
            }
        }

        static void Niveis(GameObject raiz, string pasta)
        {
            var niveis = raiz.GetComponentsInChildren<Renderer>(true).Where(r => Nivel.IsMatch(r.name))
                .GroupBy(r => int.Parse(Nivel.Match(r.name).Groups[1].Value)).OrderBy(g => g.Key).ToArray();
            // A Unity cria o grupo sozinha quando o arquivo é simples; aqui ele é sempre refeito, com as distâncias da base.
            if (!raiz.TryGetComponent<LODGroup>(out var grupo))
            {
                if (niveis.Length < 2)
                    return;
                grupo = raiz.AddComponent<LODGroup>();
            }
            if (niveis.Length < 2)
            {
                Object.DestroyImmediate(grupo);
                return;
            }
            grupo.SetLODs(niveis.Select((g, i) => new LOD(1f / (i + 2), g.ToArray())).ToArray());      // só para medir o objeto
            grupo.RecalculateBounds();
            var alcances = Alcances.TryGetValue(pasta, out var lista) ? lista : new[] { 60f, 0f };
            // O ônibus precisa de detalhe de mais longe que o carro, e a moto, de mais perto.
            float porte = pasta != "veiculos" ? 1f : grupo.size < 2.6f ? 0.75f : Mathf.Clamp(grupo.size / 4.8f, 1f, 1.7f);
            float antes = 1f;
            var prontos = new LOD[niveis.Length];
            for (int i = 0; i < niveis.Length; i++)
            {
                bool ultimo = i == niveis.Length - 1;
                float metros = ultimo ? alcances[alcances.Length - 1] : alcances[Mathf.Min(i, alcances.Length - 1)];
                float altura = metros > 0f ? AlturaNaTela(grupo.size, metros * porte) : 0f;
                antes = Mathf.Min(altura, antes * 0.99f);    // a Unity só aceita alturas que diminuem
                prontos[i] = new LOD(antes, niveis[i].ToArray());
            }
            grupo.SetLODs(prontos);
            grupo.fadeMode = LODFadeMode.None;
        }

        /// <summary>Que parte da altura da tela um objeto deste tamanho ocupa a esta distância.</summary>
        public static float AlturaNaTela(float tamanho, float metros) =>
            tamanho / (2f * metros * Mathf.Tan(CampoDeVisao * 0.5f * Mathf.Deg2Rad));
    }
}
