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
using UnityEngine.EventSystems;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.UI;
using UnityEngine.SceneManagement;
using UnityEngine.UI;
using static Provas;

/// <summary>Os comandos e a tela de toque: as mesmas ações, teclas, botões e lugares da base.</summary>
static class OToque
{
    const string ACOES = "Assets/UCS/UCS.inputactions", PREFAB = "Assets/UCS/Toque/Toque.prefab";

    static JToken Toque => mapa["controles"]["toque"];
    static JObject Arquivo => JObject.Parse(File.ReadAllText(ACOES));
    static string Mapa(JToken acao) => (string)acao["modo"] == "" ? "geral" : (string)acao["modo"];

    // --- as ações ---

    /// <summary>Escrito de novo aqui, à parte da tabela do importador: um nome trocado lá não passa por estar trocado nos dois.</summary>
    static string Caminho(string entrada)
    {
        string nome = entrada.Substring(entrada.IndexOf(':') + 1);
        if (entrada.StartsWith("mouse:"))
            return "<Mouse>/" + (nome switch { "LEFT" => "leftButton", "RIGHT" => "rightButton", "WHEEL_UP" => "scroll/up", "WHEEL_DOWN" => "scroll/down", _ => "?" });
        if (entrada.StartsWith("tecla:"))
            return "<Keyboard>/" + (nome switch
            {
                "Up" or "Down" or "Left" or "Right" => nome.ToLower() + "Arrow", "Equal" => "equals", "Kp Add" => "numpadPlus", "Kp Subtract" => "numpadMinus",
                _ when nome.StartsWith("Kp ") => "numpad" + nome.Substring(3), _ => char.ToLower(nome[0]) + nome.Substring(1),
            });
        if (nome.StartsWith("DPAD_"))
            return "<Gamepad>/dpad/" + nome.Substring(5).ToLower();
        if (nome.Length == 3 && nome[1] is 'X' or 'Y' && nome[2] is '-' or '+')          // no controle da base, para baixo é mais
            return $"<Gamepad>/{(nome[0] == 'L' ? "left" : "right")}Stick/{(nome[1] == 'X' ? nome[2] == '-' ? "left" : "right" : nome[2] == '-' ? "up" : "down")}";
        return "<Gamepad>/" + (nome switch
        {
            "A" => "buttonSouth", "B" => "buttonEast", "X" => "buttonWest", "Y" => "buttonNorth", "BACK" => "select", "START" => "start", "L3" => "leftStickPress", "R3" => "rightStickPress",
            "LB" => "leftShoulder", "RB" => "rightShoulder", "LT" => "leftTrigger", "RT" => "rightTrigger", _ => "?",
        });
    }

    static readonly Dictionary<string, (string acao, string lado)> DIRECOES = new Dictionary<string, (string, string)>
    {
        ["move_forward"] = ("move", "up"), ["move_back"] = ("move", "down"), ["move_left"] = ("move", "left"), ["move_right"] = ("move", "right"),
        ["look_up"] = ("look", "up"), ["look_down"] = ("look", "down"), ["look_left"] = ("look", "left"), ["look_right"] = ("look", "right"),
    };

