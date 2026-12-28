using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEngine.InputSystem;

namespace UCS.Ferramentas
{
    /// <summary>
    /// As ações da base no formato do Input System: um mapa por modo, com as teclas, os botões do controle e o toque de cada uma.
    /// O arquivo é seu: rodar de novo só acrescenta a ação que a base ganhou, e não mexe nas que já estão nele.
    /// </summary>
    public static class Comandos
    {
        public const string Arquivo = Pacote.Raiz + "/UCS.inputactions", SEMPRE = "geral";
        const string TECLADO = "Teclado", CONTROLE = "Controle", TOQUE = "Toque", DEDO = "<Touchscreen>/primaryTouch/press";

        // o nome neutro da base → o do Input System; letra, número e F1 em diante só passam para minúscula
        static readonly Dictionary<string, string> nomes = new Dictionary<string, string>
        {
            ["tecla:Up"] = "upArrow", ["tecla:Down"] = "downArrow", ["tecla:Left"] = "leftArrow", ["tecla:Right"] = "rightArrow",
            ["tecla:Escape"] = "escape", ["tecla:Tab"] = "tab", ["tecla:Space"] = "space", ["tecla:Enter"] = "enter", ["tecla:Shift"] = "shift",
            ["tecla:Ctrl"] = "ctrl", ["tecla:Alt"] = "alt", ["tecla:PageUp"] = "pageUp", ["tecla:PageDown"] = "pageDown", ["tecla:Equal"] = "equals",
            ["tecla:Minus"] = "minus", ["tecla:Kp Add"] = "numpadPlus", ["tecla:Kp Subtract"] = "numpadMinus",
            ["mouse:LEFT"] = "leftButton", ["mouse:RIGHT"] = "rightButton", ["mouse:WHEEL_UP"] = "scroll/up", ["mouse:WHEEL_DOWN"] = "scroll/down",
            ["controle:A"] = "buttonSouth", ["controle:B"] = "buttonEast", ["controle:X"] = "buttonWest", ["controle:Y"] = "buttonNorth",
            ["controle:BACK"] = "select", ["controle:START"] = "start", ["controle:L3"] = "leftStickPress", ["controle:R3"] = "rightStickPress",
            ["controle:LB"] = "leftShoulder", ["controle:RB"] = "rightShoulder", ["controle:LT"] = "leftTrigger", ["controle:RT"] = "rightTrigger",
            ["controle:DPAD_UP"] = "dpad/up", ["controle:DPAD_DOWN"] = "dpad/down", ["controle:DPAD_LEFT"] = "dpad/left",
            ["controle:DPAD_RIGHT"] = "dpad/right", ["controle:LX-"] = "leftStick/left", ["controle:LX+"] = "leftStick/right",
            ["controle:LY-"] = "leftStick/up", ["controle:LY+"] = "leftStick/down", ["controle:RX-"] = "rightStick/left",
            ["controle:RX+"] = "rightStick/right", ["controle:RY-"] = "rightStick/up", ["controle:RY+"] = "rightStick/down",
        };

        // quatro ações de direção viram uma de duas medidas: move_forward, move_back, move_left e move_right são o `move`
        static readonly (string lado, string[] fins)[] LADOS =
        {
            ("up", new[] { "_forward", "_up" }), ("down", new[] { "_back", "_down" }), ("left", new[] { "_left" }), ("right", new[] { "_right" }),
        };

        public static void Gravar(Pacote livro, Relatorio fora)
        {
            var certo = DaBase(livro.Controles);
            if (File.Exists(Arquivo))
            {
                var seu = JObject.Parse(File.ReadAllText(Arquivo));
                var novas = Acrescentar(seu, certo);
                if (novas.Count == 0)
                {
                    fora.iguais++;
                    return;
                }
                fora.Aviso("comandos", $"a base ganhou ações, que entraram em {Arquivo}: {string.Join(", ", novas)}");
                certo = seu;
            }
            File.WriteAllText(Arquivo, certo.ToString(Formatting.Indented) + "\n");
            AssetDatabase.ImportAsset(Arquivo);
            var lido = AssetDatabase.LoadAssetAtPath<InputActionAsset>(Arquivo);
            int devia = certo["maps"].Sum(m => m["actions"].Count()), tem = lido == null ? 0 : lido.actionMaps.Sum(m => m.actions.Count);
            if (tem == devia)
                fora.certos++;
            else
                fora.Erro("comandos", $"{Arquivo} entrou com {tem} ações, e devia ter {devia}");
        }

