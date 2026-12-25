"""環境聲與腳步聲的生成程式（numpy + scipy，ffmpeg 轉 OGG）。全部是程式合成，沒有取樣任何錄音。
用法：python3 scripts/audio/make_soundscape.py   →  assets/audio/sfx/
迴圈檔做了頭尾交叉淡化，可以無縫循環。"""
import os, subprocess, wave, tempfile
import numpy as np
from scipy.signal import butter, sosfiltfilt, fftconvolve

SR = 32000
R = np.random.default_rng(20261225)
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'audio', 'sfx')


def band(x, lo, hi, order=2):
    return sosfiltfilt(butter(order, [lo, hi], btype='band', fs=SR, output='sos'), x)


def low(x, hi, order=2):
    return sosfiltfilt(butter(order, hi, btype='low', fs=SR, output='sos'), x)


def noise(seconds):
    return R.standard_normal(int(seconds * SR))


def peak(x, level):
    return x / (np.abs(x).max() + 1e-9) * level


def loopable(x, fade=0.8):
    n = int(fade * SR)
    w = np.linspace(0.0, 1.0, n) ** 0.5
    body = x[:-n].copy()
    body[:n] = x[:n] * w + x[-n:] * (1.0 - w ** 2) ** 0.5
    return body


def reverb(x, seconds=0.35, mix=0.22):
    n = int(seconds * SR)
    ir = R.standard_normal(n) * np.exp(-np.linspace(0, 7, n))
    ir = band(ir, 400, 6000)
    wet = fftconvolve(x, ir)[:len(x)]
    return x + peak(wet, np.abs(x).max() + 1e-9) * mix


def write_wav(path, x):
    data = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(SR); f.writeframes(data)


