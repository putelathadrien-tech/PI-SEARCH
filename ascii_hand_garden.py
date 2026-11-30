#!/usr/bin/env python3
"""Hand and garden: an ASCII animation that lives inside this single file.

A hand points up, a blue spark lights at the fingertip, and a garden of
leaves and flowers bursts out of it, curls into a wreath, then drifts away.

Run:   python ascii_hand_garden.py     (or open it in VS Code and press Run)
Stop:  Ctrl+C
Needs: Python 3.8+ and a terminal with 256 colors. No packages.
Tip:   the picture is tall, so give the terminal lots of rows: drag the
       VS Code terminal panel up (or maximize it) and zoom out with Ctrl+-.
"""
import math
import os
import random
import shutil
import sys
import time

FPS = 15
RAMP = " .:-=+*#%@"
ASPECT = 1.6           # scene height / scene width (the picture is portrait)
MAX_COLS = 90          # bigger than this gets slow in pure Python

# timeline, in seconds
T_SPARK0, T_SPARK1 = 0.9, 2.3      # spark lights up
T_GROW = 2.4                        # garden starts growing out of the finger
T_MORPH = 7.3                       # bush starts curling into a wreath
T_OPEN = 9.3                        # wreath opens up
T_FADE = 10.4                       # wreath starts drifting away
T_EMBER0, T_EMBER1 = 12.3, 13.7     # last little spark at the fingertip
LOOP = 14.6

TIP = (0.60, 0.71)                  # fingertip, in scene units (x 0..1, y 0..ASPECT)
BUSH_C, BUSH_R = (0.63, 0.43), 0.33
RING_C, RING_R = (0.60, 0.63), 0.27

# The hand is built from rounded "capsule" chains: (kind, [(x, y, radius), ...]).
HAND = [
    ("body",    [(0.02, 1.75, 0.17), (0.10, 1.42, 0.16)]),              # wrist
    ("body",    [(0.10, 1.42, 0.17), (0.17, 1.12, 0.16)]),              # palm
    ("body",    [(0.05, 1.26, 0.13), (0.27, 1.20, 0.12)]),              # palm, thumb side
    ("finger",  [(0.22, 1.05, 0.062), (0.42, 0.88, 0.050), (0.60, 0.71, 0.040)]),  # index
    ("finger",  [(0.27, 1.32, 0.064), (0.45, 1.17, 0.052), (0.57, 1.03, 0.040)]),  # thumb
    ("knuckle", [(-0.02, 0.98, 0.060), (0.20, 0.99, 0.058)]),           # curled fingers
    ("knuckle", [(-0.04, 1.09, 0.060), (0.17, 1.10, 0.056)]),
    ("knuckle", [(-0.05, 1.20, 0.056), (0.12, 1.21, 0.052)]),
]


# ---------------------------------------------------------------- helpers
def clamp01(v):
    return 0.0 if v < 0 else 1.0 if v > 1 else v


def smooth(v):
    v = clamp01(v)
    return v * v * (3 - 2 * v)


def ease_out(v):
    v = clamp01(v)
    return 1 - (1 - v) ** 3


def ease_in_out(v):
    v = clamp01(v)
    return 4 * v * v * v if v < 0.5 else 1 - (-2 * v + 2) ** 3 / 2


