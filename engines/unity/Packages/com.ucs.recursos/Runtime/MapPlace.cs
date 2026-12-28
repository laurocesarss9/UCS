using System.Collections.Generic;
using UnityEngine;

namespace UCS
{
    /// <summary>
    /// Um lugar do mapa que o jogo chama pelo nome, como `desmanche:balanca`: é o mesmo ID das missões, da rotina e da
    /// investigação na base. Só existe enquanto o quadrado dele está carregado.
    /// </summary>
    public sealed class MapPlace : MonoBehaviour
    {
        static readonly Dictionary<string, MapPlace> Known = new Dictionary<string, MapPlace>();

        public string id;

        /// <summary>O lugar com este ID, ou null se ele não existe ou está longe demais para estar na memória.</summary>
        public static MapPlace Find(string id) => Known.TryGetValue(id, out var place) ? place : null;

        void OnEnable()
        {
            if (string.IsNullOrEmpty(id))
                return;
            if (Known.TryGetValue(id, out var other) && other != this)
                Debug.LogError($"[ucs] dois lugares com o ID {id}: {other.name} e {name}", this);
            Known[id] = this;
        }

        void OnDisable()
        {
            if (!string.IsNullOrEmpty(id) && Known.TryGetValue(id, out var place) && place == this)
                Known.Remove(id);
        }
    }
}