    public static void Comandos()
    {
        var tem = new HashSet<string>();                          // mapa/ação/lado = caminho, no grupo
        var tipos = new Dictionary<string, string>();
        foreach (var m in Arquivo["maps"])
        {
            foreach (var a in m["actions"])
                tipos[$"{m["name"]}/{a["name"]}"] = $"{a["type"]} {a["expectedControlType"]} {a["initialStateCheck"]}";
            foreach (var l in m["bindings"].Where(l => !(bool)l["isComposite"]))
                Confere(tem.Add($"{m["name"]}/{l["action"]}/{((bool)l["isPartOfComposite"] ? l["name"] : "")} = {l["path"]}, {l["groups"]}"), $"ligação repetida em {l["action"]}: {l["path"]}");
        }
        var devia = new HashSet<string>();
        var deviaTipos = new Dictionary<string, string>();
        foreach (var a in mapa["controles"]["acoes"])
        {
            string id = (string)a["id"];
            bool direcao = DIRECOES.TryGetValue(id, out var d);
            deviaTipos[$"{Mapa(a)}/{(direcao ? d.acao : id)}"] = direcao ? "Value Vector2 True" : id is "drive_accel" or "drive_brake" ? "Value Axis True" : "Button Button False";
            foreach (string e in a["entradas"])
            {
                string caminho = Caminho(e), grupo = e.StartsWith("controle:") ? "Controle" : "Teclado";
                if (direcao && grupo == "Controle")
                {
                    Confere(caminho.EndsWith("/" + d.lado), $"na base, {id} é {e}: trocaram o lado?");
                    devia.Add($"{Mapa(a)}/{d.acao}/ = {caminho.Substring(0, caminho.LastIndexOf('/'))}, {grupo}");
                }
                else
                    devia.Add($"{Mapa(a)}/{(direcao ? d.acao : id)}/{(direcao ? d.lado : "")} = {caminho}, {grupo}");
            }
            if (Toque["botoes"].Any(b => (string)b["acao"] == id))
                devia.Add($"{Mapa(a)}/{id}/ = <UcsTouch>/{id}, Toque");
            if (Toque["qualquer_lugar"].Any(q => (string)q == id))
                devia.Add($"{Mapa(a)}/{id}/ = <Touchscreen>/primaryTouch/press, Toque");
        }
        devia.Add("geral/move/ = <UcsTouch>/move, Toque");
        foreach (string l in devia)
            Confere(tem.Contains(l), "falta a ligação " + l);
        Confere(tem.IsSubsetOf(devia), "ligação que a base não tem: " + string.Join(" | ", tem.Except(devia).Take(4)));
        foreach (var t in deviaTipos)
            Igual(tipos.TryGetValue(t.Key, out string tipo) ? tipo : null, t.Value, "tipo de " + t.Key);
        Igual(tipos.Count, deviaTipos.Count, "ações no arquivo");
        Confere(Arquivo["controlSchemes"].Select(c => $"{c["name"]}: {c["devices"][0]["devicePath"]} {c["devices"][0]["isOptional"]}").SequenceEqual(new[]
            { "Teclado: <Keyboard> False", "Controle: <Gamepad> False", "Toque: <UcsTouch> False" }), "jeitos de jogar: " + string.Join(" | ", Arquivo["controlSchemes"].Select(c => c["name"])));
        Confere(Arquivo["controlSchemes"].All(c => c["devices"].Skip(1).All(a => (bool)a["isOptional"])), "mouse ou tela que falta não pode impedir de jogar");
        Igual(Achar<InputActionAsset>(ACOES)?.actionMaps.Sum(m => m.actions.Count) ?? 0, deviaTipos.Count, "ações que a Unity leu");

        // De novo: nada muda, nem o identificador que outras coisas do projeto guardam.
        string antes = File.ReadAllText(ACOES);
        AssetDatabase.importados.Clear();
        Menu.Preparar();
        Igual(File.ReadAllText(ACOES), antes, "o arquivo de ações depois de preparar de novo");
        Confere(!AssetDatabase.importados.Contains(ACOES), "preparar de novo importou as ações outra vez");

        // Quem desenvolve trocou uma tecla e criou uma ação; a base ganhou uma ação e um modo inteiro.
        var meu = Arquivo;
        JToken Do(string mapa) => meu["maps"].Single(m => (string)m["name"] == mapa);
        Do("a_pe")["bindings"].First(l => (string)l["action"] == "jump")["path"] = "<Keyboard>/b";
        ((JArray)Do("geral")["actions"]).Add(JObject.Parse("{'name':'foto','type':'Button','id':'2b6f1c1e-0000-4000-8000-000000000001','expectedControlType':'Button'}"));
        foreach (var velha in Do("a_pe")["actions"].Where(a => (string)a["name"] == "heal").Concat(Do("a_pe")["bindings"].Where(l => (string)l["action"] == "heal")).ToArray())
            velha.Remove();
        Do("menu").Remove();
        File.WriteAllText(ACOES, meu.ToString());
        Menu.Preparar();
        SemErros("ação nova da base");
        var depois = Arquivo;
        string Tudo(JObject d, string mapa, string acao) => string.Join(" ", d["maps"].Where(m => (string)m["name"] == mapa).SelectMany(m => m["bindings"].Where(l => (string)l["action"] == acao)).Select(l => l["path"]));
        Confere(Tudo(depois, "a_pe", "jump").StartsWith("<Keyboard>/b "), "preparar de novo desfez a tecla trocada: " + Tudo(depois, "a_pe", "jump"));
        Confere(depois["maps"][0]["actions"].Any(a => (string)a["name"] == "foto"), "preparar de novo apagou a ação que não é da base");
        Igual(Tudo(depois, "a_pe", "heal"), Tudo(JObject.Parse(antes), "a_pe", "heal"), "teclas da ação que voltou");
        Igual(Tudo(depois, "menu", "tab_next"), Tudo(JObject.Parse(antes), "menu", "tab_next"), "teclas do modo que voltou");
        var aviso = Relatorio("preparo.txt").Where(l => l.StartsWith("AVISO")).ToArray();
        Confere(aviso.Length == 1 && aviso[0].EndsWith("heal, tab_prev, tab_next, map_zoom_in, map_zoom_out"), "aviso das ações novas: " + string.Join(" | ", aviso));
        AssetDatabase.banco.Remove(ACOES);
        File.Delete(ACOES);
        Menu.Preparar();
        Igual(File.ReadAllText(ACOES), antes, "o arquivo de ações que nasceu de novo");
    }

