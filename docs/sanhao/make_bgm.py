# 原創背景音樂：五聲音階、慢板，木琴／撥弦旋律 + 溫暖鋪底 + 低音。全部用程式合成，沒有取樣。
import numpy as np, wave
SR = 44100
BPM = 72
beat = 60 / BPM
bars = 16
total = bars * 4 * beat
N = int(total * SR) + SR * 3
L = np.zeros(N); R = np.zeros(N)
rng = np.random.default_rng(7)

def hz(m): return 440.0 * 2 ** ((m - 69) / 12)

def pluck(freq, dur, amp):
    # Karplus-Strong 撥弦
    n = int(dur * SR); p = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, p); out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        buf[i % p] = 0.5 * (buf[i % p] + buf[(i + 1) % p]) * 0.996
    env = np.minimum(1, np.arange(n) / (0.004 * SR))
    return out * env * amp

def mallet(freq, dur, amp):
    t = np.arange(int(dur * SR)) / SR
    tone = np.sin(2*np.pi*freq*t) + 0.25*np.sin(2*np.pi*freq*4*t)*np.exp(-t*9) + 0.1*np.sin(2*np.pi*freq*2*t)
    return tone * np.exp(-t * 2.6) * np.minimum(1, t / 0.003) * amp

def pad(freqs, dur, amp):
    t = np.arange(int(dur * SR)) / SR
    s = np.zeros_like(t)
    for f in freqs:
        for d in (-0.15, 0.15):
            s += np.sin(2*np.pi*(f + d)*t) + 0.2*np.sin(2*np.pi*(f*2 + d)*t)
    a = 1.2
    env = np.minimum(1, t / a) * np.minimum(1, (dur - t) / a)
    return s / (len(freqs) * 2) * env * amp

def add(sig, start, pan=0.0):
    i = int(start * SR); j = min(N, i + len(sig))
    L[i:j] += sig[: j - i] * (1 - max(0, pan)); R[i:j] += sig[: j - i] * (1 + min(0, pan))

# D 大調：D Bm G A，每兩小節換一次
chords = [[62, 66, 69], [59, 62, 66], [55, 59, 62], [57, 61, 64]]
bassn = [38, 35, 31, 33]
for b in range(0, bars, 2):
    c = (b // 2) % 4
    add(pad([hz(m) for m in chords[c]], 8 * beat + 1.0, 0.16), b * 4 * beat, 0)
    for k in range(2):
        add(pluck(hz(bassn[c]), 3.2, 0.12), (b + k) * 4 * beat, 0)
        tb = np.arange(int(3.0 * SR)) / SR
        add(np.sin(2*np.pi*hz(bassn[c])*tb) * np.exp(-tb*1.1) * np.minimum(1, tb/0.02) * 0.30, (b + k) * 4 * beat, 0)
        add(pluck(hz(bassn[c] + 7), 2.0, 0.12), (b + k) * 4 * beat + 2 * beat, 0)

# 旋律：D 五聲（D E F# A B），以 8 分音符為單位，0 = 休止
D5 = {"D": 74, "E": 76, "F": 78, "A": 81, "B": 83, "d": 86, "a": 69, "b": 71, "f": 66}
phrases = [
 "F . A . B . A F E . D . . . . .",
 "E . F . A . . B A . F . E . . .",
 "F . A . d . B . A . F . E D . .",
 "b . D . E . F E D . . . . . . .",
 "A . . B d . B A F . . E F . . .",
 "E . D . b . D . E . . . . . . .",
 "F . A . B . d . B A F . E . . .",
 "E . F . E . D . . . . . . . . .",
]
step = beat / 2
for p, ph in enumerate(phrases):
    notes = ph.split()
    for k, n in enumerate(notes):
        if n == ".": continue
        start = (p * 2 * 4 * beat) + k * step
        f = hz(D5[n])
        add(mallet(f, 2.4, 0.30), start, -0.25)
        add(pluck(f * 2, 1.4, 0.05), start + 0.012, 0.3)

# 回聲（簡單的雙聲道延遲）
def echo(x, delay, fb):
    d = int(delay * SR); y = x.copy()
    for i in range(d, len(y)): y[i] += y[i - d] * fb
    return y
L2 = echo(L, 0.37, 0.28); R2 = echo(R, 0.43, 0.28)
# 讓尾巴繞回開頭，循環播放時不斷音
loop = int(total * SR)
for X in (L2, R2):
    X[:N - loop] += X[loop:N]
L2 = L2[:loop]; R2 = R2[:loop]
from scipy.signal import butter, sosfiltfilt
sos = butter(4, 4200, btype="low", fs=SR, output="sos")
L2 = sosfiltfilt(sos, L2); R2 = sosfiltfilt(sos, R2)
peak = max(np.abs(L2).max(), np.abs(R2).max())
st = np.stack([L2, R2], 1) / peak * 0.6
with wave.open("bgm_yongan.wav", "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((st * 32767).astype(np.int16).tobytes())
print("seconds", loop / SR)