def write_ogg(name, x):
    tmp = tempfile.mktemp(suffix='.wav')
    write_wav(tmp, x)
    dst = os.path.join(OUT, name + '.ogg')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '3', dst], check=True)
    os.remove(tmp)
    print(name, round(len(x) / SR, 1), 's', os.path.getsize(dst) // 1024, 'KB')


# ---------------------------------------------------------------- 湖水拍岸
def lake(seconds=9.0):
    n = int((seconds + 0.8) * SR)
    t = np.arange(n) / SR
    env = np.zeros(n)
    at = 0.0
    while at < seconds + 0.8:
        rise, fall = R.uniform(0.35, 0.6), R.uniform(1.1, 1.9)
        amp = R.uniform(0.45, 1.0)
        k = (t - at)
        swell = np.where(k < 0, 0, np.where(k < rise, (k / rise) ** 2, np.exp(-(k - rise) / (fall * 0.45))))
        env += swell * amp
        at += R.uniform(1.5, 2.6)
    env = low(env, 6.0)
    body = band(noise(n / SR), 220, 1500) * (0.22 + env)
    hiss = band(noise(n / SR), 1800, 6500) * np.clip(env, 0, None) ** 2 * 0.35
    return loopable(peak(body + hiss, 0.55))


# ---------------------------------------------------------------- 白天的鳥
def chirp(f0, f1, seconds, vibrato=0.0, vib_rate=28.0):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    f = np.linspace(f0, f1, n) * (1.0 + vibrato * np.sin(TAU * vib_rate * t))
    phase = np.cumsum(f) * TAU / SR
    return (np.sin(phase) + 0.14 * np.sin(2 * phase)) * np.hanning(n)


TAU = 2 * np.pi


def birds(seconds=12.0):
    n = int((seconds + 0.8) * SR)
    x = np.zeros(n)

    def put(sig, at, gain):
        i = int(at * SR)
        j = min(n, i + len(sig))
        if i < n:
            x[i:j] += sig[:j - i] * gain

    at = 0.6
    while at < seconds:
        kind = R.integers(0, 3)
        gain = R.uniform(0.25, 0.8)
        base = R.uniform(0.9, 1.15)
        if kind == 0:      # 連續幾聲短促下滑
            for k in range(int(R.integers(3, 6))):
                put(chirp(4100 * base, 3100 * base, 0.07), at + k * 0.115, gain)
        elif kind == 1:    # 兩聲長音
            put(chirp(2700 * base, 2350 * base, 0.20, 0.012), at, gain)
            put(chirp(2350 * base, 2050 * base, 0.26, 0.012), at + 0.30, gain * 0.9)
        else:              # 顫音
            for k in range(int(R.integers(8, 14))):
                put(chirp(4600 * base, 4300 * base, 0.028), at + k * 0.045, gain * 0.7)
        at += R.uniform(1.6, 3.4)
    x = reverb(x, 0.4, 0.3)
    bed = band(noise(n / SR), 900, 4200) * 0.012
    return loopable(peak(x, 0.5) + bed)


# ---------------------------------------------------------------- 夜裡的蟲
def crickets(seconds=7.0):
    n = int((seconds + 0.8) * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f, period, gain, pulses in [(4350, 0.46, 0.55, 3), (3920, 0.61, 0.35, 4), (4780, 0.83, 0.22, 2)]:
        gate = np.zeros(n)
        at = R.uniform(0, period)
        while at < seconds + 0.8:
            for k in range(pulses):
                i = int((at + k * 0.031) * SR)
                m = int(0.018 * SR)
                if i + m < n:
                    gate[i:i + m] += np.hanning(m)
            at += period * R.uniform(0.96, 1.05)
        x += np.sin(TAU * f * t + 0.3 * np.sin(TAU * 61 * t)) * gate * gain
    bed = band(noise(n / SR), 2500, 7000) * 0.01
    return loopable(peak(x, 0.42) + bed)


# ---------------------------------------------------------------- 風吹樹
def wind(seconds=9.0):
    n = int((seconds + 0.8) * SR)
    t = np.arange(n) / SR
    swell = 0.55 + 0.25 * np.sin(TAU * t / 4.3 + 1.0) + 0.2 * np.sin(TAU * t / 2.9)
    lowpart = low(noise(n / SR), 420) * swell
    leaves = band(noise(n / SR), 1200, 5200) * np.clip(swell - 0.45, 0, None) ** 2 * 0.5
    return loopable(peak(lowpart + leaves, 0.5))


# ---------------------------------------------------------------- 腳步
def step(kind):
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    if kind == 'grass':
        a = band(noise(n / SR), 500, 3600) * np.minimum(t / 0.008, 1) * np.exp(-t / 0.035)
        b = band(noise(n / SR), 800, 4200) * np.where(t > 0.045, np.exp(-(t - 0.045) / 0.03), 0) * 0.5
        x = a + b
    elif kind == 'dirt':
        x = band(noise(n / SR), 150, 1300) * np.minimum(t / 0.005, 1) * np.exp(-t / 0.04) + np.sin(TAU * 92 * t) * np.exp(-t / 0.03) * 0.5
    elif kind == 'sand':
        x = band(noise(n / SR), 700, 5200) * np.minimum(t / 0.025, 1) * np.exp(-t / 0.06)
    elif kind == 'stone':
        x = band(noise(n / SR), 1400, 5200) * np.exp(-t / 0.006) * 0.8 + np.sin(TAU * R.uniform(130, 160) * t) * np.exp(-t / 0.035) * 0.7
    else:  # wood
        x = sum(np.sin(TAU * f * R.uniform(0.96, 1.04) * t) * np.exp(-t / d) * g for f, d, g in [(205, 0.07, 1.0), (392, 0.05, 0.5), (655, 0.03, 0.25)])
        x = x + band(noise(n / SR), 900, 3000) * np.exp(-t / 0.008) * 0.4
    x *= np.minimum(1.0, (n - np.arange(n)) / (0.02 * SR))
    return peak(x, 0.5)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    write_ogg('amb_lake', lake())
    write_ogg('amb_birds', birds())
    write_ogg('amb_crickets', crickets())
    write_ogg('amb_wind', wind())
    for kind in ['grass', 'dirt', 'sand', 'stone', 'wood']:
        for i in range(3):
            write_wav(os.path.join(OUT, 'step_%s_%d.wav' % (kind, i + 1)), step(kind))
    print('ok')