    // --- a tela, no editor ---

    static GameObject NaCena => SceneManager.gravadas[ACidade.PRINCIPAL].Single(o => o.name == "Gerado").transform.Find("Toque")?.gameObject;

    public static void Montada()
    {
        Confere(NaCena != null, "a cidade ficou sem a tela de toque");
        var eventos = SceneManager.gravadas[ACidade.PRINCIPAL].SelectMany(o => o.GetComponentsInChildren<EventSystem>(true)).ToArray();
        Confere(eventos.Length == 1 && eventos[0].GetComponent<InputSystemUIInputModule>() != null, $"{eventos.Length} EventSystem na cena");
        foreach (var b in Toque["botoes"])
        {
            string id = (string)b["acao"], texto = (string)b["texto"];
            var botao = NaCena.GetComponentsInChildren<TouchButton>(true).Single(t => t.action == id);
            string cor = "#" + ((string)b["cor"]).ToUpperInvariant() + "FF";
            Igual(botao.label.text, texto, id + ": o que está escrito");
            Confere(botao.label.color.ToString() == cor && botao.face.color.ToString() == cor, $"{id}: cor {botao.face.color}, e devia ser {cor}");
            Perto(botao.label.fontSizeMax, (double)b["raio"] * (texto.Contains('\n') ? 0.38 : 0.42), 0.01, id + ": letra");
            Confere(botao.label.enableAutoSizing && !botao.label.raycastTarget && botao.label.rectTransform.rect.width <= 2f * (float)b["raio"], id + ": a letra sai do círculo ou rouba o toque");
            Igual(botao.toggle, Toque["ligam"].Any(l => (string)l == id), id + ": liga e desliga");
        }

        // O que se vê: o anel é branco para receber a cor, e o miolo, preto e meio transparente.
        foreach (var (nome, miolo, anel) in new[] { ("botao", 0.42, 0.85), ("botao_apertado", 0.65, 0.85), ("direcional", 0.35, 0.4) })
        {
            var imagem = new Texture2D(2, 2, TextureFormat.RGBA32, false);
            imagem.LoadImage(File.ReadAllBytes($"Assets/UCS/Toque/{nome}.png"));
            var p = imagem.GetPixels32();
            Color32 Em(double r) => p[imagem.width / 2 * imagem.width + (int)(imagem.width * 0.5 * (1.0 + r / 1.15))];       // r = 1 é a borda do botão
            Confere(Em(0.0).r == 0 && Math.Abs(Em(0.0).a - miolo * 255) <= 1 && Em(0.97).r == 255 && Math.Abs(Em(0.97).a - anel * 255) <= 1 && Em(1.05).a == 0,
                $"desenho de {nome}: miolo {Em(0.0).a}, anel {Em(0.97).a}, fora {Em(1.05).a}");
            var ajuste = (TextureImporter)AssetImporter.GetAtPath($"Assets/UCS/Toque/{nome}.png");
            Confere(!ajuste.mipmapEnabled && ajuste.alphaIsTransparency && ajuste.wrapMode == TextureWrapMode.Clamp, nome + ": ajustes de imagem de interface");
        }
    }

