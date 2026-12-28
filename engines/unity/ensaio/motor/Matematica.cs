// Imitação da Unity, escrita aqui para o ensaio: só o que os scripts do pacote usam. Os nomes são os da documentação pública;
// nada foi copiado dos fontes da Unity. Nesta parte, as contas: eixos da mão esquerda, y para cima, ângulos em graus.
using System;

namespace UnityEngine
{
    public static class Mathf
    {
        public const float Deg2Rad = (float)(Math.PI / 180.0), Rad2Deg = (float)(180.0 / Math.PI), PI = (float)Math.PI;
        public static float Abs(float v) => Math.Abs(v);
        public static float Min(float a, float b) => Math.Min(a, b);
        public static float Max(float a, float b) => Math.Max(a, b);
        public static int Min(int a, int b) => Math.Min(a, b);
        public static int Max(int a, int b) => Math.Max(a, b);
        public static float Clamp(float v, float min, float max) => Math.Min(max, Math.Max(min, v));
        public static int Clamp(int v, int min, int max) => Math.Min(max, Math.Max(min, v));
        public static float Clamp01(float v) => Clamp(v, 0f, 1f);
        public static float Tan(float v) => (float)Math.Tan(v);
        public static float Sin(float v) => (float)Math.Sin(v);
        public static float Cos(float v) => (float)Math.Cos(v);
        public static float Sqrt(float v) => (float)Math.Sqrt(v);
        public static float Lerp(float a, float b, float k) => a + (b - a) * Clamp01(k);
        public static float InverseLerp(float a, float b, float v) => a == b ? 0f : Clamp01((v - a) / (b - a));
        public static float SmoothStep(float a, float b, float k) => a + (b - a) * Clamp01(k) * Clamp01(k) * (3f - 2f * Clamp01(k));
        public static int FloorToInt(float v) => (int)Math.Floor(v);
        public static int CeilToInt(float v) => (int)Math.Ceiling(v);
        public static int RoundToInt(float v) => (int)Math.Round(v);
        public static bool Approximately(float a, float b) => Math.Abs(a - b) < 1e-5f;
    }

    public struct Vector2
    {
        public float x, y;
        public Vector2(float x, float y) { this.x = x; this.y = y; }
        public static Vector2 zero => default;
        public static Vector2 one => new Vector2(1f, 1f);
        public float magnitude => Mathf.Sqrt(x * x + y * y);
        public static Vector2 operator +(Vector2 a, Vector2 b) => new Vector2(a.x + b.x, a.y + b.y);
        public static Vector2 operator -(Vector2 a, Vector2 b) => new Vector2(a.x - b.x, a.y - b.y);
        public static Vector2 operator *(Vector2 a, float k) => new Vector2(a.x * k, a.y * k);
        public static Vector2 operator /(Vector2 a, float k) => new Vector2(a.x / k, a.y / k);
        public static Vector2 Scale(Vector2 a, Vector2 b) => new Vector2(a.x * b.x, a.y * b.y);
        public static Vector2 ClampMagnitude(Vector2 v, float max) => v.magnitude > max ? v * (max / v.magnitude) : v;
        public static implicit operator Vector2(Vector3 v) => new Vector2(v.x, v.y);
        public static implicit operator Vector3(Vector2 v) => new Vector3(v.x, v.y, 0f);
        public override string ToString() => $"({x:0.00}, {y:0.00})";
    }

