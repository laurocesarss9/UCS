using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Pool;

namespace UCS
{
    /// <summary>
    /// Gente, carro, bala e efeito que somem e voltam sem criar nem destruir objeto: no Android, é isso que evita os soluços do
    /// coletor de lixo. Um grupo por modelo.
    /// </summary>
    public sealed class PrefabPool : MonoBehaviour
    {
        [Tooltip("Quantos parados de cada modelo ficam guardados. O resto é destruído.")] public int keep = 32;

        readonly Dictionary<GameObject, ObjectPool<GameObject>> pools = new Dictionary<GameObject, ObjectPool<GameObject>>();
        readonly Dictionary<GameObject, ObjectPool<GameObject>> owners = new Dictionary<GameObject, ObjectPool<GameObject>>();

        /// <summary>Quantos estão em cena agora, de todos os modelos.</summary>
        public int ActiveCount => owners.Count;

        public GameObject Get(GameObject prefab, Vector3 position, Quaternion rotation)
        {
            var pool = PoolOf(prefab);
            var one = pool.Get();
            owners[one] = pool;
            one.transform.SetPositionAndRotation(position, rotation);
            one.SetActive(true);                            // só depois de estar no lugar: ninguém o vê onde ficou da última vez
            return one;
        }

        /// <summary>Devolve. Quem não saiu daqui é destruído, para não ficar perdido na cena.</summary>
        public void Release(GameObject one)
        {
            if (one == null)
                return;
            if (owners.Remove(one, out var pool))
                pool.Release(one);
            else
                Destroy(one);
        }

        /// <summary>Cria antes, na tela de carregamento, o que vai aparecer no jogo.</summary>
        public void Prewarm(GameObject prefab, int count)
        {
            var pool = PoolOf(prefab);
            var made = new List<GameObject>(count);
            for (int i = 0; i < count; i++)
                made.Add(pool.Get());
            foreach (var one in made)
                pool.Release(one);
        }

        /// <summary>Solta os parados: para quando o aparelho fica sem memória.</summary>
        public void Clear()
        {
            foreach (var pool in pools.Values)
                pool.Clear();
        }

        ObjectPool<GameObject> PoolOf(GameObject prefab)
        {
            if (!pools.TryGetValue(prefab, out var pool))
                pools[prefab] = pool = new ObjectPool<GameObject>(() => Make(prefab), null, one => one.SetActive(false), Destroy, true, 8, keep);
            return pool;
        }

        GameObject Make(GameObject prefab)
        {
            var one = Instantiate(prefab, transform);
            one.SetActive(false);
            return one;
        }

        void OnEnable() => Application.lowMemory += Clear;
        void OnDisable() => Application.lowMemory -= Clear;
    }
}
