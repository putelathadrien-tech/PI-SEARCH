<#
  creation.ps1  -  two hands reach in from the dark and a white sphere of light
  is born between their fingertips, drawn in text in your terminal.

  Run it straight from GitHub:
      & ([scriptblock]::Create((irm https://raw.githubusercontent.com/putelathadrien-tech/PI-SEARCH/claude/elegant-galileo-8qfmlu/creation.ps1)))
  or, from the folder this file is in:
      powershell -ExecutionPolicy Bypass -File .\creation.ps1
      .\creation.ps1 -Speed 0.8
      .\creation.ps1 -Once

  Keys:  Q / Esc / Ctrl+C = quit     Space = pause

  Works best in Windows Terminal with a maximized window and a small font
  (Ctrl + minus). Needs 24-bit color; it does not work in PowerShell ISE.
#>
param(
    [double]$Speed = 1.0,       # animation speed multiplier
    [int]   $Fps   = 30,        # target frames per second
    [switch]$Once               # play one cycle and exit
)

$source = @'
using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Diagnostics;
using System.Runtime.InteropServices;

public static class Creation
{
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint m);
    [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint m);

    static void EnableVT()
    {
        try
        {
            IntPtr h = GetStdHandle(-11);
            uint m;
            if (GetConsoleMode(h, out m)) SetConsoleMode(h, m | 0x0001 | 0x0004);
        }
        catch { }
    }

    const string RAMP = " .,:;-=+*#%@";

    // ---------- timeline (seconds) ----------
    const double T_IN0 = 0.6, T_IN1 = 4.8;          // hands slide in from the sides
    const double T_SPH0 = 4.6, T_SPH1 = 6.0;        // sphere is born
    const double T_FLASH0 = 10.0, T_FLASH1 = 11.0;  // bright flash
    const double T_OUT0 = 11.8, T_OUT1 = 13.8;      // hands pull back out
    const double LOOP = 14.6;
    const double TRAVEL = 1.7;
    const double SX = -0.02, SY = -0.005;           // where the sphere is born

    // ---------- the hands: chains of capsules {x, y, radius, x, y, radius, ...} ----------
    static readonly double[][] ADAM = new double[][] {      // left hand, relaxed
        new double[] { -2.2, 0.17, 0.105,  -1.10, 0.11, 0.088,  -0.62, 0.075, 0.074 },   // forearm
        new double[] { -0.64, 0.085, 0.066,  -0.44, 0.05, 0.058 },                       // palm, top
        new double[] { -0.62, 0.035, 0.060,  -0.45, 0.012, 0.052 },                      // palm, bottom
        new double[] { -0.42, 0.045, 0.024,  -0.29, 0.018, 0.020,  -0.165, -0.035, 0.016 }, // index
        new double[] { -0.43, 0.022, 0.024,  -0.32, -0.025, 0.020,  -0.245, -0.095, 0.016 }, // middle
        new double[] { -0.45, 0.000, 0.022,  -0.36, -0.050, 0.019,  -0.305, -0.115, 0.015 }, // ring
        new double[] { -0.47, -0.020, 0.019,  -0.41, -0.070, 0.016,  -0.365, -0.125, 0.013 }, // pinky
        new double[] { -0.54, 0.000, 0.024,  -0.47, -0.050, 0.020,  -0.39, -0.068, 0.016 },  // thumb
    };
    static readonly double[][] GOD = new double[][] {       // right hand, pointing
        new double[] { 2.2, 0.10, 0.11,  1.10, 0.07, 0.092,  0.60, 0.035, 0.076 },      // forearm
        new double[] { 0.62, 0.05, 0.064,  0.42, 0.030, 0.056 },                         // palm, top
        new double[] { 0.60, -0.005, 0.060,  0.43, -0.020, 0.050 },                      // palm, bottom
        new double[] { 0.40, 0.034, 0.024,  0.27, 0.026, 0.020,  0.13, 0.016, 0.016 },  // index
        new double[] { 0.41, 0.006, 0.024,  0.33, -0.035, 0.021,  0.315, -0.095, 0.017 }, // middle
        new double[] { 0.43, -0.016, 0.022,  0.37, -0.058, 0.019,  0.365, -0.110, 0.015 }, // ring
        new double[] { 0.46, -0.034, 0.019,  0.42, -0.074, 0.016,  0.415, -0.118, 0.013 }, // pinky
        new double[] { 0.53, -0.030, 0.024,  0.46, -0.075, 0.021,  0.375, -0.072, 0.017 }, // thumb
    };

    static double[][] Segs(double[][] hand)
    {
        int n = 0;
        foreach (double[] ch in hand) n += ch.Length / 3 - 1;
        double[][] o = new double[n][];
        int k = 0;
        foreach (double[] ch in hand)
            for (int p = 0; p + 5 < ch.Length; p += 3)
                o[k++] = new double[] { ch[p], ch[p + 1], ch[p + 2], ch[p + 3], ch[p + 4], ch[p + 5] };
        return o;
    }
    static double[][] ADAM_S, GOD_S;
    static double[] adamBox, godBox;

    static double[] Box(double[][] segs)
    {
        double minx = 1e9, maxx = -1e9, miny = 1e9, maxy = -1e9;
        foreach (double[] s in segs)
        {
            minx = Math.Min(minx, Math.Min(s[0] - s[2], s[3] - s[5]));
            maxx = Math.Max(maxx, Math.Max(s[0] + s[2], s[3] + s[5]));
            miny = Math.Min(miny, Math.Min(s[1] - s[2], s[4] - s[5]));
            maxy = Math.Max(maxy, Math.Max(s[1] + s[2], s[4] + s[5]));
        }
        return new double[] { minx, maxx, miny, maxy };
    }

    // ---------- helpers ----------
    static double Clamp01(double v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
    static double Smooth(double v) { v = Clamp01(v); return v * v * (3 - 2 * v); }
    static double EaseOutCubic(double v) { v = Clamp01(v); double w = 1 - v; return 1 - w * w * w; }
    static double EaseInCubic(double v) { v = Clamp01(v); return v * v * v; }
    static double EaseOutBack(double v)
    {
        v = Clamp01(v);
        double c = 1.6;
        return 1 + (c + 1) * Math.Pow(v - 1, 3) + c * Math.Pow(v - 1, 2);
    }

    // light from the upper left, in front
    static double lx, ly, lz, hx, hy, hz;
    static double[][] DUST, SPARKS;

    static void Setup()
    {
        ADAM_S = Segs(ADAM); GOD_S = Segs(GOD);
        adamBox = Box(ADAM_S); godBox = Box(GOD_S);
        double LX = -0.38, LY = 0.55, LZ = 0.74;
        double ll = Math.Sqrt(LX * LX + LY * LY + LZ * LZ);
        lx = LX / ll; ly = LY / ll; lz = LZ / ll;
        double h0 = lx, h1 = ly, h2 = lz + 1, hl = Math.Sqrt(h0 * h0 + h1 * h1 + h2 * h2);
        hx = h0 / hl; hy = h1 / hl; hz = h2 / hl;
        Random rng = new Random(3);
        DUST = new double[90][];
        for (int i = 0; i < DUST.Length; i++)
            DUST[i] = new double[] { rng.NextDouble() * 2.4 - 1.2, rng.NextDouble() * 1.6 - 0.8, rng.NextDouble(), rng.NextDouble() };
        SPARKS = new double[36][];
        for (int i = 0; i < SPARKS.Length; i++)
            SPARKS[i] = new double[] { rng.NextDouble() * 6.283, 0.07 + rng.NextDouble() * 0.16, 0.4 + rng.NextDouble() * 1.2, rng.NextDouble() };
    }

    // ---------- buffers ----------
    static int W, H;
    static double S, aspect = 2.0;
    static float[] Lb, Rb, Gb, Bb;

    static void Alloc(int w, int h)
    {
        W = w; H = h;
        Lb = new float[W * H]; Rb = new float[W * H]; Gb = new float[W * H]; Bb = new float[W * H];
        S = Math.Min(W / 1.55, H * aspect / 0.62);
    }

    static void DrawHand(double[][] segs, double[] box, double ox, double oy, double sphere)
    {
        int i0 = Math.Max(0, (int)Math.Floor(W / 2.0 + (box[0] + ox) * S) - 1);
        int i1 = Math.Min(W - 1, (int)Math.Ceiling(W / 2.0 + (box[1] + ox) * S) + 1);
        int j0 = Math.Max(0, (int)Math.Floor(H / 2.0 - (box[3] + oy) * S / aspect) - 1);
        int j1 = Math.Min(H - 1, (int)Math.Ceiling(H / 2.0 - (box[2] + oy) * S / aspect) + 1);
        if (i0 > i1 || j0 > j1) return;

        for (int j = j0; j <= j1; j++)
        {
            double y = (H / 2.0 - j - 0.5) * aspect / S - oy;
            for (int i = i0; i <= i1; i++)
            {
                double x = (i + 0.5 - W / 2.0) / S - ox;
                double bestZ = -1, nx = 0, ny = 0, nz = 0, rim = 1e9;
                foreach (double[] s in segs)
                {
                    double dx = s[3] - s[0], dy = s[4] - s[1];
                    double h = ((x - s[0]) * dx + (y - s[1]) * dy) / (dx * dx + dy * dy);
                    h = h < 0 ? 0 : (h > 1 ? 1 : h);
                    double px = x - s[0] - dx * h, py = y - s[1] - dy * h;
                    double r = s[2] + (s[5] - s[2]) * h;
                    double d2 = px * px + py * py;
                    if (d2 < r * r)
                    {
                        double z = Math.Sqrt(r * r - d2) + r * 0.6;
                        if (z > bestZ)
                        {
                            bestZ = z; nx = px / r; ny = py / r;
                            nz = Math.Sqrt(Math.Max(0, 1 - nx * nx - ny * ny));
                        }
                    }
                    else
                    {
                        double e = Math.Sqrt(d2) - r;
                        if (e < rim) rim = e;
                    }
                }
                int k = j * W + i;
                if (bestZ < 0)
                {
                    if (rim < 0.02)
                    {
                        float g0 = (float)(0.16 * (1 - rim / 0.02));
                        if (g0 > Lb[k]) { Lb[k] = g0; Rb[k] = 1f; Gb[k] = 0.55f; Bb[k] = 0.35f; }
                    }
                    continue;
                }
                double diff = Math.Max(0, nx * lx + ny * ly + nz * lz);
                double spec = Math.Pow(Math.Max(0, nx * hx + ny * hy + nz * hz), 28) * 0.35;
                double rr = 0.95 * (0.10 + 0.82 * diff) + spec;
                double gg = 0.70 * (0.10 + 0.80 * diff) + spec;
                double bb = 0.56 * (0.10 + 0.78 * diff) + spec * 0.9;
                if (sphere > 0.01)
                {
                    double vx = SX - (x + ox), vy = SY - (y + oy), vz = -bestZ * 0.5;
                    double dist2 = vx * vx + vy * vy + vz * vz;
                    double inv = 1 / Math.Sqrt(dist2);
                    double dd = Math.Max(0, (nx * vx + ny * vy + nz * vz) * inv) * 0.5 + 0.5;
                    double a = sphere * 0.012 / (dist2 + 0.004) * dd;
                    rr += a; gg += a * 0.97; bb += a * 0.95;
                }
                double lum = Math.Max(rr, Math.Max(gg, bb));
                Lb[k] = (float)Math.Min(1, lum);
                double m = lum > 1e-6 ? 1 / lum : 0;
                Rb[k] = (float)(rr * m); Gb[k] = (float)(gg * m); Bb[k] = (float)(bb * m);
            }
        }
    }

    public static void RenderFrame(double t)
    {
        Array.Clear(Lb, 0, Lb.Length);

        double inK = EaseOutCubic((t - T_IN0) / (T_IN1 - T_IN0));
        double outK = EaseInCubic((t - T_OUT0) / (T_OUT1 - T_OUT0));
        double reach = 0.010 * Math.Sin(t * 1.3) * Smooth((t - T_IN1) / 1) * (1 - outK);
        double off = (1 - inK) * TRAVEL + outK * TRAVEL;
        double leftX = -off + reach, rightX = off - reach;
        double leftY = 0.012 * Math.Sin(t * 0.9), rightY = 0.012 * Math.Sin(t * 0.8 + 2);

        double born = EaseOutBack((t - T_SPH0) / (T_SPH1 - T_SPH0));
        double flash = Smooth((t - T_FLASH0) / 0.35) * (1 - Smooth((t - T_FLASH0 - 0.35) / (T_FLASH1 - T_FLASH0 - 0.35)));
        double fade = 1 - Smooth((t - T_OUT0) / 1.3);
        double sphere = Math.Max(0, born) * fade;
        double pulse = 1 + 0.06 * Math.Sin(t * 3.1) + 0.03 * Math.Sin(t * 7.3);
        double R = 0.060 * Math.Max(0, born) * pulse * (1 + 0.6 * flash) * (0.35 + 0.65 * fade);

        // dust drifting in the dark
        foreach (double[] du in DUST)
        {
            double x = ((du[0] + t * 0.015 * (0.5 + du[2]) + 1.2) % 2.4) - 1.2;
            double y = du[1] + 0.02 * Math.Sin(t * 0.5 + du[2] * 6);
            int i = (int)Math.Floor(W / 2.0 + x * S), j = (int)Math.Floor(H / 2.0 - y * S / aspect);
            if (i < 0 || j < 0 || i >= W || j >= H) continue;
            float v = (float)(0.08 + 0.12 * du[3] * (0.5 + 0.5 * Math.Sin(t * 2 + du[2] * 20)));
            int k = j * W + i;
            if (v > Lb[k]) { Lb[k] = v; Rb[k] = 0.85f; Gb[k] = 0.9f; Bb[k] = 1f; }
        }

        DrawHand(ADAM_S, adamBox, leftX, leftY, sphere * (1 + 1.5 * flash));
        DrawHand(GOD_S, godBox, rightX, rightY, sphere * (1 + 1.5 * flash));

        if (sphere <= 0.005) return;

        // glow, rays and the sphere itself
        double reachR = 0.45 + 0.8 * flash;
        int si0 = Math.Max(0, (int)Math.Floor(W / 2.0 + (SX - reachR) * S));
        int si1 = Math.Min(W - 1, (int)Math.Ceiling(W / 2.0 + (SX + reachR) * S));
        int sj0 = Math.Max(0, (int)Math.Floor(H / 2.0 - (SY + reachR) * S / aspect));
        int sj1 = Math.Min(H - 1, (int)Math.Ceiling(H / 2.0 - (SY - reachR) * S / aspect));
        for (int j = sj0; j <= sj1; j++)
        {
            double y = (H / 2.0 - j - 0.5) * aspect / S - SY;
            for (int i = si0; i <= si1; i++)
            {
                double x = (i + 0.5 - W / 2.0) / S - SX;
                double d = Math.Sqrt(x * x + y * y);
                int k = j * W + i;
                double v, r = 1, g = 1, b = 1;
                if (d < R)
                {
                    double nz = Math.Sqrt(1 - (d / R) * (d / R));
                    v = 0.80 + 0.20 * nz;
                    g = 0.97 + 0.03 * nz; r = 0.95 + 0.05 * nz;
                }
                else
                {
                    double e = (d - R) / (0.03 + 0.10 * flash);
                    v = sphere * (0.70 * Math.Exp(-e * 1.6) + 0.5 * flash * Math.Exp(-d / 0.35));
                    double a = Math.Atan2(y, x);
                    double ray = Math.Pow(Math.Max(0, Math.Cos(a * 7 + t * 0.6)), 30) + Math.Pow(Math.Max(0, Math.Cos(a * 5 - t * 0.4)), 40);
                    v += sphere * ray * 0.35 * Math.Exp(-(d - R) / (0.10 + 0.25 * flash));
                    r = 0.82; g = 0.9; b = 1;
                }
                if (v < 0.03) continue;
                if (v >= Lb[k])
                {
                    double w = Lb[k] / (v + 1e-6) * 0.5;
                    Rb[k] = (float)(r * (1 - w) + Rb[k] * w);
                    Gb[k] = (float)(g * (1 - w) + Gb[k] * w);
                    Bb[k] = (float)(b * (1 - w) + Bb[k] * w);
                    Lb[k] = (float)Math.Min(1, v + Lb[k] * 0.3);
                }
                else
                {
                    Lb[k] = (float)Math.Min(1, Lb[k] + v * 0.5);
                    Rb[k] = Rb[k] * 0.7f + 0.3f; Gb[k] = Gb[k] * 0.7f + 0.3f; Bb[k] = Bb[k] * 0.7f + 0.3f;
                }
            }
        }

        // sparks circling the sphere
        foreach (double[] sp in SPARKS)
        {
            double a = sp[0] + t * sp[2];
            double rr = (sp[1] + 0.02 * Math.Sin(t * 2 + sp[3] * 9)) * (0.6 + 0.4 * Math.Max(0, born)) * (1 + 1.2 * flash);
            int i = (int)Math.Floor(W / 2.0 + (SX + Math.Cos(a) * rr) * S);
            int j = (int)Math.Floor(H / 2.0 - (SY + Math.Sin(a) * rr * 0.6) * S / aspect);
            if (i < 0 || j < 0 || i >= W || j >= H) continue;
            int k = j * W + i;
            float v = (float)(sphere * (0.35 + 0.4 * (0.5 + 0.5 * Math.Sin(t * 9 + sp[3] * 30))));
            if (v > Lb[k]) { Lb[k] = v; Rb[k] = 0.9f; Gb[k] = 0.95f; Bb[k] = 1f; }
        }
    }

    // ---------- buffers -> ANSI text ----------
    static StringBuilder sb = new StringBuilder(1 << 20);
    public static string FrameToAnsi()
    {
        sb.Length = 0;
        sb.Append("\u001b[40m");
        int n = RAMP.Length - 1;
        int last = -1;
        for (int y = 0; y < H; y++)
        {
            sb.Append("\u001b["); sb.Append(y + 1); sb.Append(";1H");
            for (int x = 0; x < W; x++)
            {
                int k = y * W + x;
                float v = Lb[k];
                if (v < 0.035f) { sb.Append(' '); continue; }
                char ch = RAMP[Math.Min(n, 1 + (int)(v * n))];
                double br = (0.35 + 0.65 * v) * 255;
                int r = (int)Math.Min(255, Rb[k] * br) & 0xF8;
                int g = (int)Math.Min(255, Gb[k] * br) & 0xF8;
                int b = (int)Math.Min(255, Bb[k] * br) & 0xF8;
                int c = (r << 16) | (g << 8) | b;
                if (c != last)
                {
                    sb.Append("\u001b[38;2;"); sb.Append(r); sb.Append(';'); sb.Append(g); sb.Append(';'); sb.Append(b); sb.Append('m');
                    last = c;
                }
                sb.Append(ch);
            }
        }
        return sb.ToString();
    }

    // for testing outside a real console
    public static string RenderAnsi(double t, int w, int h)
    {
        if (ADAM_S == null) Setup();
        if (w != W || h != H) Alloc(w, h);
        RenderFrame(t % LOOP);
        return FrameToAnsi();
    }

    static void Out(Stream o, string s)
    {
        byte[] bytes = Encoding.UTF8.GetBytes(s);
        o.Write(bytes, 0, bytes.Length);
        o.Flush();
    }

    public static void Run(double speed, bool once, int fps)
    {
        if (speed <= 0) speed = 1;
        if (fps < 5) fps = 5;

        EnableVT();
        Setup();

        Stream o = Console.OpenStandardOutput();
        bool oldCtrlC = false;
        try { oldCtrlC = Console.TreatControlCAsInput; Console.TreatControlCAsInput = true; } catch { }

        Out(o, "\u001b[?1049h\u001b[?25l\u001b[40m\u001b[2J\u001b[1m");
        try
        {
            Stopwatch clock = Stopwatch.StartNew();
            double animT = 0, lastReal = 0;
            bool paused = false;
            int frameMs = 1000 / fps;

            while (true)
            {
                long frameStart = clock.ElapsedMilliseconds;
                bool quit = false;
                try
                {
                    while (Console.KeyAvailable)
                    {
                        ConsoleKeyInfo k = Console.ReadKey(true);
                        if (k.Key == ConsoleKey.Escape || k.Key == ConsoleKey.Q ||
                            (k.Key == ConsoleKey.C && (k.Modifiers & ConsoleModifiers.Control) != 0))
                            quit = true;
                        else if (k.Key == ConsoleKey.Spacebar)
                            paused = !paused;
                    }
                }
                catch { }
                if (quit) break;

                double real = clock.Elapsed.TotalSeconds;
                if (!paused) animT += (real - lastReal) * speed;
                lastReal = real;
                if (once && animT >= LOOP) break;

                int w = 80, h = 24;
                try { w = Console.WindowWidth; h = Console.WindowHeight - 1; } catch { }
                if (w < 10) w = 10;
                if (h < 5) h = 5;
                if (w != W || h != H)
                {
                    Alloc(w, h);
                    Out(o, "\u001b[40m\u001b[2J");
                }

                RenderFrame(animT % LOOP);
                Out(o, FrameToAnsi());

                long spent = clock.ElapsedMilliseconds - frameStart;
                if (spent < frameMs) Thread.Sleep((int)(frameMs - spent));
            }
        }
        finally
        {
            Out(o, "\u001b[0m\u001b[2J\u001b[?25h\u001b[?1049l");
            try { Console.TreatControlCAsInput = oldCtrlC; } catch { }
        }
    }
}
'@

if (-not ("Creation" -as [type])) {
    Add-Type -TypeDefinition $source -Language CSharp
}

$oldEncoding = [Console]::OutputEncoding
try {
    try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
    [Creation]::Run($Speed, [bool]$Once, $Fps)
}
finally {
    try { [Console]::OutputEncoding = $oldEncoding } catch { }
}