    /// <summary>O prefab é de quem desenvolve: montar de novo não o refaz, só avisa do botão que falta.</summary>
    public static void MeuPrefab()
    {
        var prefab = Achar<GameObject>(PREFAB);
        var pular = prefab.GetComponentsInChildren<TouchButton>(true).Single(b => b.action == "jump");
        var antes = pular.face.rectTransform.anchoredPosition;
        pular.face.rectTransform.anchoredPosition = new Vector2(-500f, 500f);
        var radio = prefab.GetComponentsInChildren<TouchButton>(true).Single(b => b.action == "radio");
        radio.action = "minha_acao";
        var cena = EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        new GameObject("Meus eventos").AddComponent<EventSystem>();
        EditorSceneManager.SaveScene(cena, ACidade.PRINCIPAL);
        double[] inicio = mapa["inicio"]["pos"].Select(v => (double)v).ToArray();
        Menu.MontarPerto((float)inicio[0], (float)-inicio[2], 1f);
        SemErros("montar com o prefab mudado");
        Igual(NaCena.GetComponentsInChildren<TouchButton>(true).Single(b => b.action == "jump").face.rectTransform.anchoredPosition.ToString(), "(-500.00, 500.00)", "o botão que mudei de lugar");
        Confere(Relatorio("cidade.txt").Count(l => l.StartsWith("AVISO  toque: ") && l.Contains("`radio`")) == 1, "falta avisar do botão que a base tem e o prefab não");
        Igual(SceneManager.gravadas[ACidade.PRINCIPAL].Sum(o => o.GetComponentsInChildren<EventSystem>(true).Length), 1, "EventSystem, com o meu na cena");
        (radio.action, pular.face.rectTransform.anchoredPosition) = ("radio", antes);
        cena = EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        UnityEngine.Object.DestroyImmediate(cena.GetRootGameObjects().Single(o => o.name == "Meus eventos"));
        EditorSceneManager.SaveScene(cena, ACidade.PRINCIPAL);
        Menu.Montar();
        SemErros("montar com o prefab de volta");
    }

    // --- o dedo na tela ---

    static readonly (int largura, int altura, Rect? livre)[] TELAS =
    {
        (1920, 1080, null), (2400, 1080, new Rect(90f, 0f, 2310f, 1080f)), (2340, 1080, new Rect(0f, 42f, 2250f, 1038f)), (1280, 720, null), (2048, 1536, null),
    };

    static float Vale(string controle) => InputSystem.Valor<float>("UcsTouch", controle);
    static Vector2 Direcional => InputSystem.Valor<Vector2>("UcsTouch", "move");
    static string[] Apertados => InputSystem.ligados.SelectMany(v => v.valores).Where(v => v.Value is float f && f > 0f).Select(v => v.Key).OrderBy(n => n, StringComparer.Ordinal).ToArray();

    /// <summary>A regra da base (src/ui/touch_controls.gd): o primeiro botão a menos de 1,15 raio, depois o direcional, depois a câmera.</summary>
    static string DaBase(Vector2 p, string modo, Rect area, float escala)
    {
        foreach (var b in Toque["botoes"].Where(b => (bool)b["escondido"] != true && ((string)b["modo"] == "" || (string)b["modo"] == modo)))
            if ((Centro(b, area, escala) - p).magnitude <= (float)b["raio"] * 1.15f * escala)
                return (string)b["acao"];
        return !area.Contains(p) ? null : p.x - area.x < area.width * (float)Toque["direcional"]["lado"] ? "Direcional" : "Camera";
    }

    static Vector2 Centro(JToken b, Rect area, float escala) =>
        new Vector2(area.xMax + (float)b["pos"][0] * escala, ((string)b["canto"] == "cima" ? area.yMax : area.y) - (float)b["pos"][1] * escala);

