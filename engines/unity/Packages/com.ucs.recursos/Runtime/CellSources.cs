using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.SceneManagement;
#if UCS_ADDRESSABLES
using UnityEngine.AddressableAssets;
using UnityEngine.ResourceManagement.AsyncOperations;
using UnityEngine.ResourceManagement.ResourceProviders;
#endif

namespace UCS
{
    /// <summary>De onde as cenas de detalhe vêm. Quem carrega não precisa saber se elas estão no aplicativo ou na internet.</summary>
    public interface ICellSource
    {
        /// <summary>Chama `done` quando a cena está de pé, ou com `false` se ela não veio.</summary>
        void Load(string scene, Action<bool> done);
        void Unload(string scene, Action done);
    }

    public static class CellSources
    {
        /// <summary>Onde "UCS > 4. Montar a cidade" grava as cenas de detalhe.</summary>
        public const string FOLDER = "Assets/UCS/Cenas/Celulas";

        /// <summary>
        /// A origem do projeto: o próprio aplicativo ou, com `UCS_ADDRESSABLES` nas definições do Player, os grupos do Addressables.
        /// </summary>
        public static ICellSource Standard()
        {
#if UCS_ADDRESSABLES
            return new AddressableCells();
#else
            return new BuiltInCells();
#endif
        }
    }

    /// <summary>As cenas vão dentro do aplicativo, na lista do Build Profile. É o caminho padrão.</summary>
    public sealed class BuiltInCells : ICellSource
    {
        public void Load(string scene, Action<bool> done)
        {
            var work = SceneManager.LoadSceneAsync(scene, LoadSceneMode.Additive);
            if (work == null)
            {
                Debug.LogError($"[ucs] a cena {scene} não está na lista do Build Profile: monte a cidade de novo");
                done(false);
                return;
            }
            work.completed += _ => done(true);
        }

        public void Unload(string scene, Action done)
        {
            var work = SceneManager.UnloadSceneAsync(scene);
            if (work == null)
                done();
            else
                work.completed += _ => done();
        }
    }

#if UCS_ADDRESSABLES
    /// <summary>
    /// As cenas vão num grupo do Addressables, um pacote por quadrado: dá para baixar um bairro depois de instalar. O endereço é
    /// o que a Unity dá sozinha a quem entra num grupo, o caminho do arquivo.
    /// </summary>
    public sealed class AddressableCells : ICellSource
    {
        readonly Dictionary<string, AsyncOperationHandle<SceneInstance>> loaded = new Dictionary<string, AsyncOperationHandle<SceneInstance>>();

        public void Load(string scene, Action<bool> done)
        {
            string address = $"{CellSources.FOLDER}/{scene}.unity";
            Addressables.LoadSceneAsync(address, LoadSceneMode.Additive).Completed += work =>
            {
                bool ok = work.Status == AsyncOperationStatus.Succeeded;
                if (ok)
                    loaded[scene] = work;
                else
                {
                    Addressables.Release(work);
                    Debug.LogWarning($"[ucs] {address} não veio. Sem internet, ou fora dos grupos do Addressables?");
                }
                done(ok);
            };
        }

        public void Unload(string scene, Action done)
        {
            if (!loaded.Remove(scene, out var work))
            {
                done();
                return;
            }
            Addressables.UnloadSceneAsync(work).Completed += _ => done();
        }
    }
#endif
}
