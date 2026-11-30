#!/usr/bin/env python3
"""Bloom: a 3D rose made of text, right in your terminal.

The rose grows from a single dot, opens up and slowly turns. Then the wind
blows it apart into drifting particles that gather into a small gold cluster
and shrink back to a dot. Then it starts over.

Run:   python3 bloom.py                  (the rose is made of the word "bloom")
       python3 bloom.py "i love you "    (make it out of your own words)
Stop:  Ctrl+C
Needs: Python 3.8+. No packages. Works in the macOS Terminal, iTerm2,
       Windows Terminal and Linux terminals.
Tip:   make the window big and zoom out (Cmd+- on a Mac, Ctrl+- elsewhere)
       for a bigger, sharper rose.
"""
import math
import os
import random
import shutil
import sys
import time

TEXT = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else "bloom"
FPS = 24
MAX_COLS, MAX_ROWS = 150, 52   # bigger than this gets slow in pure Python

# 24-bit color where the terminal says it supports it, otherwise 256 colors
TRUECOLOR = os.environ.get("COLORTERM", "").lower() in ("truecolor", "24bit")

# timeline, in seconds
T_GROW0, T_GROW1 = 0.8, 3.4      # dot -> fully open
T_DISP, DISP_LEN = 8.2, 3.4      # wind blows it apart
T_CONV1 = T_DISP + DISP_LEN + 1.3  # particles gathered into a gold cluster
T_SHRINK1 = T_CONV1 + 1.1          # cluster shrunk to a dot
T_DOTEND = T_SHRINK1 + 0.9
LOOP = T_DOTEND + 0.5
CLUSTER_X = 0.30
F = 4.0                            # camera distance (perspective)
TILT = 0.80                        # look down at the rose a little


# ---------------------------------------------------------------- helpers
def clamp01(v):
    return 0.0 if v < 0 else 1.0 if v > 1 else v


def smooth(v):
    v = clamp01(v)
    return v * v * (3 - 2 * v)


def ease_out_cubic(v):
    v = clamp01(v)
    return 1 - (1 - v) ** 3


def ease_in_out_cubic(v):
    v = clamp01(v)
    return 4 * v * v * v if v < 0.5 else 1 - (-2 * v + 2) ** 3 / 2


def ease_out_back(v):
    v = clamp01(v)
    c1 = 1.4
    return 1 + (c1 + 1) * (v - 1) ** 3 + c1 * (v - 1) ** 2


def pack(r, g, b):
    r = 0 if r < 0 else 255 if r > 255 else int(r)
    g = 0 if g < 0 else 255 if g > 255 else int(g)
    b = 0 if b < 0 else 255 if b > 255 else int(b)
    return (r << 16) | (g << 8) | b


_cube = (0, 95, 135, 175, 215, 255)


def _lvl(v):
    return min(range(6), key=lambda i: abs(_cube[i] - v))


def escape_for(c):
    r, g, b = (c >> 16) & 255, (c >> 8) & 255, c & 255
    if TRUECOLOR:
        return "\x1b[38;2;%d;%d;%dm" % (r, g, b)
    return "\x1b[38;5;%dm" % (16 + 36 * _lvl(r) + 6 * _lvl(g) + _lvl(b))


# pink palette: deep crimson -> hot pink -> bright pink (index = brightness 0..63)
def _pink(b):
    if b < 0.6:
        f = b / 0.6
        return pack(120 + 135 * f, 30 * f, 55 + 95 * f)
    f = (b - 0.6) / 0.4
    return pack(255, 30 + 120 * f, 150 + 60 * f)


PINK = [_pink(i / 63) for i in range(64)]


# ---------------------------------------------------------------- the rose
def rose(t, x):
    p = math.pi / 2 * math.exp(-t / (8 * math.pi))
    change = math.sin(15 * t) / 150
    a = 3.6 * t
    m = a - 2 * math.pi * math.floor(a / (2 * math.pi))
    u = 1 - (1 - m / math.pi) ** 4 / 2 + change
    k = x * x - x
    y = 2 * k * k * math.sin(p)
    r = u * (x * math.sin(p) + y * math.cos(p))
    fold = 1 - (1 - m / math.pi) ** 4        # 0 = crease between petals, 1 = middle
    return r * math.cos(t), r * math.sin(t), u * (x * math.cos(p) - y * math.sin(p)), fold