    public static void NaTela()
    {
        QualitySettings.SetQualityLevel(0);
        EditorSceneManager.OpenScene(ACidade.PRINCIPAL, OpenSceneMode.Single);
        Relogio.Comecar();
        Relogio.Quadro();
        var toque = TouchControls.Current;
        Confere(toque != null && !toque.area.activeInHierarchy && Vale("jump") == 0f, "no computador a tela de toque não aparece");
        Touchscreen.current = new Touchscreen();
        Relogio.Quadro();
        Confere(toque.area.activeInHierarchy, "com tela de toque os botões não apareceram");
        SemErros("ligar a tela de toque");

        // Cada ponto da tela faz o mesmo que na base, em cinco tamanhos, com furo de câmera de um lado só e com barra embaixo.
        var sorteio = new System.Random(11);
        foreach (var (largura, altura, livre) in TELAS)
            foreach (string modo in new[] { "a_pe", "volante" })
            {
                (Screen.tela, Screen.livre) = ((largura, altura), livre);
                toque.SetMode(modo);
                Relogio.Quadro();
                float escala = Math.Min(largura / 1920f, altura / 1080f), x = livre is { } l ? Math.Max(l.x, largura - l.xMax) : 0f, y = livre is { } a ? Math.Max(a.y, altura - a.yMax) : 0f;
                var area = new Rect(x, y, largura - 2f * x, altura - 2f * y);
                string onde = $"{largura}x{altura}, {modo}";
                foreach (var b in Toque["botoes"].Where(b => (string)b["modo"] == "" || (string)b["modo"] == modo))
                {
                    var face = toque.buttons.Single(t => t.action == (string)b["acao"]).face.rectTransform;
                    Confere(((Vector2)face.position - Centro(b, area, escala)).magnitude < 0.05f, $"{onde}: {b["acao"]} em {(Vector2)face.position}, e devia estar em {Centro(b, area, escala)}");
                    Perto(face.rect.width * face.lossyScale.x, (float)b["raio"] * 2.3 * escala, 0.05, $"{onde}: tamanho de {b["acao"]}");
                }
                for (int i = 0; i < 400; i++)
                {
                    var b = Toque["botoes"][sorteio.Next(Toque["botoes"].Count())];
                    var p = i % 4 == 0 ? new Vector2(sorteio.Next(largura), sorteio.Next(altura))
                        : Centro(b, area, escala) + new Vector2((float)(sorteio.NextDouble() - 0.5), (float)(sorteio.NextDouble() - 0.5)) * ((float)b["raio"] * 2.6f * escala);
                    var alvo = Dedo.EmCima(p);
                    Igual(alvo == null ? null : alvo.name, DaBase(p, modo, area, escala), $"{onde}: o que o toque em {p} acerta");
                }
                foreach (var b in Toque["botoes"])                                           // o meio do pedaço que é de dois botões
                    foreach (var c in Toque["botoes"].Where(c => c != b))
                    {
                        var (de, ate, soma) = (Centro(b, area, escala), Centro(c, area, escala), (float)b["raio"] + (float)c["raio"]);
                        var p = de + (ate - de) * ((float)b["raio"] / soma);
                        if ((ate - de).magnitude < soma * 1.15f * escala - 1f)
                            Igual(Dedo.EmCima(p)?.name, DaBase(p, modo, area, escala), $"{onde}: entre {b["acao"]} e {c["acao"]}");
                    }
            }
        (Screen.tela, Screen.livre) = ((1920, 1080), null);
        toque.SetMode("a_pe");
        Relogio.Quadro();
        Botoes(toque);
        Direcao(toque);
        Aparelho(toque);
        (Touchscreen.current, Gamepad.current) = (null, null);
        Relogio.Parar();
    }

    static Vector2 De(TouchControls toque, string acao) => toque.buttons.Single(b => b.action == acao).face.rectTransform.position;