    public struct Vector3 : IEquatable<Vector3>
    {
        public float x, y, z;
        public Vector3(float x, float y, float z) { this.x = x; this.y = y; this.z = z; }
        public float this[int i] => i == 0 ? x : i == 1 ? y : z;
        public static Vector3 zero => default;
        public static Vector3 one => new Vector3(1f, 1f, 1f);
        public static Vector3 up => new Vector3(0f, 1f, 0f);
        public static Vector3 forward => new Vector3(0f, 0f, 1f);
        public static Vector3 positiveInfinity => one * float.PositiveInfinity;
        public static Vector3 negativeInfinity => one * float.NegativeInfinity;
        public float magnitude => Mathf.Sqrt(x * x + y * y + z * z);
        public Vector3 normalized => magnitude > 1e-9f ? this * (1f / magnitude) : zero;
        public static Vector3 operator +(Vector3 a, Vector3 b) => new Vector3(a.x + b.x, a.y + b.y, a.z + b.z);
        public static Vector3 operator -(Vector3 a, Vector3 b) => new Vector3(a.x - b.x, a.y - b.y, a.z - b.z);
        public static Vector3 operator -(Vector3 a) => new Vector3(-a.x, -a.y, -a.z);
        public static Vector3 operator *(Vector3 a, float k) => new Vector3(a.x * k, a.y * k, a.z * k);
        public static Vector3 operator *(float k, Vector3 a) => a * k;
        public static bool operator ==(Vector3 a, Vector3 b) => (a - b).magnitude < 1e-5f;
        public static bool operator !=(Vector3 a, Vector3 b) => !(a == b);
        public static Vector3 Min(Vector3 a, Vector3 b) => new Vector3(Math.Min(a.x, b.x), Math.Min(a.y, b.y), Math.Min(a.z, b.z));
        public static Vector3 Max(Vector3 a, Vector3 b) => new Vector3(Math.Max(a.x, b.x), Math.Max(a.y, b.y), Math.Max(a.z, b.z));
        public static Vector3 Scale(Vector3 a, Vector3 b) => new Vector3(a.x * b.x, a.y * b.y, a.z * b.z);
        public static Vector3 Lerp(Vector3 a, Vector3 b, float k) => a + (b - a) * Mathf.Clamp01(k);
        public static Vector3 Cross(Vector3 a, Vector3 b) => new Vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
        public static float Dot(Vector3 a, Vector3 b) => a.x * b.x + a.y * b.y + a.z * b.z;
        public static float Distance(Vector3 a, Vector3 b) => (a - b).magnitude;
        public static Vector3 ClampMagnitude(Vector3 v, float max) => v.magnitude > max ? v.normalized * max : v;
        public bool Equals(Vector3 o) => x == o.x && y == o.y && z == o.z;
        public override bool Equals(object o) => o is Vector3 v && Equals(v);
        public override int GetHashCode() => HashCode.Combine(x, y, z);
        public override string ToString() => $"({x:0.00}, {y:0.00}, {z:0.00})";
    }

    public struct Quaternion
    {
        public float x, y, z, w;
        public Quaternion(float x, float y, float z, float w) { this.x = x; this.y = y; this.z = z; this.w = w; }
        public static Quaternion identity => new Quaternion(0f, 0f, 0f, 1f);

        static Quaternion Eixo(Vector3 eixo, float graus)
        {
            float s = Mathf.Sin(graus * Mathf.Deg2Rad * 0.5f);
            return new Quaternion(eixo.x * s, eixo.y * s, eixo.z * s, Mathf.Cos(graus * Mathf.Deg2Rad * 0.5f));
        }

        /// <summary>A Unity gira primeiro em z, depois em x e por fim em y.</summary>
        public static Quaternion Euler(float x, float y, float z) =>
            Eixo(new Vector3(0f, 1f, 0f), y) * Eixo(new Vector3(1f, 0f, 0f), x) * Eixo(new Vector3(0f, 0f, 1f), z);

        public static Quaternion operator *(Quaternion a, Quaternion b) => new Quaternion(
            a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, a.w * b.y + a.y * b.w + a.z * b.x - a.x * b.z,
            a.w * b.z + a.z * b.w + a.x * b.y - a.y * b.x, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z);

        public static Vector3 operator *(Quaternion q, Vector3 v)
        {
            var u = new Vector3(q.x, q.y, q.z);
            var t = Vector3.Cross(u, v) * 2f;
            return v + t * q.w + Vector3.Cross(u, t);
        }

        public static Quaternion Inverse(Quaternion q) => new Quaternion(-q.x, -q.y, -q.z, q.w);

        public static Quaternion LookRotation(Vector3 frente)
        {
            var f = frente.normalized;
            return Euler(-(float)Math.Asin(Mathf.Clamp(f.y, -1f, 1f)) * Mathf.Rad2Deg, (float)Math.Atan2(f.x, f.z) * Mathf.Rad2Deg, 0f);
        }