def build_points(nt, nr):
    """Sample the rose surface. Each point stores what never changes."""
    rnd = random.Random(7)
    t0, t1 = 4 * math.pi, 24 * math.pi
    raw = []
    for a in range(nt):
        t = t0 + (t1 - t0) * a / (nt - 1)
        inner = (t - t0) / (t1 - t0)
        for b in range(nr):
            x = b / (nr - 1)
            X, Y, Z, fold = rose(t, x)
            X1, Y1, Z1, _ = rose(t + 0.002, x)
            X2, Y2, Z2, _ = rose(t, x + (0.002 if x < 0.99 else -0.002))
            ax, ay, az = X1 - X, Y1 - Y, Z1 - Z
            bx, by, bz = X2 - X, Y2 - Y, Z2 - Z
            cx, cy, cz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
            ln = math.sqrt(cx * cx + cy * cy + cz * cz) or 1.0
            if ln == 1.0 and cx == cy == 0:
                cz = 1.0
            # brightness that does not depend on the view
            sb = (0.62 + 0.38 * x) * (0.50 + 0.50 * math.sqrt(fold)) * (1 - 0.30 * inner * inner)
            rim = 0.30 * x ** 8
            while True:
                sx, sy, sz = rnd.random() * 2 - 1, rnd.random() * 2 - 1, rnd.random() * 2 - 1
                if sx * sx + sy * sy + sz * sz <= 1:
                    break
            raw.append([X, Y, Z, cx / ln, cy / ln, cz / ln, sb, rim,
                        rnd.random(), rnd.random(), rnd.random(), rnd.random(), sx, sy, sz])
    # center and scale to radius ~1
    min_z = min(p[2] for p in raw)
    max_z = max(p[2] for p in raw)
    max_r = max(math.hypot(p[0], p[1]) for p in raw)
    mid = (min_z + max_z) / 2
    sc = 1 / max(max_r, (max_z - min_z) / 2)
    for p in raw:
        p[0] *= sc
        p[1] *= sc
        p[2] = (p[2] - mid) * sc
    return [tuple(p) for p in raw]