    static void Botoes(TouchControls toque)
    {
        foreach (string acao in Toque["botoes"].Where(b => (bool)b["escondido"] != true && (string)b["modo"] != "volante").Select(b => (string)b["acao"]))
        {
            bool liga = Toque["ligam"].Any(l => (string)l == acao);
            Dedo.Encostar(1, De(toque, acao));
            Confere(Apertados.SequenceEqual(new[] { acao }), $"o botão {acao} apertou: {string.Join(", ", Apertados)}");
            Igual(toque.buttons.Single(b => b.action == acao).face.sprite.name, "botao_apertado", acao + ": desenho apertado");
            Dedo.Mover(1, new Vector2(900f, 540f));               // escorregar para fora não solta
            Igual(Vale(acao), 1f, acao + " com o dedo escorregando");
            Dedo.Soltar(1);
            Igual(Vale(acao), liga ? 1f : 0f, acao + " depois de soltar");
            if (liga)
            {
                Dedo.Encostar(1, De(toque, acao));
                Dedo.Soltar(1);
            }
            Confere(Apertados.Length == 0 && toque.buttons.All(b => b.face.sprite.name == "botao"), $"{acao}: ficou apertado: {string.Join(", ", Apertados)}");
        }

        // Dois dedos no mesmo botão: vale o último.
        Dedo.Encostar(1, De(toque, "jump"));
        Dedo.Encostar(2, De(toque, "jump"));
        Dedo.Soltar(1);
        Igual(Vale("jump"), 1f, "o botão com o segundo dedo ainda nele");
        Dedo.Soltar(2);
        Igual(Vale("jump"), 0f, "o botão sem dedo nenhum");

        // Entrar no carro com o dedo no botão: ele some e solta. O que estava ligado também desliga.
        Dedo.Encostar(1, De(toque, "sprint"));
        Dedo.Soltar(1);
        Dedo.Encostar(1, De(toque, "crouch"));
        toque.SetMode("volante");
        Confere(Apertados.Length == 0, "ao volante ficou apertado: " + string.Join(", ", Apertados));
        Dedo.Soltar(1);
        Dedo.Encostar(1, De(toque, "drive_accel"));
        Dedo.Encostar(2, De(toque, "drive_handbrake"));
        Confere(Apertados.SequenceEqual(new[] { "drive_accel", "drive_handbrake" }), "dois dedos: " + string.Join(", ", Apertados));
        toque.SetMode("a_pe");
        Dedo.Soltar(1);
        Dedo.Soltar(2);
        Confere(Apertados.Length == 0 && !toque.buttons.Single(b => b.action == "fire").gameObject.activeSelf, "a pé: ficou apertado, ou o botão de tiro apareceu sem arma");
        Confere(toque.buttons.All(b => b.face.sprite.name == "botao"), "a pé: botão com o desenho de apertado");
        Dedo.Encostar(1, De(toque, "sprint"));
        Dedo.Soltar(1);
        Confere(Apertados.SequenceEqual(new[] { "sprint" }), "de volta a pé, correr tinha de ligar no primeiro toque");
        Dedo.Encostar(1, De(toque, "sprint"));
        Dedo.Soltar(1);

        // Arma na mão: os botões dela aparecem, e o texto muda.
        toque.SetShown("jump", false);
        toque.SetShown("fire", true);
        toque.SetLabel("fire", "12");
        Dedo.Encostar(1, De(toque, "fire"));
        Confere(Apertados.SequenceEqual(new[] { "fire" }) && toque.buttons.Single(b => b.action == "fire").label.text == "12", "botão de tiro com a arma na mão");
        Dedo.Soltar(1);
        toque.SetMode("volante");
        Confere(!toque.buttons.Single(b => b.action == "fire").gameObject.activeSelf, "o botão de tiro ao volante");
        toque.SetMode("a_pe");
        toque.SetShown("fire", false);
        toque.SetShown("jump", true);
    }

