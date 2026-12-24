"""Synthesises every sound in assets/audio from scratch (numpy only, no samples)."""
import sys, wave
from pathlib import Path
import numpy as np
SR = 44100
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "assets/audio")
rng = np.random.default_rng(7)

def T(d): return np.arange(int(SR * d)) / SR
def env(t, a=.003, k=12.): return np.minimum(t / a, 1) * np.exp(-k * t)
def sweep(t, f0, f1, k=10.): return np.sin(2 * np.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-k * t)) / SR)
def saw(f, t, ph=0.): return 2 * ((f * t + ph) % 1) - 1
def noise(t): return rng.uniform(-1, 1, len(t))
def filt(x, lo=0, hi=20000):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (f / hi) ** 4)
    if lo: g = g * (1 - 1 / (1 + (f / lo) ** 4))
    return np.fft.irfft(X * g, len(x))
def save(name, x, peak=.8):
    x = np.tanh(x * 1.2); x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1 if x.ndim == 1 else 2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())

def sfx():
    t = T(.28); save("slash", filt(noise(t), 900, 5200) * np.sin(np.pi * np.minimum(t / .22, 1)) ** 2 + .25 * sweep(t, 900, 240, 14) * env(t, .02, 14))
    t = T(.5); save("dash_slash", filt(noise(t), 500, 7000) * env(t, .03, 7) + .5 * (saw(1, np.cumsum(180 + 900 * np.exp(-6 * t)) / SR)) * env(t, .01, 8))
    t = T(.35); save("melee_hit", sweep(t, 420, 60, 22) * env(t, .001, 14) + .7 * filt(noise(t), 300, 6000) * env(t, .001, 34))
    t = T(.22); save("bullet_hit", sweep(t, 1300, 300, 40) * env(t, .001, 26) + .5 * noise(t) * env(t, .001, 60))
    t = T(.4); save("crit", (np.sin(2 * np.pi * 1760 * t) + .6 * np.sin(2 * np.pi * 2637 * t)) * env(t, .001, 12) + .8 * noise(t) * env(t, .001, 50))
    t = T(.24); b = np.zeros(len(t))
    for i in range(1):
        s = int(i * .028 * SR); u = t[:len(t) - s]; b[s:] += (filt(noise(u), 200, 6500) + sweep(u, 900, 120, 50)) * env(u, .001, 55)
    save("smg", b, .6)
    t = T(.5); save("revolver", (1.3 * sweep(t, 300, 48, 24) + filt(noise(t), 60, 4500)) * env(t, .001, 13), .85)
    t = T(.3); save("semi", (sweep(t, 1500, 180, 40) + .6 * filt(noise(t), 500, 8000)) * env(t, .001, 24), .6)
    t = T(.13); save("hmg", (sweep(t, 400, 80, 45) + filt(noise(t), 100, 4200)) * env(t, .001, 32), .6)
    t = T(.9); save("rail", (sweep(t, 3200, 90, 9) + .6 * saw(1, np.cumsum(60 + 700 * np.exp(-9 * t)) / SR) + .5 * filt(noise(t), 800, 9000)) * env(t, .001, 5.5))
    t = T(1.2); save("charge", (saw(1, np.cumsum(110 + 700 * (t / 1.2) ** 2) / SR) * .4 + np.sin(2 * np.pi * np.cumsum(220 + 1400 * (t / 1.2) ** 2) / SR)) * (t / 1.2), .45)
    t = T(.45); save("cannon", (1.5 * sweep(t, 220, 40, 16) + .6 * filt(noise(t), 40, 1800)) * env(t, .002, 11), .8)
    t = T(1.1); save("explosion", (1.4 * sweep(t, 150, 28, 7) + 1.4 * filt(noise(t), 30, 2400)) * env(t, .002, 5), .9)
    t = T(.3); save("jump", sweep(t, 280, 640, 14) * env(t, .01, 14) + .3 * filt(noise(t), 800, 4000) * env(t, .01, 16), .4)
    t = T(.35); save("walljump", sweep(t, 340, 1050, 13) * env(t, .003, 12) + .6 * filt(noise(t), 200, 3500) * env(t, .001, 28), .5)
    t = T(.35); save("dodge", filt(noise(t), 400, 3800) * np.sin(np.pi * np.minimum(t / .3, 1)) + .3 * sweep(t, 700, 240, 9) * env(t, .02, 9), .5)
    t = T(.12); save("land", (sweep(t, 160, 55, 30) + .4 * filt(noise(t), 100, 1800)) * env(t, .001, 34), .45)
    t = T(.08); save("step", filt(noise(t), 150, 2200) * env(t, .001, 60), .25)
    t = T(.7); save("fly", (filt(noise(t), 300, 3000) + .4 * sweep(t, 200, 800, 4)) * np.sin(np.pi * t / .7), .4)
    t = T(.6); save("anchor", (.6 * saw(1, np.cumsum(120 + 500 * np.exp(-3 * t)) / SR) + filt(noise(t), 900, 8000)) * env(t, .005, 6), .5)
    t = T(.6); save("skill", sum(np.sin(2 * np.pi * f * t) * (t > i * .06) for i, f in enumerate([523, 784, 1047, 1568])) * env(t, .005, 6), .45)
    t = T(.3); save("guard", (np.sin(2 * np.pi * 2093 * t) + np.sin(2 * np.pi * 3322 * t) + .5 * noise(t) * env(t, .001, 60)) * env(t, .001, 14), .6)
    t = T(.4); save("reload", sum((np.roll(filt(noise(t), 900, 6000) * env(t, .001, 70), int(s * SR)) * (t >= s)) for s in (0, .13, .27)), .4)
    t = T(.06); save("switch", sweep(t, 1500, 2300, 30) * env(t, .001, 40), .3)
    t = T(.05); save("ui", np.sin(2 * np.pi * 1400 * t) * env(t, .001, 60), .3)
    t = T(.9); save("death", (sweep(t, 700, 60, 5) * .7 + saw(1, np.cumsum(500 * np.exp(-4 * t)) / SR) * .4 + .3 * noise(t) * env(t, .001, 12)) * env(t, .002, 4.5), .6)
    t = T(.7); save("kill", sum(np.sin(2 * np.pi * f * (t - s)) * (t >= s) * np.exp(-9 * np.maximum(t - s, 0)) for f, s in ((784, 0), (1175, .08), (1568, .16))), .5)
    t = T(.8); save("spawn", (sweep(t, 200, 1500, 4) + .4 * filt(noise(t), 2000, 9000)) * np.sin(np.pi * t / .8) ** 2, .4)
    t = T(.25); save("count", np.sin(2 * np.pi * 880 * t) * env(t, .002, 12), .5)
    t = T(.9); save("go", (np.sin(2 * np.pi * 1760 * t) + .5 * saw(880, t)) * env(t, .002, 5), .5)
    t = T(.5); save("glass", (sum(np.sin(2 * np.pi * f * t) for f in (2489, 3135, 4186, 5274)) * .3 + filt(noise(t), 2500, 12000)) * env(t, .001, 11), .6)