# ---------------------------------------------------------------- renderer
class Bloom:
    def __init__(self, cols, rows, text):
        self.W, self.H = cols, rows
        self.text = text
        # enough points to cover the rose at this size, but not more (speed)
        n = max(12000, min(48000, int(rows * rows * 17)))
        nr = 30 if n < 20000 else 40
        self.points = build_points(max(300, n // nr), nr)
        self.esc = {}

    def render(self, t):
        W, H = self.W, self.H
        size = W * H
        INF = 1e9
        zb = [INF] * size
        cb = [-1] * size
        chb = [""] * size
        text, tn = self.text, len(self.text)

        ky = H * 0.50
        kx = ky * 2.0
        if kx * 1.15 > W / 2:
            kx = W / 2 / 1.15
            ky = kx / 2
        hw, hh = W / 2, H / 2

        def dot(cx, cy, bright, gold):
            b = clamp01(bright) * (0.75 + 0.25 * math.sin(t * 9))
            i, j = int(round(hw + cx * kx)), int(round(hh - cy * ky))
            if 0 <= i < W and 0 <= j < H:
                k = j * W + i
                cb[k] = pack(255 * b, (90 + 130 * gold) * b, (190 - 170 * gold) * b)
                chb[k] = "*" if b > 0.6 else "."
                zb[k] = 0

        if t < T_GROW0:
            dot(0, 0, t / T_GROW0, 0)
            return self.to_text(cb, chb)
        if t >= T_SHRINK1:
            if t < T_DOTEND:
                dot(CLUSTER_X, 0, 1 - (t - T_SHRINK1) / (T_DOTEND - T_SHRINK1), 1)
            return self.to_text(cb, chb)

        gp = (t - T_GROW0) / (T_GROW1 - T_GROW0)
        scale = max(0.02, ease_out_back(gp)) * (1 + 0.015 * math.sin(t * 2))
        spin_t = min(t, T_DISP)
        ang = 0.55 * spin_t - 2.4 * (1 - ease_out_cubic(gp)) + 0.6
        ca, sa = math.cos(ang), math.sin(ang)
        ce, se = math.cos(TILT), math.sin(TILT)

        # light from upper left, in front; turned into the rose's own frame
        lX, lU, lD = -0.55, 0.65, -0.55
        ll = math.sqrt(lX * lX + lU * lU + lD * lD)
        lX, lU, lD = lX / ll, lU / ll, lD / ll
        lYh = lU * se + lD * ce
        Lz = lU * ce - lD * se
        Lx = lX * ca + lYh * sa
        Ly = -lX * sa + lYh * ca

        kxs, kys = kx * scale, ky * scale
        pink = PINK

        if t < T_DISP:
            # the fast path: the whole rose, just turning
            for (px, py, pz, nx, ny, nz, sb, rim, _a, _b, _c, _d, _e, _f, _g) in self.points:
                Yh = px * sa + py * ca
                D = (Yh * ce - pz * se) * scale
                den = F + D
                persp = F / den
                i = int(hw + (px * ca - py * sa) * kxs * persp + 0.5)
                j = int(hh - (pz * ce + Yh * se) * kys * persp + 0.5)
                if i < 0 or j < 0 or i >= W or j >= H:
                    continue
                k = j * W + i
                if D >= zb[k]:
                    continue
                diff = nx * Lx + ny * Ly + nz * Lz
                if diff < 0:
                    diff = -diff
                b = ((0.32 + 0.68 * diff) * sb + rim * diff) * (1 - 0.12 * D) * 1.15
                zb[k] = D
                cb[k] = pink[63 if b >= 1 else int(b * 63)]
                chb[k] = text[(i + j * 5) % tn]
        else:
            self.render_wind(t, zb, cb, chb, ca, sa, ce, se, Lx, Ly, Lz, kx, ky, hw, hh)

        self.outline(zb, cb)
        return self.to_text(cb, chb)

    def render_wind(self, t, zb, cb, chb, ca, sa, ce, se, Lx, Ly, Lz, kx, ky, hw, hh):
        W, H = self.W, self.H
        text, tn = self.text, len(self.text)
        d_local = t - T_DISP
        conv = t >= T_DISP + DISP_LEN
        ec = ease_in_out_cubic((t - T_DISP - DISP_LEN) / (T_CONV1 - T_DISP - DISP_LEN)) if conv else 0.0
        shrink = ease_in_out_cubic((t - T_CONV1) / (T_SHRINK1 - T_CONV1)) if t > T_CONV1 else 0.0
        cr_ = 0.22 * (1 - shrink)
        sin, cos = math.sin, math.cos
        for (px, py, pz, nx, ny, nz, sb, rim, r1, r2, r3, r4, dx, dy, dz) in self.points:
            X = px * ca - py * sa
            delay = (1 - (X + 1) / 2) * 1.35 + r1 * 0.5
            q = 1.0 if conv else clamp01((d_local - delay) / 1.4)
            if q > 0.35 and r4 < 0.5:
                continue      # once scattered, half the particles are plenty (and twice as fast)
            Yh = px * sa + py * ca
            U = pz * ce + Yh * se
            D = Yh * ce - pz * se
            diff = abs(nx * Lx + ny * Ly + nz * Lz)
            b = ((0.32 + 0.68 * diff) * sb + rim * diff) * (1 - 0.12 * D) * 1.15
            c = PINK[63 if b >= 1 else (int(b * 63) if b > 0 else 0)]
            cr, cg, cbl = (c >> 16) & 255, (c >> 8) & 255, c & 255

            e = q * q
            vx, vu, vd = 0.45 + r2 * 1.1, 0.12 + (r3 - 0.5) * 0.9, (r4 - 0.5) * 1.0
            EX = X + vx * e * 1.6 + sin(q * 7 + r1 * 6.283) * 0.2 * q
            EU = U + vu * e * 1.6 + cos(q * 5 + r2 * 6.283) * 0.2 * q
            ED = D + vd * e * 1.6
            gold = smooth((q - 0.15) / 0.85) * (0.35 + 0.65 * r3)
            fade = 1 - 0.2 * q
            if conv:
                EX += (CLUSTER_X + dx * cr_ - EX) * ec
                EU += (dy * cr_ - EU) * ec
                ED += (dz * cr_ - ED) * ec
                gold += (1 - gold) * ec
                fade += (1 - fade) * ec
            sparkle = False
            if q > 0.02:
                tw = 0.55 + 0.45 * sin(t * 13 + r4 * 40)
                gb = (0.55 + 0.45 * r2) * ((0.75 + 0.25 * tw) if conv else 1)
                gr, gg, gbb = 255 * gb, (185 + 60 * r1) * gb, (10 + 50 * r4) * gb
                cr = (cr + (gr - cr) * gold) * fade
                cg = (cg + (gg - cg) * gold) * fade
                cbl = (cbl + (gbb - cbl) * gold) * fade
                sparkle = tw > 0.97 and gold > 0.5
            den = F + ED
            if den < 0.6:
                continue
            persp = F / den
            i = int(hw + EX * kx * persp + 0.5)
            j = int(hh - EU * ky * persp + 0.5)
            if i < 0 or j < 0 or i >= W or j >= H:
                continue
            k = j * W + i
            if ED >= zb[k]:
                continue
            zb[k] = ED
            cb[k] = pack(cr, cg, cbl)
            ch = "*" if sparkle else text[(i + j * 5) % tn]
            chb[k] = "." if (q > 0.02 and ch == " ") else ch

    def outline(self, zb, cb):
        """Darken cells just behind a nearer petal edge so the petals stand out."""
        W, H = self.W, self.H
        old = cb[:]
        gap = 0.15
        for j in range(H):
            row = j * W
            for i in range(W):
                k = row + i
                c = old[k]
                if c < 0:
                    continue
                d = zb[k] - gap
                if ((i > 0 and old[k - 1] >= 0 and zb[k - 1] < d) or
                        (i < W - 1 and old[k + 1] >= 0 and zb[k + 1] < d) or
                        (j > 0 and old[k - W] >= 0 and zb[k - W] < d) or
                        (j < H - 1 and old[k + W] >= 0 and zb[k + W] < d)):
                    cb[k] = ((((c >> 16) & 255) * 11 // 20) << 16) | ((((c >> 8) & 255) * 2 // 5) << 8) | ((c & 255) // 2)

    def to_text(self, cb, chb):
        W, H = self.W, self.H
        esc = self.esc
        out, last = [], -2
        for j in range(H):
            row = j * W
            for i in range(W):
                c = cb[row + i]
                if c < 0:
                    out.append(" ")
                    continue
                q = c & 0xF8F8F8
                if q != last:
                    e = esc.get(q)
                    if e is None:
                        e = esc[q] = escape_for(q)
                    out.append(e)
                    last = q
                out.append(chb[row + i])
            out.append("\x1b[K\n" if j < H - 1 else "\x1b[K")
        return "".join(out)


# ---------------------------------------------------------------- main
def fit_to_terminal():
    size = shutil.get_terminal_size((100, 40))
    return max(20, min(size.columns, MAX_COLS)), max(10, min(size.lines - 1, MAX_ROWS)), size


def main():
    if os.name == "nt":
        os.system("")                          # turns on color codes in the Windows console
    cols, rows, size = fit_to_terminal()
    scene = Bloom(cols, rows, TEXT)
    out = sys.stdout
    out.write("\x1b[?25l\x1b[2J\x1b[1m")      # hide cursor, clear, bold letters
    start = time.time()
    last_check = start
    try:
        while True:
            now = time.time()
            if now - last_check > 1.0:          # follow window resizes
                last_check = now
                c, r, s = fit_to_terminal()
                if (c, r) != (scene.W, scene.H):
                    scene = Bloom(c, r, TEXT)
                    out.write("\x1b[2J")
            t = (now - start) % LOOP
            frame = scene.render(t)
            out.write("\x1b[H" + frame)
            out.flush()
            time.sleep(max(0.0, 1.0 / FPS - (time.time() - now)))
    except KeyboardInterrupt:
        pass
    finally:
        out.write("\x1b[0m\x1b[2J\x1b[H\x1b[?25h")
        out.flush()


if __name__ == "__main__":
    main()