    static void Direcao(TouchControls toque)
    {
        float raio = (float)Toque["direcional"]["raio"];
        var (casa, p) = ((Vector2)toque.stick.disc.rectTransform.position, new Vector2(300f, 700f));
        Confere((casa - new Vector2((float)Toque["direcional"]["centro"][0], -(float)Toque["direcional"]["centro"][1])).magnitude < 0.01f, $"o direcional descansa em {casa}");
        Dedo.Encostar(1, p);
        Confere(((Vector2)toque.stick.disc.rectTransform.position - p).magnitude < 0.01f && Direcional.magnitude == 0f && toque.stick.knob.enabled, "o direcional não nasceu embaixo do dedo");
        Dedo.Mover(1, p + new Vector2(0f, raio * 0.04f));
        Confere(Direcional.magnitude == 0f, "o tremor do dedo já anda");
        Dedo.Mover(1, p + new Vector2(raio * 0.07f, 0f));
        Perto(Direcional.x, 0.07, 1e-3, "o direcional espera o dedo andar muito para começar");
        Dedo.Mover(1, p + new Vector2(raio * 0.5f, 0f));
        Perto(Direcional.x, 0.5, 1e-3, "direcional a meio caminho");
        Dedo.Mover(1, p + new Vector2(0f, raio * 3f));
        Confere(Math.Abs(Direcional.y - 1f) < 1e-3 && Math.Abs(toque.stick.knob.rectTransform.anchoredPosition.y - raio) < 0.1f, $"o direcional passa do máximo: {Direcional}");

        // O dedo que chega depois do lado esquerdo é da câmera, como na base; e cada um solta o seu.
        toque.TakeLook();
        Dedo.Encostar(2, new Vector2(100f, 500f));
        Dedo.Mover(2, new Vector2(105f, 500f));
        Perto(toque.TakeLook().x, 5.0, 1e-3, "a câmera espera o dedo andar muito para começar");
        Dedo.Mover(2, new Vector2(145f, 500f));
        Dedo.Encostar(3, new Vector2(1000f, 500f));
        Dedo.Mover(3, new Vector2(1500f, 500f));
        Perto(toque.TakeLook().x, 40.0, 1e-3, "o primeiro dedo da câmera, com outro atrapalhando");
        Dedo.Soltar(2);
        Dedo.Soltar(3);
        Perto(Direcional.y, 1.0, 1e-3, "o direcional depois que os outros dedos saíram");

        // A câmera solta anda e vira com os dedos.
        var olho = Camera.main.transform;
        void Olho(float giro)
        {
            olho.gameObject.SetActive(false);
            olho.SetPositionAndRotation(Vector3.zero, Quaternion.Euler(0f, giro, 0f));
            olho.gameObject.SetActive(true);
        }
        Olho(0f);
        for (int i = 0; i < 60; i++)
            Relogio.Quadro();
        Perto(olho.position.z, 8.0, 0.05, "um segundo com o direcional para a frente");
        Dedo.Soltar(1);
        Confere(Direcional.magnitude == 0f && ((Vector2)toque.stick.disc.rectTransform.position - casa).magnitude < 0.01f && !toque.stick.knob.enabled, "soltei o direcional, e ele não voltou");
        Relogio.Quadro();
        Olho(0f);
        Dedo.Encostar(1, new Vector2(1200f, 500f));
        Dedo.Mover(1, new Vector2(1300f, 550f));
        Relogio.Quadro();
        Dedo.Soltar(1);
        Perto(olho.eulerAngles.y, 12.0, 0.05, "cem pontos para a direita");
        Confere(olho.forward.y > 0.05f, "dedo para cima olha para cima");
        Relogio.Quadro();
        Perto(olho.eulerAngles.y, 12.0, 0.05, "a câmera parada depois do dedo");

        // Ninguém lia a câmera (um menu aberto): o dedo que andou nesse tempo não vira tranco depois.
        var voo = olho.GetComponent<FlyCamera>();
        voo.enabled = false;
        Dedo.Encostar(1, new Vector2(1000f, 500f));
        Dedo.Mover(1, new Vector2(1400f, 500f));
        for (int i = 0; i < 5; i++)
            Relogio.Quadro();
        Dedo.Mover(1, new Vector2(1410f, 500f));
        Perto(toque.TakeLook().x, 10.0, 1e-3, "o que sobrou do menu");
        Dedo.Soltar(1);
        voo.enabled = true;
        (Screen.tela, Screen.livre) = ((1280, 720), null);
        Relogio.Quadro();
        toque.TakeLook();
        Dedo.Encostar(1, new Vector2(800f, 300f));
        Dedo.Mover(1, new Vector2(900f, 300f));
        Perto(toque.TakeLook().x, 150.0, 1e-2, "numa tela menor, o mesmo pedaço da tela vira o mesmo tanto");
        Dedo.Soltar(1);
        (Screen.tela, Screen.livre) = ((1920, 1080), null);
    }