def music():
    """32 bars at 144 BPM: original drum'n'electro loop in F minor."""
    bpm = 144; beat = 60 / bpm; bars = 32; n = int(round(SR * beat * 4 * bars))
    L = np.zeros(n); R = np.zeros(n); side = np.ones(n)
    def add(x, at, g=1., pan=0.):
        i = int(at * SR) % n; idx = (i + np.arange(len(x))) % n     # wraps, so the loop is seamless
        L[idx] += x * g * (1 - max(pan, 0)); R[idx] += x * g * (1 + min(pan, 0))
    mt = lambda m: 440 * 2 ** ((m - 69) / 12)
    chords = [(41, [60, 65, 68, 72]), (37, [61, 65, 68, 73]), (44, [60, 63, 68, 75]), (39, [58, 63, 67, 70])]
    t = T(.32); kick = sweep(t, 190, 46, 26) * env(t, .001, 10)
    t = T(.22); snare = (filt(noise(t), 700, 9000) + .7 * sweep(t, 330, 180, 30)) * env(t, .001, 18)
    t = T(.05); hat = filt(noise(t), 7000, 16000) * env(t, .001, 80)
    t = T(.18); ohat = filt(noise(t), 6000, 15000) * env(t, .001, 18)
    lead = [72, None, 75, 77, None, 80, 79, 77, 75, None, 72, None, 70, 72, None, 68]
    lead2 = [84, None, 82, 80, None, 79, 80, None, 77, None, 75, 77, None, 72, 75, None]
    for bar in range(bars):
        b0 = bar * 4 * beat; sec = bar // 8; root, ch = chords[(bar // 2) % 4]
        drums = not (sec == 2 and bar % 8 < 4)
        if drums:
            for k in (0, 1, 2, 3):
                add(kick, b0 + k * beat, .95); s = int((b0 + k * beat) * SR); w = int(.2 * SR)
                side[s:s + w] = np.minimum(side[s:s + w], np.linspace(.3, 1, w)[:len(side[s:s + w])])
            for k in (1, 3): add(snare, b0 + k * beat, .55)
            if bar % 2: add(snare, b0 + 3.75 * beat, .3)
            for k in range(16): add(hat, b0 + k * beat / 4, .2 if k % 2 else .3, .3 if k % 4 == 1 else -.2)
            for k in range(4): add(ohat, b0 + (k + .5) * beat, .22)
        elif bar % 8 == 3:
            for k in range(16): add(snare, b0 + k * beat / 4, .1 + .03 * k)
        for k in range(16):                                         # rolling bass
            if k % 4 == 0 and drums: continue
            t = T(beat / 4 * .95); f = mt(root + (12 if k % 8 == 6 else 0) - 12 * 0)
            x = filt(saw(f, t) + saw(f * 1.007, t) + .8 * np.sin(2 * np.pi * f / 2 * t), 0, 500 + 900 * ((k % 4) / 3)) * env(t, .003, 7)
            add(x, b0 + k * beat / 4, .5)
        t = T(beat * 4); pad = np.zeros(len(t))
        for m in ch:
            for d in (.994, 1, 1.006): pad += saw(mt(m) * d, t, rng.random())
        pad = filt(pad, 250, 1500 + 700 * sec) * np.minimum(t / .05, 1) * np.minimum((t[-1] - t) / .05, 1)
        add(pad, b0, .045, .2); add(np.roll(pad, 300), b0, .045, -.2)
        for k in range(16):                                         # arpeggio
            t = T(.25); m = ch[(k * 3) % 4] + 12 * (1 + (k // 4) % 2)
            add(filt((saw(mt(m), t) > 0) * 2. - 1, 300, 3600) * env(t, .002, 16), b0 + k * beat / 4, .1, .5 if k % 2 else -.5)
        if sec in (1, 3):
            seq = lead if bar % 4 < 2 or sec == 1 else lead2
            for k, m in enumerate(seq):
                if m is None: continue
                t = T(.42); v = 1 + .004 * np.sin(2 * np.pi * 6 * t)
                x = filt(sum(saw(1, np.cumsum(mt(m) * d * v) / SR) for d in (.995, 1, 1.005)), 200, 4200) * env(t, .005, 6)
                for dl, g in ((0, .15), (beat * .75, .06), (beat * 1.5, .03)): add(x, b0 + k * beat / 4 + dl, g, .35 if dl else 0)
    st = np.stack([L, R], 1)
    duck = side[:, None]; save("music", st * (.35 + .65 * duck), .7)

OUT.mkdir(parents=True, exist_ok=True); sfx(); music()
print("wrote", len(list(OUT.glob("*.wav"))), "files")