        public Vector3 eulerAngles
        {
            get
            {
                Vector3 f = this * Vector3.forward, r = this * new Vector3(1f, 0f, 0f), u = this * Vector3.up;
                float Volta(double rad) => (float)((rad * 180.0 / Math.PI % 360.0 + 360.0) % 360.0);
                return new Vector3(Volta(-Math.Asin(Mathf.Clamp(f.y, -1f, 1f))), Volta(Math.Atan2(f.x, f.z)), Volta(Math.Atan2(r.y, u.y)));
            }
        }
    }

    public struct Matrix4x4
    {
        Vector3 a, b, c, d;                                  // as três colunas de giro e escala, e o lugar
        public static Matrix4x4 identity => TRS(Vector3.zero, Quaternion.identity, Vector3.one);
        public static Matrix4x4 TRS(Vector3 pos, Quaternion q, Vector3 s) =>
            new Matrix4x4 { a = q * new Vector3(s.x, 0f, 0f), b = q * new Vector3(0f, s.y, 0f), c = q * new Vector3(0f, 0f, s.z), d = pos };
        public Vector3 MultiplyVector(Vector3 v) => a * v.x + b * v.y + c * v.z;
        public Vector3 MultiplyPoint3x4(Vector3 v) => MultiplyVector(v) + d;
        public static Matrix4x4 operator *(Matrix4x4 m, Matrix4x4 n) =>
            new Matrix4x4 { a = m.MultiplyVector(n.a), b = m.MultiplyVector(n.b), c = m.MultiplyVector(n.c), d = m.MultiplyPoint3x4(n.d) };

        public Matrix4x4 inverse
        {
            get
            {
                Vector3 r0 = Vector3.Cross(b, c), r1 = Vector3.Cross(c, a), r2 = Vector3.Cross(a, b);
                float k = 1f / Vector3.Dot(a, r0);
                var m = new Matrix4x4 { a = new Vector3(r0.x, r1.x, r2.x) * k, b = new Vector3(r0.y, r1.y, r2.y) * k, c = new Vector3(r0.z, r1.z, r2.z) * k };
                m.d = -m.MultiplyVector(d);
                return m;
            }
        }
    }

    public struct Bounds
    {
        public Vector3 center, extents;
        public Bounds(Vector3 center, Vector3 size) { this.center = center; extents = size * 0.5f; }
        public Vector3 size => extents * 2f;
        public Vector3 min => center - extents;
        public Vector3 max => center + extents;
    }

    public struct Rect
    {
        public float x, y, width, height;
        public Rect(float x, float y, float width, float height) { this.x = x; this.y = y; this.width = width; this.height = height; }
        public Rect(Vector2 position, Vector2 size) : this(position.x, position.y, size.x, size.y) { }
        public Vector2 position => new Vector2(x, y);
        public Vector2 size => new Vector2(width, height);
        public Vector2 center => position + size * 0.5f;
        public float xMax => x + width;
        public float yMax => y + height;
        public bool Contains(Vector2 p) => p.x >= x && p.x < xMax && p.y >= y && p.y < yMax;
    }

    public struct Color
    {
        public float r, g, b, a;
        public Color(float r, float g, float b, float a = 1f) { this.r = r; this.g = g; this.b = b; this.a = a; }
        public static Color white => new Color(1f, 1f, 1f);
        public override string ToString() => $"#{(int)Math.Round(r * 255):X2}{(int)Math.Round(g * 255):X2}{(int)Math.Round(b * 255):X2}{(int)Math.Round(a * 255):X2}";
    }

    public struct Color32 { public byte r, g, b, a; }

    public static class ColorUtility
    {
        public static bool TryParseHtmlString(string texto, out Color cor)
        {
            cor = Color.white;
            if (!texto.StartsWith("#") || texto.Length != 7 && texto.Length != 9)
                return false;
            float Canal(int i) => i < texto.Length ? Convert.ToInt32(texto.Substring(i, 2), 16) / 255f : 1f;
            cor = new Color(Canal(1), Canal(3), Canal(5), Canal(7));
            return true;
        }
    }
}