    static void Aparelho(TouchControls toque)
    {
        // Conversa e cinemática: tudo solta e nada mais pega, até voltar.
        Dedo.Encostar(1, new Vector2(300f, 300f));
        Dedo.Mover(1, new Vector2(300f, 500f));
        Dedo.Encostar(2, De(toque, "sprint"));
        Dedo.Encostar(3, De(toque, "crouch"));
        Confere(Direcional.y > 0.99f && Apertados.SequenceEqual(new[] { "crouch", "sprint" }), $"antes da cinemática: direcional {Direcional}, {string.Join(", ", Apertados)}");
        toque.SetHidden(true);
        Confere(Apertados.Length == 0 && Direcional.magnitude == 0f && toque.group.alpha == 0f, "na cinemática ficou apertado: " + string.Join(", ", Apertados));
        Dedo.Mover(1, new Vector2(300f, 600f));
        Confere(Direcional.magnitude == 0f, "o dedo de antes da cinemática ainda anda");
        Confere(Dedo.EmCima(De(toque, "jump")) == null, "os botões invisíveis ainda pegam o toque");
        toque.SetHidden(false);
        Dedo.Encostar(4, new Vector2(200f, 400f));
        Dedo.Mover(4, new Vector2(200f, 600f));
        for (int i = 1; i <= 3; i++)
            Dedo.Soltar(i);                                       // os de antes da cinemática só saem agora
        Confere(Direcional.y > 0.99f, "um dedo de antes da cinemática soltou o direcional de outro");
        Dedo.Soltar(4);
        Dedo.Encostar(1, De(toque, "jump"));
        Confere(Apertados.SequenceEqual(new[] { "jump" }) && Direcional.magnitude == 0f, "depois da cinemática os botões não voltaram");

        // Desligar e ligar tudo: solta, o aparelho sai e volta, sem registrar outra vez.
        var desenho = InputSystem.LoadLayout("UcsTouch");
        toque.gameObject.SetActive(false);
        Confere(TouchControls.Current == null && InputSystem.ligados.Count == 0, "desligada, a tela de toque deixou o aparelho para trás");
        toque.gameObject.SetActive(true);
        Relogio.Quadro();
        Confere(TouchControls.Current == toque && InputSystem.ligados.Count == 1 && Apertados.Length == 0, "ligada de novo, a tela de toque não voltou");
        Confere(ReferenceEquals(InputSystem.LoadLayout("UcsTouch"), desenho), "registrou o mesmo aparelho outra vez, e trocaria o que está em uso");
        Dedo.Soltar(1);
        Dedo.Encostar(1, De(toque, "interact"));
        Confere(Apertados.SequenceEqual(new[] { "interact" }), "ligada de novo, os botões não pegam");
        Dedo.Soltar(1);
        toque.always = true;
        Touchscreen.current = null;
        Relogio.Quadro();
        Confere(toque.area.activeInHierarchy, "`always` não mostra a tela de toque no computador");
        toque.always = false;
        Relogio.Quadro();
        Confere(!toque.area.activeInHierarchy, "sem tela de toque, ela tinha de sumir");
        SemErros("a tela de toque");
    }

    // --- estragado ---

    /// <summary>O que o Input System ou a Unity não aceitam tem de aparecer no relatório, e não calado.</summary>
    public static void ComDefeito()
    {
        Defeitos.ligados.Add("acoes");
        Menu.Preparar();
        Confere(Relatorio("preparo.txt").Any(l => l.StartsWith("ERRO") && l.Contains("entrou com 0 ações")), "ações vazias: " + string.Join(" | ", Relatorio("preparo.txt").Take(3)));
        Defeitos.ligados.Clear();
        Defeitos.ligados.Add("desenho");
        var fora = new UCS.Ferramentas.Relatorio();
        string texto = "";
        try { UCS.Ferramentas.Toque.Prefab(new Pacote(pasta), fora); } catch (Erro erro) { texto = erro.Message; }
        Confere(texto.Contains("não entrou como desenho de interface"), "imagem de botão que não entrou: " + texto);
        Defeitos.ligados.Clear();
        UCS.Ferramentas.Toque.Prefab(new Pacote(pasta), fora);
        Confere(fora.certos == 1 && Achar<GameObject>(PREFAB) != null, "consertada a imagem, o prefab não nasceu");
        Debug.erros.Clear();
        EditorApplication.saida = null;
    }
}
