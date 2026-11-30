<#
  bloom3d.ps1  -  a 3D rose drawn out of text in your terminal.

  The rose grows from a single dot, opens up and slowly turns. Then it gets
  blown apart into drifting particles that gather into a small gold cluster
  and shrink back to a dot. After that it starts over.

  Run it (from the folder this file is in):
      powershell -ExecutionPolicy Bypass -File .\bloom3d.ps1
  or with options:
      .\bloom3d.ps1 -Text "i love you " -Speed 0.8
      .\bloom3d.ps1 -Once

  Keys:  Q / Esc / Ctrl+C = quit     Space = pause

  Works best in Windows Terminal (the default on Windows 11) with a maximized
  window and a fairly small font. Needs 24-bit color support; it does not
  work in PowerShell ISE.
#>
param(
    [string]$Text  = "bloom",   # the letters the rose is made of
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

public static class Bloom3D
{
    // ---------- console setup (turns on ANSI colors in old consoles) ----------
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

    // ---------- timeline (seconds) ----------
    const double T_GROW0   = 0.8;   // dot -> start growing
    const double T_GROW1   = 3.4;   // fully open
    const double T_DISP    = 8.2;   // wind starts blowing it apart
    const double DISP_LEN  = 3.4;
    const double T_CONV1   = T_DISP + DISP_LEN + 1.3;  // particles gathered into a gold cluster
    const double T_SHRINK1 = T_CONV1 + 1.1;            // cluster has shrunk to a dot
    const double T_DOTEND  = T_SHRINK1 + 0.9;
    const double LOOP      = T_DOTEND + 0.5;

    const double CLUSTER_X = 0.30;  // where the gold cluster forms (right of center)

    // ---------- point cloud ----------
    static int N;
    static float[] px, py, pz;      // position (z = up)
    static float[] nx, ny, nz;      // surface normal
    static float[] pEdge, pInner;   // 0..1: base->tip of petal, outer->inner petal
    static float[] pFold;           // 0 = crease between petals, 1 = middle of a petal
    static float[] r1, r2, r3, r4;  // per-point random values
    static float[] dx, dy, dz;      // random offset inside the gold cluster

    static void Rose(double t, double x, out double X, out double Y, out double Z)
    {
        double fold;
        Rose(t, x, out X, out Y, out Z, out fold);
    }

    static void Rose(double t, double x, out double X, out double Y, out double Z, out double fold)
    {
        double p = Math.PI / 2 * Math.Exp(-t / (8 * Math.PI));
        double change = Math.Sin(15 * t) / 150;
        double a = 3.6 * t;
        double m = a - 2 * Math.PI * Math.Floor(a / (2 * Math.PI));
        double u = 1 - Math.Pow(1 - m / Math.PI, 4) / 2 + change;
        double k = x * x - x;
        double y = 2 * k * k * Math.Sin(p);
        double r = u * (x * Math.Sin(p) + y * Math.Cos(p));
        X = r * Math.Cos(t);
        Y = r * Math.Sin(t);
        Z = u * (x * Math.Cos(p) - y * Math.Sin(p));
        fold = 1 - Math.Pow(1 - m / Math.PI, 4);
    }

    static void Build(int nt, int nr)
    {
        N = nt * nr;
        px = new float[N]; py = new float[N]; pz = new float[N];
        nx = new float[N]; ny = new float[N]; nz = new float[N];
        pEdge = new float[N]; pInner = new float[N]; pFold = new float[N];
        r1 = new float[N]; r2 = new float[N]; r3 = new float[N]; r4 = new float[N];
        dx = new float[N]; dy = new float[N]; dz = new float[N];

        Random rng = new Random(7);
        double t0 = 4 * Math.PI, t1 = 24 * Math.PI;
        int i = 0;
        for (int a = 0; a < nt; a++)
        {
            double t = t0 + (t1 - t0) * a / (nt - 1);
            for (int b = 0; b < nr; b++)
            {
                double x = (double)b / (nr - 1);
                double X, Y, Z, X1, Y1, Z1, X2, Y2, Z2, fold;
                Rose(t, x, out X, out Y, out Z, out fold);
                Rose(t + 0.002, x, out X1, out Y1, out Z1);
                double h = x < 0.99 ? 0.002 : -0.002;
                Rose(t, x + h, out X2, out Y2, out Z2);
                double ax = X1 - X, ay = Y1 - Y, az = Z1 - Z;
                double bx = X2 - X, by = Y2 - Y, bz = Z2 - Z;
                double cx = ay * bz - az * by, cy = az * bx - ax * bz, cz = ax * by - ay * bx;
                double len = Math.Sqrt(cx * cx + cy * cy + cz * cz);
                if (len < 1e-12) { cx = 0; cy = 0; cz = 1; len = 1; }

                px[i] = (float)X; py[i] = (float)Y; pz[i] = (float)Z;
                nx[i] = (float)(cx / len); ny[i] = (float)(cy / len); nz[i] = (float)(cz / len);
                pEdge[i] = (float)x;
                pFold[i] = (float)fold;
                pInner[i] = (float)((t - t0) / (t1 - t0));
                r1[i] = (float)rng.NextDouble(); r2[i] = (float)rng.NextDouble();
                r3[i] = (float)rng.NextDouble(); r4[i] = (float)rng.NextDouble();

                // random point inside a unit sphere
                double sx, sy, sz;
                do { sx = rng.NextDouble() * 2 - 1; sy = rng.NextDouble() * 2 - 1; sz = rng.NextDouble() * 2 - 1; }
                while (sx * sx + sy * sy + sz * sz > 1);
                dx[i] = (float)sx; dy[i] = (float)sy; dz[i] = (float)sz;
                i++;
            }
        }

        // center the rose and scale it to radius ~1
        double minZ = double.MaxValue, maxZ = double.MinValue, maxR = 0;
        for (i = 0; i < N; i++)
        {
            if (pz[i] < minZ) minZ = pz[i];
            if (pz[i] > maxZ) maxZ = pz[i];
            double rr = Math.Sqrt(px[i] * px[i] + py[i] * py[i]);
            if (rr > maxR) maxR = rr;
        }
        double midZ = (minZ + maxZ) / 2;
        double sc = 1.0 / Math.Max(maxR, (maxZ - minZ) / 2);
        for (i = 0; i < N; i++)
        {
            px[i] = (float)(px[i] * sc);
            py[i] = (float)(py[i] * sc);
            pz[i] = (float)((pz[i] - midZ) * sc);
        }
    }

    // ---------- helpers ----------
    static double Clamp01(double v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
    static double Smooth(double v) { v = Clamp01(v); return v * v * (3 - 2 * v); }
    static double EaseOutCubic(double v) { v = Clamp01(v); double w = 1 - v; return 1 - w * w * w; }
    static double EaseInOutCubic(double v)
    {
        v = Clamp01(v);
        return v < 0.5 ? 4 * v * v * v : 1 - Math.Pow(-2 * v + 2, 3) / 2;
    }
    static double EaseOutBack(double v)
    {
        v = Clamp01(v);
        double c1 = 1.4, c3 = c1 + 1;
        return 1 + c3 * Math.Pow(v - 1, 3) + c1 * Math.Pow(v - 1, 2);
    }
    static int Rgb(double r, double g, double b)
    {
        int R = (int)Math.Max(0, Math.Min(255, r));
        int G = (int)Math.Max(0, Math.Min(255, g));
        int B = (int)Math.Max(0, Math.Min(255, b));
        return (R << 16) | (G << 8) | B;
    }

    // ---------- frame buffers ----------
    static int W, H;
    static float[] zbuf;
    static int[] cbuf;     // packed color, -1 = empty
    static char[] chbuf;

    static void Alloc(int w, int h)
    {
        W = w; H = h;
        zbuf = new float[W * H];
        cbuf = new int[W * H];
        chbuf = new char[W * H];
    }

    static void Plot(int sx, int sy, float depth, int color, char ch)
    {
        if (sx < 0 || sy < 0 || sx >= W || sy >= H) return;
        int idx = sy * W + sx;
        if (depth >= zbuf[idx]) return;
        zbuf[idx] = depth;
        cbuf[idx] = color;
        chbuf[idx] = ch;
    }

    static char TextChar(string text, int sx, int sy)
    {
        int n = text.Length;
        int k = (sx + sy * 5) % n;
        if (k < 0) k += n;
        return text[k];
    }

    static void DrawDot(double cx, double cy, double kx, double ky, double bright, double gold, double t)
    {
        double pulse = 0.75 + 0.25 * Math.Sin(t * 9);
        double b = Clamp01(bright) * pulse;
        int col = Rgb((255) * b, (150 + 90 * gold) * b, (200 - 140 * gold) * b);
        int sx = (int)Math.Round(W / 2.0 + cx * kx);
        int sy = (int)Math.Round(H / 2.0 - cy * ky);
        Plot(sx, sy, 0, col, b > 0.6 ? '*' : '.');
    }

    // ---------- the actual drawing ----------
    public static void RenderFrame(double t, string text)
    {
        for (int i = 0; i < W * H; i++) { zbuf[i] = float.MaxValue; cbuf[i] = -1; }

        // screen scale: a character is about twice as tall as it is wide
        double ky = H * 0.50;
        double kx = ky * 2.0;
        if (kx * 1.15 > W / 2.0) { kx = W / 2.0 / 1.15; ky = kx / 2.0; }
        const double F = 4.0;  // camera distance for perspective

        if (t < T_GROW0)
        {
            DrawDot(0, 0, kx, ky, t / T_GROW0, 0, t);
            return;
        }
        if (t >= T_SHRINK1)
        {
            if (t < T_DOTEND)
                DrawDot(CLUSTER_X, 0, kx, ky, 1 - (t - T_SHRINK1) / (T_DOTEND - T_SHRINK1), 1, t);
            return;
        }

        // grow + slow spin (spin stops once the wind starts)
        double gp = (t - T_GROW0) / (T_GROW1 - T_GROW0);
        double scale = Math.Max(0.02, EaseOutBack(gp)) * (1 + 0.015 * Math.Sin(t * 2.0));
        double spinT = Math.Min(t, T_DISP);
        double ang = 0.55 * spinT - 2.4 * (1 - EaseOutCubic(gp)) + 0.6;
        double ca = Math.Cos(ang), sa = Math.Sin(ang);
        double tilt = 0.80;   // look down at the rose a little
        double ce = Math.Cos(tilt), se = Math.Sin(tilt);

        // light from upper left, in front
        double lx = -0.55, ly = 0.65, lz = -0.55;
        double ll = Math.Sqrt(lx * lx + ly * ly + lz * lz); lx /= ll; ly /= ll; lz /= ll;

        bool disp = t >= T_DISP;
        double dLocal = t - T_DISP;
        bool conv = t >= T_DISP + DISP_LEN;
        double ec = conv ? EaseInOutCubic((t - T_DISP - DISP_LEN) / (T_CONV1 - T_DISP - DISP_LEN)) : 0;
        double shrink = t > T_CONV1 ? EaseInOutCubic((t - T_CONV1) / (T_SHRINK1 - T_CONV1)) : 0;
        double clusterR = 0.22 * (1 - shrink);

        for (int i = 0; i < N; i++)
        {
            // rotate around the vertical axis, then tilt the camera
            double x = px[i] * scale, y = py[i] * scale, z = pz[i] * scale;
            double X = x * ca - y * sa;
            double Yh = x * sa + y * ca;
            double U = z * ce + Yh * se;          // screen up
            double D = Yh * ce - z * se;          // depth (bigger = farther)

            double nX = nx[i] * ca - ny[i] * sa;
            double nYh = nx[i] * sa + ny[i] * ca;
            double nU = nz[i] * ce + nYh * se;
            double nD = nYh * ce - nz[i] * se;

            // lighting (petals are two-sided)
            double diff = Math.Abs(nX * lx + nU * ly + nD * lz);
            double edge = pEdge[i], inner = pInner[i];
            double b = 0.22 + 0.78 * diff;
            b *= 0.62 + 0.38 * edge;                 // darker toward the base of each petal
            b *= 0.40 + 0.60 * Math.Sqrt(pFold[i]);  // dark creases between petals
            b *= 1.0 - 0.30 * Math.Pow(inner, 2);    // inner bud is a bit darker
            b += 0.30 * Math.Pow(edge, 8) * diff;    // bright petal rims
            b *= 1.0 - 0.12 * D;                     // depth cue
            b = 1.15 * b;
            b = Clamp01(b);

            double cr, cg, cb;
            if (b < 0.6)
            {
                double f = b / 0.6;
                cr = 60 + (228 - 60) * f; cg = 6 + (78 - 6) * f; cb = 30 + (138 - 30) * f;
            }
            else
            {
                double f = (b - 0.6) / 0.4;
                cr = 228 + (255 - 228) * f; cg = 78 + (172 - 78) * f; cb = 138 + (205 - 138) * f;
            }

            bool particle = false;
            bool sparkle = false;

            if (disp)
            {
                // wind blows the rose apart, right side first
                double X0 = X;
                double delay = (1 - (X0 + 1) / 2) * 1.35 + r1[i] * 0.5;
                double q = Clamp01((dLocal - delay) / 1.4);
                if (conv) q = 1;
                double e = q * q;
                double vx = 0.45 + r2[i] * 1.1, vu = 0.12 + (r3[i] - 0.5) * 0.9, vd = (r4[i] - 0.5) * 1.0;
                double sw1 = Math.Sin(q * 7 + r1[i] * 6.283) * 0.2 * q;
                double sw2 = Math.Cos(q * 5 + r2[i] * 6.283) * 0.2 * q;
                double EX = X + vx * e * 1.6 + sw1;
                double EU = U + vu * e * 1.6 + sw2;
                double ED = D + vd * e * 1.6;

                double gold = Smooth((q - 0.15) / 0.85) * (0.35 + 0.65 * r3[i]);
                double fade = 1 - 0.35 * q;

                if (conv)
                {
                    // gather into a gold ball, then shrink it to a dot
                    double TX = CLUSTER_X + dx[i] * clusterR;
                    double TU = dy[i] * clusterR;
                    double TD = dz[i] * clusterR;
                    EX = EX + (TX - EX) * ec;
                    EU = EU + (TU - EU) * ec;
                    ED = ED + (TD - ED) * ec;
                    gold = gold + (1 - gold) * ec;
                    fade = fade + (1 - fade) * ec;
                }

                X = EX; U = EU; D = ED;
                if (q > 0.02)
                {
                    particle = true;
                    double tw = 0.55 + 0.45 * Math.Sin(t * 13 + r4[i] * 40);
                    double gb = (0.55 + 0.45 * r2[i]) * (conv ? 0.75 + 0.25 * tw : 1);
                    double gr = 255 * gb, gg = (175 + 70 * r1[i]) * gb, gbl = (40 + 90 * r4[i]) * gb;
                    cr = (cr + (gr - cr) * gold) * fade;
                    cg = (cg + (gg - cg) * gold) * fade;
                    cb = (cb + (gbl - cb) * gold) * fade;
                    sparkle = tw > 0.97 && gold > 0.5;
                }
            }

            double den = F + D;
            if (den < 0.6) continue;
            double persp = F / den;
            int sx = (int)Math.Round(W / 2.0 + X * kx * persp);
            int sy = (int)Math.Round(H / 2.0 - U * ky * persp);
            if (sx < 0 || sy < 0 || sx >= W || sy >= H) continue;

            char ch = sparkle ? '*' : TextChar(text, sx, sy);
            if (particle && ch == ' ') ch = '.';
            Plot(sx, sy, (float)D, Rgb(cr, cg, cb), ch);
        }

        Outline();
    }

    // darken cells that sit just behind a nearer petal edge, so petals stand out
    static int[] tmp;
    static void Outline()
    {
        if (tmp == null || tmp.Length != W * H) tmp = new int[W * H];
        Array.Copy(cbuf, tmp, W * H);
        const float gap = 0.15f;
        for (int y = 0; y < H; y++)
        {
            for (int x = 0; x < W; x++)
            {
                int idx = y * W + x;
                if (tmp[idx] < 0) continue;
                float d = zbuf[idx] - gap;
                bool behind =
                    (x > 0     && tmp[idx - 1] >= 0 && zbuf[idx - 1] < d) ||
                    (x < W - 1 && tmp[idx + 1] >= 0 && zbuf[idx + 1] < d) ||
                    (y > 0     && tmp[idx - W] >= 0 && zbuf[idx - W] < d) ||
                    (y < H - 1 && tmp[idx + W] >= 0 && zbuf[idx + W] < d);
                if (!behind) continue;
                int c = tmp[idx];
                int r = ((c >> 16) & 255) * 2 / 5, g = ((c >> 8) & 255) * 2 / 5, b = (c & 255) * 2 / 5;
                cbuf[idx] = (r << 16) | (g << 8) | b;
            }
        }
    }

    // builds the ANSI text for the current frame
    static StringBuilder sb = new StringBuilder(1 << 20);
    public static string FrameToAnsi()
    {
        sb.Length = 0;
        sb.Append("\u001b[40m");
        int last = -2;
        for (int y = 0; y < H; y++)
        {
            // jump to the start of each row (avoids line-wrap quirks in older consoles)
            sb.Append("\u001b["); sb.Append(y + 1); sb.Append(";1H");
            for (int x = 0; x < W; x++)
            {
                int idx = y * W + x;
                int c = cbuf[idx];
                if (c < 0) { sb.Append(' '); continue; }
                // round colors a little so neighbours share escape codes
                int q = c & 0xFCFCFC;
                if (q != last)
                {
                    sb.Append("\u001b[38;2;");
                    sb.Append((q >> 16) & 255); sb.Append(';');
                    sb.Append((q >> 8) & 255); sb.Append(';');
                    sb.Append(q & 255); sb.Append('m');
                    last = q;
                }
                sb.Append(chbuf[idx]);
            }
        }
        return sb.ToString();
    }

    // for testing outside a real console
    public static string RenderAnsi(double t, int w, int h, string text)
    {
        if (N == 0) Build(2200, 56);
        if (w != W || h != H) Alloc(w, h);
        RenderFrame(t % LOOP, text);
        return FrameToAnsi();
    }

    static void Out(Stream o, string s)
    {
        byte[] bytes = Encoding.UTF8.GetBytes(s);
        o.Write(bytes, 0, bytes.Length);
        o.Flush();
    }

    public static void Run(string text, double speed, bool once, int fps)
    {
        if (string.IsNullOrEmpty(text)) text = "bloom";
        if (speed <= 0) speed = 1;
        if (fps < 5) fps = 5;

        EnableVT();
        Build(2200, 56);

        Stream o = Console.OpenStandardOutput();
        bool oldCtrlC = false;
        try { oldCtrlC = Console.TreatControlCAsInput; Console.TreatControlCAsInput = true; } catch { }

        // alternate screen, hide cursor, black background
        Out(o, "\u001b[?1049h\u001b[?25l\u001b[40m\u001b[2J");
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

                RenderFrame(animT % LOOP, text);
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

if (-not ("Bloom3D" -as [type])) {
    Add-Type -TypeDefinition $source -Language CSharp
}

$oldEncoding = [Console]::OutputEncoding
try {
    try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
    [Bloom3D]::Run($Text, $Speed, [bool]$Once, $Fps)
}
finally {
    try { [Console]::OutputEncoding = $oldEncoding } catch { }
}
