using System;
using System.Collections.Generic;
using System.Linq;
using UnityEngine;

namespace UCS.Ferramentas
{
    /// <summary>Compara o que a Unity montou com o que o pacote prometeu. Diz tudo o que está errado de uma vez.</summary>
    public static class Conferencia
    {
        public static void Modelo(Recurso r, GameObject raiz, Func<string, Material> material, float folga)
        {
            if (raiz == null)
                throw new Erro("não virou modelo; veja o Console");
            var fora = new List<string>();
            Medida(r, raiz, folga, fora);
            Niveis(r, raiz, fora);
            int colisores = raiz.GetComponentsInChildren<Collider>(true).Length;
            if (colisores != r.colisao)
                fora.Add($"{colisores} colisor(es), e devia ter {r.colisao}");
            Materiais(r, raiz, material, fora);
            if (fora.Count > 0)
                throw new Erro(string.Join("; ", fora));
        }

        static IEnumerable<(Renderer quem, Mesh malha)> Malhas(GameObject raiz)
        {
            foreach (var r in raiz.GetComponentsInChildren<Renderer>(true))
            {
                var malha = r is SkinnedMeshRenderer pele ? pele.sharedMesh : r.TryGetComponent<MeshFilter>(out var filtro) ? filtro.sharedMesh : null;
                if (malha != null)
                    yield return (r, malha);
            }
        }

        /// <summary>A caixa do pacote é a do nível de perto: os de longe são mais grosseiros e passam dela um pouco.</summary>
        static void Medida(Recurso r, GameObject raiz, float folga, List<string> fora)
        {
            Vector3 min = Vector3.positiveInfinity, max = Vector3.negativeInfinity;
            var volta = raiz.transform.worldToLocalMatrix;
            var perto = raiz.TryGetComponent<LODGroup>(out var grupo) ? grupo.GetLODs()[0].renderers : null;
            foreach (var (quem, malha) in Malhas(raiz).Where(m => perto == null || perto.Contains(m.quem)))
            {
                var lugar = volta * quem.transform.localToWorldMatrix;
                for (int canto = 0; canto < 8; canto++)
                {
                    var lado = new Vector3((canto & 1) == 0 ? -1f : 1f, (canto & 2) == 0 ? -1f : 1f, (canto & 4) == 0 ? -1f : 1f);
                    var p = lugar.MultiplyPoint3x4(malha.bounds.center + Vector3.Scale(malha.bounds.extents, lado));
                    min = Vector3.Min(min, p);
                    max = Vector3.Max(max, p);
                }
            }
            var certa = r.arquivos[0].caixa;
            for (int eixo = 0; eixo < 3; eixo++)
                if (Mathf.Abs(min[eixo] - certa.min[eixo]) > folga || Mathf.Abs(max[eixo] - certa.max[eixo]) > folga)
                {
                    fora.Add($"mede de {min} a {max} m, e devia ir de {Texto(certa.min)} a {Texto(certa.max)}");
                    return;
                }
        }

        static string Texto(float[] p) => $"({p[0]:0.00}, {p[1]:0.00}, {p[2]:0.00})";

        static void Niveis(Recurso r, GameObject raiz, List<string> fora)
        {
            var grupo = raiz.GetComponent<LODGroup>();
            var niveis = grupo == null ? new[] { Malhas(raiz).Select(m => m.quem).ToArray() } : grupo.GetLODs().Select(n => n.renderers).ToArray();
            if (niveis.Length != r.niveis)
            {
                fora.Add($"{niveis.Length} nível(is) de detalhe, e devia ter {r.niveis}");
                return;
            }
            var malhas = Malhas(raiz).ToDictionary(m => m.quem, m => m.malha);
            for (int n = 0; n < niveis.Length; n++)
            {
                long tem = niveis[n].Where(malhas.ContainsKey).Sum(q => Triangulos(malhas[q]));
                // A Unity joga fora triângulo sem área; mais que um em cem já é perda.
                if (tem > r.triangulos[n] || tem < r.triangulos[n] * 0.99f)
                    fora.Add($"nível {n} com {tem} triângulos, e devia ter {r.triangulos[n]}");
            }
        }

        static long Triangulos(Mesh malha)
        {
            long soma = 0;
            for (int i = 0; i < malha.subMeshCount; i++)
                soma += malha.GetIndexCount(i) / 3;
            return soma;
        }

        static void Materiais(Recurso r, GameObject raiz, Func<string, Material> material, List<string> fora)
        {
            var certos = r.materiais.Values.Distinct().ToDictionary(id => id, material);
            var faltam = certos.Where(m => m.Value == null).Select(m => m.Key).ToArray();
            if (faltam.Length > 0)
                fora.Add("material que não entrou: " + string.Join(", ", faltam));
            var usados = Malhas(raiz).SelectMany(m => m.quem.sharedMaterials).Distinct().ToArray();
            var estranhos = usados.Where(m => m == null || !certos.ContainsValue(m)).Select(m => m == null ? "vazio" : m.name).ToArray();
            if (estranhos.Length > 0)
                fora.Add("material que não é do pacote: " + string.Join(", ", estranhos));
        }

        public static void Movimento(Recurso r, IEnumerable<AnimationClip> clipes)
        {
            var certos = clipes.Where(c => !c.name.StartsWith("__preview__")).ToArray();
            if (certos.Length != 1)
                throw new Erro($"{certos.Length} movimento(s) no arquivo, e devia ter 1");
            var c = certos[0];
            var fora = new List<string>();
            if (c.name != r.id)
                fora.Add($"o movimento chama-se {c.name}");
            if (!c.isHumanMotion)
                fora.Add("não é Humanoid: só serviria neste corpo");
            if (c.isLooping != r.ciclo)
                fora.Add(r.ciclo ? "não se repete" : "repete, e devia acontecer uma vez");
            if (Mathf.Abs(c.length - r.segundos) > 0.05f)
                fora.Add($"dura {c.length:0.000} s, e devia durar {r.segundos:0.000}");
            if (fora.Count > 0)
                throw new Erro(string.Join("; ", fora));
        }
    }
}