def chain_dist(px, py, chain):
    """Signed distance from a point to a chain of capsules (negative = inside)."""
    best = 9.0
    for (ax, ay, ar), (bx, by, br) in zip(chain, chain[1:]):
        dx, dy = bx - ax, by - ay
        h = clamp01(((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy))
        d = math.hypot(px - ax - dx * h, py - ay - dy * h) - (ar + (br - ar) * h)
        if d < best:
            best = d
    return best


_cube = (0, 95, 135, 175, 215, 255)


def color256(r, g, b):
    """Nearest xterm-256 color-cube index for 0..255 r, g, b."""
    def lvl(v):
        return min(range(6), key=lambda i: abs(_cube[i] - v))
    return 16 + 36 * lvl(r) + 6 * lvl(g) + lvl(b)


# ---------------------------------------------------------------- scene
class Garden:
    def __init__(self, cols, rows):
        self.W, self.H = cols, rows
        self.n = cols * rows
        self.cell = 1.0 / cols                      # cell width in scene units
        self.code_cache = {}
        self._build_hand()
        self._build_leaves()

    # -- the hand never changes shape, so shade it once
    def _build_hand(self):
        W, H, cw = self.W, self.H, self.cell
        line = 0.55 * cw
        self.hand = []
        for j in range(H):
            y = (j + 0.5) * 2 * cw
            for i in range(W):
                x = (i + 0.5) * cw
                dists = [(kind, chain_dist(x, y, ch)) for kind, ch in HAND]
                d = min(dd for _, dd in dists)
                if d < 0:
                    depth = clamp01(-d / 0.06) ** 0.7
                    lum = 0.30 + 0.45 * depth
                    lum += 0.15 * clamp01(1.15 - y) * depth         # light from above
                    lum *= 1 - 0.35 * clamp01((y - 1.25) / 0.35)      # darker toward the wrist
                    # red-orange at the edges, peach inside
                    r, g, b = 0.95, 0.30 + 0.38 * depth, 0.25 + 0.30 * depth
                    crease = any(k != "body" and abs(dd) < line for k, dd in dists) and d < -line
                    if crease:
                        lum *= 0.45
                        r, g, b = 0.85, 0.30, 0.25
                    self.hand.append((j * W + i, lum, r, g, b))
                elif d < 0.05:
                    lum = 0.42 * (1 - d / 0.05) ** 1.6                # red glow around the edge
                    if lum > 0.04:
                        self.hand.append((j * W + i, lum, 1.0, 0.16, 0.10))

    # -- every leaf and flower gets a place in the bush and in the wreath
    def _build_leaves(self):
        rnd = random.Random(11)
        tx, ty = TIP
        self.leaves = []
        count = int(self.n * 0.55)
        a_tl = math.atan2(-1, -1)                    # top-left of the wreath goes last
        for _ in range(count):
            kind = rnd.random()
            a = rnd.random() * 2 * math.pi
            rr = BUSH_R * rnd.random() ** 0.5 * (1.22 if rnd.random() < 0.08 else 1.0)
            bx = BUSH_C[0] + math.cos(a) * rr * 1.08
            by = BUSH_C[1] + math.sin(a) * rr * 0.95
            ra = rnd.random() * 2 * math.pi
            rad = RING_R + rnd.gauss(0, 0.045)
            rx = math.cos(ra) * rad
            ry = math.sin(ra) * rad
            if kind < 0.58:
                # dark leafy base that fills the bush
                f = rnd.random()
                col = (0.10 + 0.25 * f, 0.55 + 0.25 * f, 0.20 + 0.25 * (1 - f))
                lum = 0.22 + 0.22 * rnd.random()
                length = 0.02 + 0.03 * rnd.random()
            elif kind < 0.955:
                # bright yellow-green leaf strokes
                f = rnd.random()
                col = (0.45 + 0.50 * f, 0.90 + 0.10 * f, 0.10 + 0.10 * f) if rnd.random() < 0.8 \
                    else (0.10, 0.80, 0.70)
                lum = 0.60 + 0.40 * rnd.random()
                length = 0.03 + 0.04 * rnd.random()
            else:
                # flowers
                col = rnd.choice([(1.0, 0.22, 0.30), (0.95, 0.30, 0.80),
                                  (0.60, 0.30, 1.00), (1.0, 0.55, 0.15)])
                lum = 0.65 + 0.35 * rnd.random()
                length = 0.02 + 0.015 * rnd.random()
            dist = math.hypot(bx - tx, by - ty)
            closeness = (math.cos(ra - a_tl) + 1) / 2
            self.leaves.append({
                "bush": (bx, by),
                "ring": (rx, ry),
                "birth": T_GROW + 1.9 * clamp01(dist / 0.6) + rnd.random() * 0.5,
                "morph": T_MORPH + rnd.random() * 0.8,
                "death": T_FADE + 1.7 * closeness + rnd.random() * 0.5,
                "col": col,
                "lum": lum,
                "ang": rnd.random() * math.pi,
                "len": length,
                "ph": rnd.random() * 6.283,
            })
        # dim base leaves first, bright ones drawn on top
        self.leaves.sort(key=lambda lf: lf["lum"])

    # -- draw one frame into the light buffers
    def render(self, t, hand_alpha=1.0):
        n, W, H = self.n, self.W, self.H
        L = [0.0] * n
        R = [0.0] * n
        G = [0.0] * n
        B = [0.0] * n

        # hand
        breathe = hand_alpha * (0.96 + 0.04 * math.sin(t * 1.7))
        for idx, lum, r, g, b in self.hand:
            L[idx] = lum * breathe
            R[idx], G[idx], B[idx] = r, g, b

        # leaves and flowers
        tx, ty = TIP
        open_k = 1 + 0.16 * smooth((t - T_OPEN) / 1.2)
        for lf in self.leaves:
            if t < lf["birth"]:
                continue
            grow = ease_out((t - lf["birth"]) / 0.9)
            bx, by = lf["bush"]
            x = tx + (bx - tx) * grow
            y = ty + (by - ty) * grow
            k = ease_in_out((t - lf["morph"]) / 1.6)
            if k > 0:
                rx, ry = lf["ring"]
                rx = RING_C[0] + rx * open_k
                ry = RING_C[1] + ry * open_k
                x += (rx - x) * k
                y += (ry - y) * k
            x += math.sin(t * 2.3 + lf["ph"]) * 0.004
            y += math.cos(t * 1.9 + lf["ph"]) * 0.004
            alpha = 1.0
            if t > lf["death"]:
                q = (t - lf["death"]) / 0.9
                if q >= 1:
                    continue
                alpha = 1 - q
                ox, oy = x - RING_C[0], y - RING_C[1]
                x += ox * q * 0.35
                y += oy * q * 0.35 + q * q * 0.07
            lum = lf["lum"] * alpha * (0.4 + 0.6 * grow) * (0.85 + 0.15 * math.sin(t * 4 + lf["ph"]))
            if lum < 0.04:
                continue
            r, g, b = lf["col"]
            # a leaf is a short streak of 1-3 cells
            cx, cy = x * W, y * W / 2
            steps = max(1, int(lf["len"] * grow * W + 0.5))
            ca, sa = math.cos(lf["ang"]), math.sin(lf["ang"]) * 0.5
            for s in range(steps):
                off = s - (steps - 1) / 2
                i = int(cx + ca * off)
                j = int(cy + sa * off)
                if 0 <= i < W and 0 <= j < H:
                    idx = j * W + i
                    v = lum * (1 - 0.25 * abs(off) / steps)
                    if v > 0.25 or v > L[idx]:
                        L[idx] = v
                        R[idx], G[idx], B[idx] = r, g, b

        # blue spark at the fingertip (and a last little ember at the end)
        s = smooth((t - T_SPARK0) / (T_SPARK1 - T_SPARK0)) * (1 - smooth((t - T_GROW - 0.4) / 1.3))
        ember = smooth((t - T_EMBER0) / 0.4) * (1 - smooth((t - T_EMBER1 + 0.5) / 0.5)) * 0.45
        s = max(s, ember)
        if s > 0.01:
            pulse = 0.85 + 0.15 * math.sin(t * 11)
            rad = (0.05 + 0.10 * s) * pulse
            sx, sy = TIP[0] + 0.035, TIP[1] - 0.05
            i0, i1 = max(0, int((sx - 2.2 * rad) * W)), min(W - 1, int((sx + 2.2 * rad) * W))
            j0, j1 = max(0, int((sy - 2.2 * rad) * W / 2)), min(H - 1, int((sy + 2.2 * rad) * W / 2))
            for j in range(j0, j1 + 1):
                y = (j + 0.5) * 2 / W
                for i in range(i0, i1 + 1):
                    x = (i + 0.5) / W
                    d = math.hypot(x - sx, y - sy) / rad
                    v = s * 1.1 * math.exp(-d * d * 1.3)
                    if v < 0.05:
                        continue
                    idx = j * W + i
                    hot = clamp01((v - 0.6) / 0.4)
                    nr, ng, nb = 0.15 + 0.55 * hot, 0.55 + 0.40 * hot, 1.0
                    w = v / (v + 0.4 * L[idx] + 1e-6)
                    R[idx] = R[idx] * (1 - w) + nr * w
                    G[idx] = G[idx] * (1 - w) + ng * w
                    B[idx] = B[idx] * (1 - w) + nb * w
                    L[idx] = min(1.0, max(L[idx], v) + 0.3 * min(L[idx], v))
            # a few sparkles drifting around the spark
            for k in range(10):
                a = k * 2.4 + t * (1.5 + 0.2 * k)
                d = rad * (1.3 + 0.6 * math.sin(t * 3 + k))
                i = int((sx + math.cos(a) * d) * W)
                j = int((sy + math.sin(a) * d) * W / 2)
                if 0 <= i < W and 0 <= j < H:
                    idx = j * W + i
                    L[idx] = max(L[idx], 0.5 * s)
                    R[idx], G[idx], B[idx] = 0.5, 0.85, 1.0

        return self._to_text(L, R, G, B)

    # -- turn the light buffers into colored characters
    def _to_text(self, L, R, G, B):
        W, H = self.W, self.H
        out, last = [], -1
        cache = self.code_cache
        for j in range(H):
            for i in range(W):
                idx = j * W + i
                lum = L[idx]
                if lum < 0.05:
                    out.append(" ")
                    continue
                if lum > 1:
                    lum = 1.0
                ch = RAMP[min(9, 1 + int(lum * 9))]
                m = max(R[idx], G[idx], B[idx], 1e-6)
                k = (0.45 + 0.55 * lum) * 255 / m
                key = (int(R[idx] * k) >> 3, int(G[idx] * k) >> 3, int(B[idx] * k) >> 3)
                col = cache.get(key)
                if col is None:
                    col = cache[key] = color256(key[0] << 3, key[1] << 3, key[2] << 3)
                if col != last:
                    out.append("\x1b[38;5;%dm" % col)
                    last = col
                out.append(ch)
            out.append("\x1b[K\n" if j < H - 1 else "\x1b[K")
        return "".join(out)


# ---------------------------------------------------------------- main
def fit_to_terminal():
    size = shutil.get_terminal_size((80, 40))
    rows_avail = max(10, size.lines - 1)
    cols = int(rows_avail * 2 / ASPECT)
    cols = max(24, min(cols, size.columns, MAX_COLS))
    rows = min(int(cols * ASPECT / 2), rows_avail)
    return cols, rows, size


def main():
    if os.name == "nt":
        os.system("")                      # turns on color codes in the Windows console
    cols, rows, size = fit_to_terminal()
    scene = Garden(cols, rows)
    sys.stdout.write("\x1b[?25l\x1b[2J")   # hide cursor, clear screen
    start = time.time()
    last_check = start
    try:
        while True:
            frame_start = time.time()
            if frame_start - last_check > 1.0:          # follow window resizes
                last_check = frame_start
                c, r, s = fit_to_terminal()
                if (c, r) != (scene.W, scene.H) or s != size:
                    size = s
                    scene = Garden(c, r)
                    sys.stdout.write("\x1b[2J")
            elapsed = frame_start - start
            t = elapsed % LOOP
            frame = scene.render(t, hand_alpha=smooth(elapsed / 1.0))
            sys.stdout.write("\x1b[H" + frame)
            sys.stdout.flush()
            time.sleep(max(0.0, 1.0 / FPS - (time.time() - frame_start)))
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write("\x1b[0m\x1b[2J\x1b[H\x1b[?25h")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