        /// <summary>O que falta no arquivo que já existe: os mapas e as ações, com as ligações delas. Devolve os nomes.</summary>
        static List<string> Acrescentar(JObject seu, JObject certo)
        {
            var novas = new List<string>();
            JToken Achar(JToken onde, JToken qual) => onde.FirstOrDefault(o => (string)o["id"] == (string)qual["id"] || (string)o["name"] == (string)qual["name"]);
            foreach (var mapa in certo["maps"])
            {
                var meu = Achar(seu["maps"], mapa);
                if (meu == null)
                {
                    ((JArray)seu["maps"]).Add(meu = mapa.DeepClone());
                    novas.AddRange(meu["actions"].Select(a => (string)a["name"]));
                    continue;
                }
                foreach (var acao in mapa["actions"].Where(a => Achar(meu["actions"], a) == null))
                {
                    novas.Add((string)acao["name"]);
                    ((JArray)meu["actions"]).Add(acao.DeepClone());
                    foreach (var ligacao in mapa["bindings"].Where(b => (string)b["action"] == (string)acao["name"]))
                        ((JArray)meu["bindings"]).Add(ligacao.DeepClone());
                }
            }
            return novas;
        }

        // --- o que a base diz, no formato do Input System ---

        static JObject DaBase(Controles c)
        {
            var mapas = new JArray();
            foreach (var modo in c.acoes.GroupBy(a => a.modo == "" ? SEMPRE : a.modo))
            {
                var (acoes, ligacoes) = (new JArray(), new JArray());
                var direcoes = Direcoes(modo);
                foreach (var d in direcoes)
                {
                    acoes.Add(NovaAcao(modo.Key, d.Key, "Value", "Vector2"));
                    Direcao(ligacoes, modo.Key, d.Key, d.Value);
                }
                foreach (var a in modo.Where(a => !direcoes.Values.Any(d => d.ContainsValue(a))))
                {
                    // pedal vale pelo quanto se aperta, e conta se já estava apertado ao entrar no carro; o resto é apertou ou não
                    bool pedal = a.modo == "volante" && (a.entradas.Contains("controle:LT") || a.entradas.Contains("controle:RT"));
                    acoes.Add(NovaAcao(modo.Key, a.id, pedal ? "Value" : "Button", pedal ? "Axis" : "Button"));
                    foreach (string e in a.entradas)
                        ligacoes.Add(NovaLigacao(modo.Key, a.id, Caminho(e)));
                    if (c.toque.botoes.Any(b => b.acao == a.id))
                        ligacoes.Add(NovaLigacao(modo.Key, a.id, $"<{TouchControls.DEVICE}>/{a.id}"));
                    if (c.toque.qualquer_lugar.Contains(a.id))
                        ligacoes.Add(NovaLigacao(modo.Key, a.id, DEDO));
                }
                mapas.Add(new JObject { ["name"] = modo.Key, ["id"] = Id(modo.Key), ["actions"] = acoes, ["bindings"] = ligacoes });
            }
            return new JObject
            {
                ["version"] = 1, ["name"] = "UCS", ["maps"] = mapas,
                ["controlSchemes"] = new JArray(Aparelhos(TECLADO, "Keyboard", "Mouse"), Aparelhos(CONTROLE, "Gamepad"),
                    Aparelhos(TOQUE, TouchControls.DEVICE, "Touchscreen")),
            };
        }

        /// <summary>Um jeito de jogar: o primeiro aparelho tem de estar ligado, os outros podem faltar.</summary>
        static JObject Aparelhos(string nome, params string[] quais) => new JObject
        {
            ["name"] = nome, ["bindingGroup"] = nome,
            ["devices"] = new JArray(quais.Select((q, i) => new JObject { ["devicePath"] = $"<{q}>", ["isOptional"] = i > 0, ["isOR"] = false })),
        };

