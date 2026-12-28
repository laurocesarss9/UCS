using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace UCS.Ferramentas
{
    /// <summary>O que está errado no pedido ou no pacote, e não no programa: aparece como uma linha, sem pilha de chamadas.</summary>
    public sealed class Erro : Exception
    {
        public Erro(string texto) : base(texto) { }
    }

    // O que há em pacote.json e mapa.json. Os nomes dos campos são os dos arquivos.
    public sealed class Caixa { public float[] min, max; }
    public sealed class Arquivo { public string arquivo, preparo; public Caixa caixa; }
    public sealed class Letreiro { public string texto = "", cor = "ffffff", campo = ""; public float largura, altura; public float[] pos, olha; }
    public sealed class Acabamento
    {
        public string nome, cor;
        public float aspereza, metal;
        public bool transparente, dois_lados, cor_do_vertice, sem_filtro;
        public Dictionary<string, string> texturas;
    }
    public sealed class Textura { public string nome, arquivo, tipo; public bool srgb, repete; }
    public sealed class Som { public string id, nome, arquivo, uso; public bool ciclo; }
    public sealed class Osso { public string osso, unity; }
    public sealed class Recurso
    {
        public string id, nome, categoria, tipo;
        public Arquivo[] arquivos;
        public Dictionary<string, string> materiais;      // nome na malha → material do pacote
        public int niveis, colisao;
        public int[] triangulos;
        public Letreiro[] letreiros = Array.Empty<Letreiro>();
        public float segundos, velocidade;                // o passo não escorrega nesta velocidade (m/s)
        public bool ciclo, sempre_carregado;
        public string Fonte => arquivos[0].arquivo;
    }

    public sealed class Ladrilho { public int coluna, linha; public string arquivo, cobertura; public float[] local; }
    public sealed class Camada { public string nome, cor; }
    public sealed class Relevo { public int lado; public float[] tamanho; public Camada[] camadas; public Ladrilho[] ladrilhos; public float[][][] bocas; }
    public sealed class Celula { public string id, camada; public float[] pos; }
    public sealed class Lugar { public float[] pos; public float giro; }
    public sealed class Tomada { public string id, nome, clima; public float hora, segundos; public float[][] camera, olhar; }
    public sealed class Cenas { public float aquecer_s, campo_de_visao; public Tomada[] lista; }
    public sealed class Perfil
    {
        public string id, nome;
        public int quadros, sombra_px, cascatas, msaa;
        public float escala, sombra_m, carregar_m, soltar_m, detalhe, gente, carros;
    }
    public sealed class Acao { public string id, modo; public string[] entradas; }
    public sealed class Botao { public string acao, texto, canto, cor, modo; public float[] pos; public float raio; public bool escondido; }
    public sealed class Direcional { public float[] centro; public float raio, manete, lado; }
    public sealed class TelaDeToque { public float[] tela; public Direcional direcional; public string[] ligam, qualquer_lugar; public Botao[] botoes; }
    public sealed class Controles { public Acao[] acoes; public TelaDeToque toque; }
    public sealed class Colocacao
    {
        public float[] pos;
        public float giro, escala = 1f;
        public string id = "", cor = "";
        public bool escondido;
        [JsonExtensionData] public Dictionary<string, JToken> textos = new Dictionary<string, JToken>();
    }
    public sealed class Mapa
    {
        public float celula, agua;
        public Relevo relevo;
        public Dictionary<string, Colocacao[]> colocacoes;
        public Celula[] celulas;
        public Lugar inicio;
        public Cenas cenas;
        public Perfil[] perfis;
        public Controles controles;
    }

    /// <summary>O que vai numa cena: as malhas de célula e as peças da biblioteca que ficam ali.</summary>
    public sealed class Pedaco
    {
        public string nome;
        public int x, z;
        public readonly List<Celula> malhas = new List<Celula>();
        public readonly List<(Recurso recurso, Colocacao lugar)> pecas = new List<(Recurso, Colocacao)>();
    }

    /// <summary>
    /// Lê o pacote que `ucs recursos-exportar` e `ucs recursos-mapa` gravam e decide o que importar e onde cada coisa vai.
    /// É conta pura, sem nada do editor: o ensaio a confere sem a Unity.
    /// </summary>
    public sealed class Pacote
    {
        public const string Raiz = "Assets/UCS";

        sealed class Conteudo
        {
            public Recurso[] recursos;
            public Dictionary<string, Acabamento> materiais;
            public Textura[] texturas;
            public Som[] audio;
            public Osso[] ossos;
        }

        public readonly string pasta;
        public readonly Dictionary<string, Recurso> recursos;
        public readonly Dictionary<string, Acabamento> materiais;
        public readonly Dictionary<string, Textura> texturas;
        public readonly Som[] audio;
        public readonly Osso[] ossos;
        Mapa mapa;

        public Pacote(string pasta)
        {
            this.pasta = pasta;
            var c = Ler<Conteudo>("pacote.json", "ucs recursos-exportar --engines unity");
            recursos = c.recursos.ToDictionary(r => r.id);
            materiais = c.materiais;
            texturas = c.texturas.ToDictionary(t => t.nome);
            audio = c.audio;
            ossos = c.ossos;
        }

        public Mapa Mapa => mapa ??= Ler<Mapa>("mapa.json", "ucs recursos-mapa --engines unity");
        public Controles Controles => Mapa.controles ?? throw new Erro("este pacote é de antes dos comandos: na base, ucs recursos-mapa --engines unity");

        T Ler<T>(string nome, string comando)
        {
            string arquivo = Path.Combine(pasta, nome);
            if (!File.Exists(arquivo))
                throw new Erro($"não achei {arquivo}. Na pasta da base do jogo: {comando}, e depois ucs projeto unity <esta pasta>");
            var d = JObject.Parse(File.ReadAllText(arquivo));
            if ((string)d["engine"] != "unity")
                throw new Erro($"{arquivo} é o pacote da {d["engine"]}, não o da Unity");
            return d.ToObject<T>();
        }

        // --- o que importar ---

        /// <summary>
        /// Os recursos pedidos por ID ou por categoria; sem pedido, todos. Os movimentos usam o avatar do `manequim`, que por isso
        /// vem junto.
        /// </summary>
        public List<Recurso> Escolher(IReadOnlyCollection<string> pedidos)
        {
            var conhecidos = new HashSet<string>(recursos.Keys.Concat(recursos.Values.Select(r => r.categoria)));
            var errados = pedidos.Where(p => !conhecidos.Contains(p)).ToArray();
            if (errados.Length > 0)
                throw new Erro("não há no pacote: " + string.Join(", ", errados));
            var certos = recursos.Values.Where(r => pedidos.Count == 0 || pedidos.Contains(r.id) || pedidos.Contains(r.categoria)).ToList();
            if (certos.Any(r => r.tipo == "movimento"))
            {
                if (!recursos.TryGetValue("manequim", out var manequim))
                    throw new Erro("o pacote tem movimentos, mas não tem o `manequim`, de onde sai o avatar");
                if (!certos.Contains(manequim))
                    certos.Add(manequim);
            }
            return certos;
        }

        public string Destino(Recurso r) => $"{Raiz}/{r.Fonte}";
        public static string DestinoDoMaterial(string id) => $"{Raiz}/materiais/{id}.mat";

        public List<string> MateriaisDe(IEnumerable<Recurso> lista) =>
            lista.SelectMany(r => r.materiais.Values).Where(materiais.ContainsKey).Distinct().OrderBy(m => m, StringComparer.Ordinal).ToList();

        public List<Textura> TexturasDe(IEnumerable<string> lista) =>
            lista.SelectMany(m => materiais[m].texturas.Values).Distinct().OrderBy(t => t, StringComparer.Ordinal).Select(t => texturas[t]).ToList();

        /// <summary>As paletas: cada cor é um quadradinho, e misturar com o vizinho mancha a peça.</summary>
        public HashSet<string> Paletas() =>
            new HashSet<string>(materiais.Values.Where(m => m.sem_filtro).SelectMany(m => m.texturas.Values));

        /// <summary>Muda quando o arquivo ou o que se faz com ele muda: é por ela que a segunda importação pula o que está igual.</summary>
        public string Assinatura(string arquivo, string receita)
        {
            using var sha = SHA1.Create();
            byte[] texto = Encoding.UTF8.GetBytes(receita), dados = arquivo == null ? Array.Empty<byte>() : File.ReadAllBytes(Path.Combine(pasta, arquivo));
            sha.TransformBlock(texto, 0, texto.Length, null, 0);
            sha.TransformFinalBlock(dados, 0, dados.Length);
            return "ucs:" + string.Concat(sha.Hash.Select(b => b.ToString("x2")));
        }

        // --- a cidade ---

        /// <summary>
        /// O mapa cortado nos quadrados em que o jogo carrega o detalhe, uma cena cada um. Em volta de um ponto, entram inteiros os
        /// que o círculo toca.
        /// </summary>
        public List<Pedaco> Pedacos((float x, float z)? centro = null, float raio = 0f)
        {
            var fora = new SortedDictionary<(int, int), Pedaco>();
            Pedaco Em(float[] pos)
            {
                int x = Quadrado(pos[0]), z = Quadrado(-pos[2]);
                if (!fora.TryGetValue((x, z), out var p))
                    fora[(x, z)] = p = new Pedaco { nome = $"detalhe_{Numero(x)}_{Numero(z)}", x = x, z = z };
                return p;
            }
            foreach (var c in Mapa.celulas.Where(c => c.camada == "detalhe"))
                Em(c.pos).malhas.Add(c);
            foreach (var par in Mapa.colocacoes.Where(p => !recursos[p.Key].sempre_carregado))
                foreach (var c in par.Value.Where(c => !c.escondido))
                    Em(c.pos).pecas.Add((recursos[par.Key], c));
            return fora.Values.Where(p => Toca(p.x, p.z, centro, raio)).ToList();
        }

        /// <summary>O que se vê de longe e fica sempre na memória: rua, morro, prédio, guindaste e navio.</summary>
        public Pedaco Fundo((float x, float z)? centro = null, float raio = 0f)
        {
            var fora = new Pedaco { nome = "Cidade" };
            bool Perto(float[] pos) => Toca(Quadrado(pos[0]), Quadrado(-pos[2]), centro, raio);
            fora.malhas.AddRange(Mapa.celulas.Where(c => c.camada == "base" && Perto(c.pos)));
            foreach (var par in Mapa.colocacoes.Where(p => recursos[p.Key].sempre_carregado))
                fora.pecas.AddRange(par.Value.Where(c => !c.escondido && Perto(c.pos)).Select(c => (recursos[par.Key], c)));
            return fora;
        }

        /// <summary>Carro da história: quem o põe na rua é a missão.</summary>
        public List<string> Escondidos() =>
            Mapa.colocacoes.SelectMany(p => p.Value.Where(c => c.escondido).Select(c => c.id == "" ? p.Key : c.id)).ToList();

        /// <summary>O texto de uma placa: o que a colocação trouxe ou, sem ele, o de fábrica.</summary>
        public static string TextoDe(Letreiro l, Colocacao c) =>
            (c.textos.TryGetValue(l.campo, out var t) ? t.ToString() : l.texto).ToUpperInvariant();

        /// <summary>Um ponto dito como na base do jogo (x leste, z sul, em metros), nos eixos da Unity.</summary>
        public static (float x, float z) DoJogo(float x, float z) => (x, -z);

        static string Numero(int n) => n < 0 ? $"m{-n}" : n.ToString();

        int Quadrado(float metros) => (int)Math.Floor(metros / Mapa.celula);

        bool Toca(int x, int z, (float x, float z)? centro, float raio) =>
            centro == null || CellStreamer.Distance(x, z, Mapa.celula, centro.Value.x, centro.Value.z) <= raio;
    }
}