        /// <summary>As ações que formam direção: `move` → { up: move_forward, down: move_back, … }.</summary>
        static Dictionary<string, Dictionary<string, Acao>> Direcoes(IEnumerable<Acao> acoes)
        {
            var fora = new Dictionary<string, Dictionary<string, Acao>>();
            foreach (var a in acoes)
                foreach (var (lado, fins) in LADOS)
                    foreach (string fim in fins.Where(a.id.EndsWith))
                    {
                        string nome = a.id.Substring(0, a.id.Length - fim.Length);
                        if (!fora.TryGetValue(nome, out var lados))
                            fora[nome] = lados = new Dictionary<string, Acao>();
                        lados[lado] = a;
                    }
            return fora.Where(d => d.Value.Count == LADOS.Length).ToDictionary(d => d.Key, d => d.Value);
        }

        /// <summary>As teclas, de quatro em quatro (WASD, depois as setas), o direcional do controle e, no `move`, o da tela.</summary>
        static void Direcao(JArray ligacoes, string mapa, string nome, Dictionary<string, Acao> lados)
        {
            string[] Teclas(string lado) => lados[lado].entradas.Where(e => e.StartsWith("tecla:")).ToArray();
            string[] Hastes(string lado) => lados[lado].entradas.Where(e => e.StartsWith("controle:")).Select(Caminho).ToArray();
            int jogos = Teclas("up").Length;
            string haste = Hastes("up").Select(h => h.Substring(0, h.LastIndexOf('/'))).FirstOrDefault();
            if (LADOS.Any(l => Teclas(l.lado).Length != jogos || !Hastes(l.lado).SequenceEqual(new[] { $"{haste}/{l.lado}" })))
                throw new Erro($"as quatro direções de `{nome}` não usam o mesmo direcional ou o mesmo número de teclas: veja Editor/Comandos.cs");
            for (int i = 0; i < jogos; i++)
            {
                ligacoes.Add(NovaLigacao(mapa, nome, "2DVector", $"teclas {i + 1}", composta: true));
                foreach (var (lado, _) in LADOS)
                    ligacoes.Add(NovaLigacao(mapa, nome, Caminho(Teclas(lado)[i]), lado, parte: true));
            }
            ligacoes.Add(NovaLigacao(mapa, nome, haste));
            if (nome == TouchControls.STICK)
                ligacoes.Add(NovaLigacao(mapa, nome, $"<{TouchControls.DEVICE}>/{nome}"));
        }

        static string Caminho(string entrada)
        {
            string aparelho = entrada.StartsWith("tecla:") ? "<Keyboard>/" : entrada.StartsWith("mouse:") ? "<Mouse>/" : "<Gamepad>/";
            if (nomes.TryGetValue(entrada, out string nome))
                return aparelho + nome;
            if (Regex.IsMatch(entrada, "^tecla:([A-Z0-9]|F[0-9]{1,2})$"))
                return aparelho + entrada.Substring(6).ToLowerInvariant();
            if (Regex.IsMatch(entrada, "^tecla:Kp [0-9]$"))
                return aparelho + "numpad" + entrada.Substring(9);
            throw new Erro($"a base usa `{entrada}`, que ainda não tem nome aqui: acrescente em Editor/Comandos.cs");
        }

        static JObject NovaAcao(string mapa, string nome, string tipo, string controle) => new JObject
        {
            ["name"] = nome, ["type"] = tipo, ["id"] = Id(mapa, nome), ["expectedControlType"] = controle, ["processors"] = "", ["interactions"] = "",
            ["initialStateCheck"] = tipo == "Value",
        };

        static JObject NovaLigacao(string mapa, string acao, string caminho, string nome = "", bool composta = false, bool parte = false) => new JObject
        {
            ["name"] = nome, ["id"] = Id(mapa, acao, nome, caminho), ["path"] = caminho, ["interactions"] = "", ["processors"] = "",
            ["groups"] = composta ? "" : caminho.StartsWith("<Gamepad>") ? CONTROLE : Regex.IsMatch(caminho, "^<(Keyboard|Mouse)>") ? TECLADO : TOQUE,
            ["action"] = acao, ["isComposite"] = composta, ["isPartOfComposite"] = parte,
        };

        /// <summary>Sempre o mesmo para o mesmo nome: quem aponta para a ação não a perde se o arquivo nascer de novo.</summary>
        static string Id(params string[] partes)
        {
            using var md5 = MD5.Create();
            return new Guid(md5.ComputeHash(Encoding.UTF8.GetBytes("ucs/" + string.Join("/", partes)))).ToString();
        }
    }
}
