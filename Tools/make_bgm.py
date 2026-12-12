"""BGM を合成して wav に書き出す（44.1 kHz / 16 bit / ステレオ、つなぎ目なくくり返せるループ）。

使い方: python Tools/make_bgm.py 出力フォルダ（全曲で 1 分ほどかかる）
アプリには m4a にして入れる（wav のままだと 6 曲で 27 MB、m4a なら 3 MB ほど）:
  Windows: powershell -File Tools/to_m4a.ps1 -In 出力フォルダ/title_bgm.wav -Out AirHockeyPro/Resources/Music/title_bgm.m4a
  Mac:     afconvert -f m4af -d aac -b 160000 title_bgm.wav title_bgm.m4a

- title_bgm.wav         タイトル画面（128 BPM・16 小節）
- menu_bgm.wav          初期画面・履歴画面（104 BPM・16 小節）
- play_bgm.wav          対戦画面（140 BPM・16 小節）
- play_tension_bgm.wav  対戦画面の残り 10 秒・延長戦で play_bgm に重ねる層（同じ長さ・同じテンポ）
- result_bgm.wav        結果画面（112 BPM・8 小節）
- ready_bgm.wav         2 人対戦の準備画面（96 BPM・8 小節。重低音だけのシンプルなくり返し）

全曲に共通の 4 音のテーマ（ラ・ド・ミ・レ。結果画面は長調でド・ミ・ソ・ファ）を入れている。
ループの最後で鳴った音の残響は、曲の頭に重ねて戻すので、くり返してもつなぎ目で音が切れない。
"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(11)

# ---------------------------------------------------------------- 基本

NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}

def m(name):
    """'A4' 'C#5' 'Bb3' → MIDI 番号"""
    k = NAMES[name[0]]; i = 1
    if name[i] == '#': k += 1; i += 1
    elif name[i] == 'b': k -= 1; i += 1
    return 12 * (int(name[i:]) + 1) + k

def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)

def chord(*names):
    return [m(n) for n in names]

def times(n):
    return np.arange(n) / SR

def noise(n):
    return rng.standard_normal(n)

def highpass(x, times_=2):
    """差分を重ねた高い音だけのノイズ（大きさは標準偏差 1 にそろえる）"""
    for _ in range(times_):
        x = np.diff(x, prepend=0.0)
    return x / (np.std(x) + 1e-12)

def smooth(x, width):
    k = np.ones(width) / width
    return np.convolve(x, k, 'same')

def adsr(n, attack, release_at, release, hold_decay=None):
    """attack 秒で立ち上がり、release_at 秒から release 秒の時定数で消える。hold_decay があれば保持中も減衰"""
    t = times(n)
    e = np.clip(t / max(attack, 1e-4), 0, 1)
    if hold_decay:
        e = e * np.exp(-t / hold_decay)
    e = e * np.where(t < release_at, 1.0, np.exp(-(t - release_at) / release))
    return e

def additive(f, dur, amp, decay=lambda k: 0.0, attack=0.005, release=0.08, vib=0.0, vib_rate=5.5,
             vib_delay=0.15, hold_decay=None, max_k=48):
    """倍音を足して作る音。amp(k) が k 倍音の大きさ、decay(k) がその減り方（毎秒）。
    倍音ごとに減り方を変えると、弾いた直後は明るく、だんだん丸くなる"""
    n = int(SR * (dur + 5 * release))
    t = times(n)
    inst = f * (1 + vib * np.sin(2 * np.pi * vib_rate * t) * np.clip((t - vib_delay) / 0.3, 0, 1))
    ph = 2 * np.pi * np.cumsum(inst) / SR
    out = np.zeros(n)
    for k in range(1, max_k + 1):
        if f * k > 15000:
            break
        a = amp(k)
        if a == 0:
            continue
        d = decay(k)
        out += a * (np.exp(-t * d) if d else 1.0) * np.sin(k * ph + 0.7 * k)
    return out * adsr(n, attack, dur, release, hold_decay)

# ---------------------------------------------------------------- 楽器

def saw_amp(k): return 1.0 / k
def square_amp(k): return 1.0 / k if k % 2 else 0.0

def kick(f0=150, f1=44, length=0.42, decay=0.13, click=0.6):
    n = int(SR * length); t = times(n)
    f = f1 + (f0 - f1) * np.exp(-t / 0.032)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    body += 0.35 * np.tanh(3 * body)
    c = highpass(noise(n), 1) * np.exp(-t / 0.003) * click * 0.3
    return body + c

def snare(tone=190, decay=0.13, tone_amt=0.6):
    n = int(SR * 0.35); t = times(n)
    nz = smooth(highpass(noise(n), 2), 2) * np.exp(-t / decay)
    tn = np.sin(2 * np.pi * tone * t) * np.exp(-t / 0.05) * tone_amt
    return 0.45 * nz + tn

def clap():
    n = int(SR * 0.4); t = times(n)
    nz = smooth(highpass(noise(n), 2), 3)
    env = np.zeros(n)
    for s in (0.0, 0.011, 0.022):
        env += np.where(t >= s, np.exp(-(t - s) / 0.006), 0)
    env += np.where(t >= 0.03, np.exp(-(t - 0.03) / 0.11), 0) * 0.8
    return nz * env * 0.6

def hat(open_=False, bright=1.0):
    n = int(SR * (0.4 if open_ else 0.08)); t = times(n)
    nz = smooth(highpass(noise(n), 3 if bright > 0.8 else 2), 2)
    return nz * np.exp(-t / (0.16 if open_ else 0.022)) * 0.16

def shaker():
    n = int(SR * 0.09); t = times(n)
    nz = highpass(noise(n), 2)
    return nz * np.clip(t / 0.012, 0, 1) * np.exp(-t / 0.03) * 0.12

def crash(length=2.2):
    n = int(SR * length); t = times(n)
    nz = highpass(noise(n), 2)
    return nz * np.exp(-t / 0.7) * 0.18

def tambourine():
    n = int(SR * 0.15); t = times(n)
    nz = highpass(noise(n), 3)
    jingle = sum(np.sin(2 * np.pi * f * t) for f in (5100, 6900, 8300)) * 0.15
    return (smooth(nz, 2) * 0.12 + jingle * 0.25) * np.exp(-t / 0.045)

def pluck(f, dur, bright=1.0):
    return additive(f, dur, saw_amp, decay=lambda k: 4 + 2.6 * k / bright, attack=0.002,
                    release=0.12, hold_decay=0.45)

def pad_voice(f, dur, cutoff=1600):
    return additive(f, dur, lambda k: (1 / k) / (1 + (k * f / cutoff) ** 2), attack=0.35, release=0.7, max_k=24)

def bass(f, dur, cutoff=600, decay=0.5):
    return additive(f, dur, lambda k: (1 / k) / (1 + (k * f / cutoff) ** 2),
                    decay=lambda k: decay * k, attack=0.004, release=0.05) \
        + 0.8 * additive(f, dur, lambda k: 1.0 if k == 1 else 0, attack=0.004, release=0.05)

def sub(f, dur):
    return additive(f, dur, lambda k: {1: 1.0, 2: 0.15}.get(k, 0), attack=0.006, release=0.08)

def lead(f, dur):
    return additive(f, dur, lambda k: (0.6 / k + (0.5 / k if k % 2 else 0)) / (1 + (k * f / 4200) ** 2),
                    attack=0.012, release=0.16, vib=0.006)

def ep(f, dur, decay=1.4):
    """エレピ（FM：鳴らした瞬間だけ金属っぽい響き）"""
    n = int(SR * (dur + 1.2)); t = times(n)
    index = 1.6 * np.exp(-t / 0.25) + 0.25
    y = np.sin(2 * np.pi * f * t + index * np.sin(2 * np.pi * f * t))
    y += 0.25 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.3)
    return y * adsr(n, 0.003, dur, 0.35, hold_decay=decay)

def bell(f, dur):
    n = int(SR * (dur + 2.0)); t = times(n)
    index = 2.2 * np.exp(-t / 0.4)
    y = np.sin(2 * np.pi * f * t + index * np.sin(2 * np.pi * 3.5 * f * t))
    return y * adsr(n, 0.002, dur, 0.9, hold_decay=1.4)

def stab(f, dur, cutoff=1300):
    return additive(f, dur, lambda k: (1 / k) / (1 + (k * f / cutoff) ** 2),
                    decay=lambda k: 6 + 1.5 * k, attack=0.003, release=0.06, hold_decay=0.18)

def piano(f, dur):
    return additive(f, dur, lambda k: (1 / k ** 1.3), decay=lambda k: 1.5 + 1.8 * k,
                    attack=0.002, release=0.15, hold_decay=0.9)

# ---------------------------------------------------------------- 曲を組む

class Song:
    def __init__(self, bpm, bars, tail=3.5):
        self.spb = 60.0 / bpm
        self.loop = int(round(bars * 4 * self.spb * SR))
        self.n = self.loop + int(tail * SR)
        self.buses = {}
        self.duck = np.ones(self.n)

    def at(self, beat):
        return int(round(beat * self.spb * SR))

    def add(self, bus, sig, beat, pan=0.0, gain=1.0):
        st = self.buses.setdefault(bus, np.zeros((2, self.n)))
        i = self.at(beat)
        if i >= self.n:
            return
        sig = sig[:self.n - i] * gain
        th = (pan + 1) * np.pi / 4
        st[0, i:i + len(sig)] += sig * np.cos(th) * 1.4142
        st[1, i:i + len(sig)] += sig * np.sin(th) * 1.4142

    def pump(self, beat, depth=0.55, release=0.16):
        """キックに合わせて、指定した楽器を一瞬小さくする（サイドチェイン）"""
        i = self.at(beat); L = int(SR * 0.6)
        t = times(min(L, self.n - i))
        g = 1 - depth * np.clip(t / 0.004, 0, 1) * np.exp(-t / release)
        self.duck[i:i + len(t)] = np.minimum(self.duck[i:i + len(t)], g)

    def bus(self, name):
        return self.buses.get(name, np.zeros((2, self.n)))

    def finish(self, mixed, peak, lowpass=None):
        x = mixed.copy()
        tail = self.n - self.loop
        x[:, :tail] += x[:, self.loop:]          # 最後の残響を頭に重ねる
        x = x[:, :self.loop]
        if lowpass:                              # くり返しの 1 周に対してかけると、つなぎ目もなめらか
            x = lowpass_fft(x, lowpass)
        x = np.tanh(x / np.max(np.abs(x)) * 1.3) # 軽く押さえて音圧をそろえる
        return x / np.max(np.abs(x)) * peak

def reverb(x, seconds=2.0, dark=0.7, seed=3):
    r = np.random.default_rng(seed)
    L = int(SR * seconds); t = times(L)
    out = np.zeros_like(x)
    for ch in range(2):
        ir = r.standard_normal(L) * np.exp(-t * 6.9 / seconds)
        ir = (1 - dark) * ir + dark * smooth(ir, 12) * 3
        ir[:int(SR * 0.012)] = 0                  # 少し遅れて響き始める
        ir /= np.sqrt(np.sum(ir ** 2))
        size = 1 << int(np.ceil(np.log2(x.shape[1] + L)))
        y = np.fft.irfft(np.fft.rfft(x[ch], size) * np.fft.rfft(ir, size), size)
        out[ch] = y[:x.shape[1]]
    return out

def delay(x, seconds, feedback=0.4, taps=4, pingpong=True):
    d = int(SR * seconds)
    out = np.zeros_like(x)
    for k in range(1, taps + 1):
        g = feedback ** k
        src = x[::-1] if (pingpong and k % 2) else x
        out[:, k * d:] += g * src[:, :x.shape[1] - k * d]
    return out

def lowpass_fft(x, cutoff):
    size = x.shape[1]
    f = np.fft.rfftfreq(size, 1 / SR)
    h = 1 / np.sqrt(1 + (f / cutoff) ** 4)
    return np.fft.irfft(np.fft.rfft(x, axis=1) * h, size, axis=1)

# 共通のテーマ（1 小節）：拍の位置・音・長さ
def theme(root_names, offset=0):
    rhythm = [(0, 0.75), (0.75, 0.75), (1.5, 0.5), (2.0, 2.0)]
    return [(b, m(n) + offset, d) for (b, d), n in zip(rhythm, root_names)]

THEME_MINOR = ['A4', 'C5', 'E5', 'D5']
THEME_MAJOR = ['C5', 'E5', 'G5', 'F5']

# ---------------------------------------------------------------- タイトル

def title():
    s = Song(128, 16)
    prog = [chord('A3', 'C4', 'E4'), chord('F3', 'A3', 'C4'), chord('C4', 'E4', 'G4'), chord('G3', 'B3', 'D4')]
    roots = [m('A1'), m('F1'), m('C2'), m('G1')]
    k = kick()
    for bar in range(16):
        b0 = bar * 4
        c = prog[bar % 4]; r = roots[bar % 4]
        for q in range(4):
            s.add('drums', k, b0 + q, gain=0.85); s.pump(b0 + q)
            s.add('drums', hat(True), b0 + q + 0.5, pan=0.25, gain=0.8)
            s.add('bass', bass(hz(r), 0.22 * s.spb * 2, cutoff=1100), b0 + q + 0.5, gain=0.55)
        if bar >= 4:
            s.add('drums', clap(), b0 + 1, gain=0.9); s.add('drums', clap(), b0 + 3, gain=0.9)
            for e in range(16):
                s.add('drums', hat(False), b0 + e * 0.25, pan=-0.3, gain=0.55 if e % 2 else 0.35)
        # パッド（和音を 1 小節伸ばす。左右に広げる）
        for note in c:
            for pan, det in ((-0.6, -0.12), (0.0, 0.0), (0.6, 0.12)):
                s.add('pad', pad_voice(hz(note + det), 4 * s.spb - 0.2, cutoff=1500), b0, pan=pan, gain=0.07)
        # アルペジオ（16 分で和音を上へ）
        arp = [c[0] + 12, c[1] + 12, c[2] + 12, c[0] + 24]
        for e in range(16):
            s.add('arp', pluck(hz(arp[e % 4]), 0.12), b0 + e * 0.25, pan=0.35 if e % 2 else -0.35, gain=0.16)
    # 後半 8 小節はテーマのメロディ
    melody = []
    for bar, notes in ((8, theme(THEME_MINOR)), (12, theme(THEME_MINOR))):
        melody += [(bar * 4 + b, n, d) for b, n, d in notes]
    melody += [(9 * 4 + 0, m('C5'), 0.75), (9 * 4 + 0.75, m('A4'), 0.75), (9 * 4 + 1.5, m('C5'), 0.5), (9 * 4 + 2, m('E5'), 2)]
    melody += [(10 * 4 + b, n, d) for b, n, d in theme(THEME_MAJOR)]
    melody += [(11 * 4 + 0, m('D5'), 1), (11 * 4 + 1, m('B4'), 1), (11 * 4 + 2, m('G4'), 1), (11 * 4 + 3, m('B4'), 1)]
    melody += [(13 * 4 + 0, m('C5'), 0.75), (13 * 4 + 0.75, m('A4'), 0.75), (13 * 4 + 1.5, m('F5'), 0.5), (13 * 4 + 2, m('E5'), 2)]
    melody += [(14 * 4 + b, n, d) for b, n, d in theme(THEME_MAJOR)]
    melody += [(15 * 4 + 0, m('D5'), 1.5), (15 * 4 + 1.5, m('E5'), 0.5), (15 * 4 + 2, m('G5'), 1), (15 * 4 + 3, m('E5'), 1)]
    for b, n, d in melody:
        dur = d * s.spb * 0.92
        s.add('lead', lead(hz(n), dur), b, pan=-0.15, gain=0.2)
        s.add('lead', lead(hz(n) * 1.004, dur), b, pan=0.15, gain=0.2)
        s.add('lead', lead(hz(n - 12), dur), b, gain=0.08)
    for bar in (0, 8):
        s.add('drums', crash(), bar * 4, pan=0.2, gain=1.0)
    for e in range(8):                                  # 最後の 2 拍はスネアの連打で頭へ戻す
        s.add('drums', snare(), 15 * 4 + 2 + e * 0.25, gain=0.25 + 0.08 * e)

    duck = s.duck
    pad = s.bus('pad') * duck; arp = s.bus('arp') * duck; bs = s.bus('bass') * duck
    ld = s.bus('lead')
    mix = s.bus('drums') + bs + pad + arp + ld
    mix += 0.35 * reverb(pad + arp + 0.6 * ld, 2.2)
    mix += 0.22 * delay(arp + ld, 0.75 * s.spb, 0.35)
    return s.finish(mix, 0.6)

# ---------------------------------------------------------------- 初期画面・履歴画面

def menu():
    s = Song(104, 16)
    prog = [chord('F3', 'A3', 'C4', 'E4'), chord('E3', 'G3', 'B3', 'D4'),
            chord('D3', 'F3', 'A3', 'C4'), chord('C3', 'E3', 'G3', 'B3')]
    roots = [m('F1'), m('E1'), m('D1'), m('C1')]
    swing = lambda e: e * 0.25 + (0.04 if e % 2 else 0)          # 16 分を少し跳ねさせる
    k = kick(f0=120, f1=48, length=0.35, decay=0.1, click=0.2)
    for bar in range(16):
        b0 = bar * 4; c = prog[bar % 4]; r = roots[bar % 4]
        s.add('drums', k, b0, gain=0.8); s.add('drums', k, b0 + 2.5, gain=0.6)
        s.add('drums', snare(tone=210, decay=0.09, tone_amt=0.35), b0 + 1, gain=0.42)
        s.add('drums', snare(tone=210, decay=0.09, tone_amt=0.35), b0 + 3, gain=0.42)
        for e in range(16):
            s.add('drums', shaker(), b0 + swing(e), pan=0.4, gain=0.5 if e % 2 else 0.3)
        # エレピ：1 拍目と 2 拍目の裏
        for pos, g in ((0, 0.16), (1.5, 0.11)):
            for i, note in enumerate(c):
                s.add('keys', ep(hz(note + 12), 1.2 * s.spb), b0 + pos + 0.012 * i, pan=-0.25 + 0.17 * i, gain=g)
        # ベース：キックに合わせて
        s.add('bass', sub(hz(r + 12), 1.4 * s.spb), b0, gain=0.5)
        s.add('bass', sub(hz(r + 12), 1.2 * s.spb), b0 + 2.5, gain=0.45)
        s.add('bass', sub(hz(r + 19), 0.4 * s.spb), b0 + 3.5, gain=0.35)
        # 薄いパッド
        for note in c[1:]:
            s.add('pad', pad_voice(hz(note + 12), 4 * s.spb - 0.2, cutoff=1100), b0, pan=0.0, gain=0.035)
    # ベルのテーマ：4 小節目ごと（Cmaj7 の上で）
    for bar, names in ((3, THEME_MINOR), (7, THEME_MAJOR), (11, THEME_MINOR), (15, THEME_MAJOR)):
        for b, n, d in theme(names, offset=12):
            s.add('bell', bell(hz(n), d * s.spb), bar * 4 + b, pan=0.3, gain=0.09)
    keys = s.bus('keys'); bl = s.bus('bell')
    mix = s.bus('drums') + s.bus('bass') + keys + s.bus('pad') + bl
    mix += 0.3 * reverb(keys + bl + s.bus('pad'), 1.8)
    mix += 0.25 * delay(bl, 0.75 * s.spb, 0.4)
    return s.finish(lowpass_fft(mix, 9000), 0.5)

# ---------------------------------------------------------------- 対戦画面

def play():
    s = Song(140, 16)
    roots = [m('A1')] * 4 + [m('F1')] * 2 + [m('G1')] * 2
    stabs = [chord('A3', 'C4', 'E4')] * 4 + [chord('F3', 'A3', 'C4')] * 2 + [chord('G3', 'B3', 'D4')] * 2
    k = kick(f0=160, f1=42, length=0.38, decay=0.11)
    bass_pat = [0, 0, 12, 0, 0, 12, 0, 10, 0, 0, 12, 0, 0, 12, 7, 10]
    for bar in range(16):
        b0 = bar * 4; r = roots[bar % 8]; c = stabs[bar % 8]
        for q in range(4):
            s.add('drums', k, b0 + q, gain=0.85); s.pump(b0 + q, depth=0.6)
            s.add('drums', hat(True), b0 + q + 0.5, pan=0.2, gain=0.7)
        s.add('drums', clap(), b0 + 1, gain=0.6); s.add('drums', clap(), b0 + 3, gain=0.6)
        for e in range(16):
            s.add('bass', bass(hz(r + bass_pat[e]), 0.2 * s.spb, cutoff=1000, decay=0.9), b0 + e * 0.25, gain=0.42)
        for pos in (1.5, 3.75):
            for note in c:
                s.add('stab', stab(hz(note), 0.2 * s.spb), b0 + pos, pan=-0.2 if pos < 2 else 0.2, gain=0.15)
    for bar in (7, 15):                                   # 8 小節ごとに短い吸い込み
        n = int(SR * 4 * s.spb); t = times(n)
        sw = highpass(noise(n), 2) * (t / t[-1]) ** 2 * 0.25
        s.add('fx', sw, bar * 4, gain=0.6)
    s.add('drums', crash(), 0, gain=0.7); s.add('drums', crash(), 32, gain=0.7)
    duck = s.duck
    mix = s.bus('drums') + s.bus('bass') * duck + s.bus('stab') * duck + s.bus('fx')
    mix += 0.25 * reverb(s.bus('stab') + s.bus('fx'), 1.6)
    # 効果音の邪魔をしないよう、高い音は少し落とす
    return s.finish(lowpass_fft(mix, 7000), 0.5)

def play_tension():
    """残り 10 秒・延長戦で重ねる層：心臓の音、細かいハイハット、高く震える不穏な和音"""
    s = Song(140, 16)
    for bar in range(16):
        b0 = bar * 4
        s.add('beat', kick(f0=80, f1=40, length=0.3, decay=0.08, click=0), b0, gain=0.8)
        s.add('beat', kick(f0=80, f1=40, length=0.3, decay=0.07, click=0), b0 + 0.5, gain=0.55)
        for e in range(16):
            s.add('hat', hat(False), b0 + e * 0.25, pan=0.5 if e % 2 else -0.5, gain=0.5 if e % 4 == 2 else 0.3)
        for note, pan in ((m('A5'), -0.4), (m('C6'), 0.0), (m('D#6'), 0.4)):
            v = additive(hz(note), 4 * s.spb - 0.1, lambda k: {1: 1.0, 2: 0.2, 3: 0.1}.get(k, 0),
                         attack=0.2, release=0.3)
            tt = times(len(v))
            v = v * (0.6 + 0.4 * np.sin(2 * np.pi * (140 / 60 * 4) * tt))    # 16 分で震わせる
            s.add('high', v, b0, pan=pan, gain=0.035)
    mix = s.bus('beat') + s.bus('hat') + s.bus('high')
    mix += 0.3 * reverb(s.bus('high'), 1.6)
    return s.finish(mix, 0.42)

# ---------------------------------------------------------------- 結果画面

def result():
    s = Song(112, 8)
    prog = [chord('C4', 'E4', 'G4'), chord('B3', 'D4', 'G4'), chord('C4', 'E4', 'A4'), chord('C4', 'F4', 'A4')]
    roots = [m('C2'), m('G1'), m('A1'), m('F1')]
    k = kick(f0=140, f1=48, length=0.35, decay=0.1, click=0.3)
    for bar in range(8):
        b0 = bar * 4; c = prog[bar % 4]; r = roots[bar % 4]
        for q in range(4):
            s.add('drums', k, b0 + q, gain=0.8); s.pump(b0 + q, depth=0.35)
        s.add('drums', clap(), b0 + 1, gain=0.7); s.add('drums', clap(), b0 + 3, gain=0.7)
        for e in range(8):
            s.add('drums', tambourine(), b0 + e * 0.5 + 0.25, pan=0.45, gain=0.6)
        for e in range(8):                                # 跳ねるベース（オクターブを行き来）
            s.add('bass', bass(hz(r + (12 if e % 2 else 0)), 0.4 * s.spb, cutoff=800), b0 + e * 0.5, gain=0.45)
        for pos in (0.5, 1.5, 2.5, 3.0, 3.5):            # ピアノの裏打ち
            for i, note in enumerate(c):
                s.add('keys', piano(hz(note + 12), 0.4 * s.spb), b0 + pos, pan=-0.2 + 0.2 * i, gain=0.09)
    melody = []
    for bar, names in ((0, THEME_MAJOR), (4, THEME_MAJOR)):
        melody += [(bar * 4 + b, n, d) for b, n, d in theme(names)]
    melody += [(1 * 4 + 0, m('D5'), 1), (1 * 4 + 1, m('B4'), 1), (1 * 4 + 2, m('G4'), 2)]
    melody += [(2 * 4 + 0, m('E5'), 0.75), (2 * 4 + 0.75, m('C5'), 0.75), (2 * 4 + 1.5, m('E5'), 0.5), (2 * 4 + 2, m('A5'), 2)]
    melody += [(3 * 4 + 0, m('A5'), 1), (3 * 4 + 1, m('G5'), 1), (3 * 4 + 2, m('F5'), 1), (3 * 4 + 3, m('E5'), 1)]
    melody += [(5 * 4 + 0, m('D5'), 1), (5 * 4 + 1, m('G5'), 1), (5 * 4 + 2, m('B5'), 2)]
    melody += [(6 * 4 + 0, m('C6'), 0.75), (6 * 4 + 0.75, m('B5'), 0.75), (6 * 4 + 1.5, m('A5'), 0.5), (6 * 4 + 2, m('E5'), 2)]
    melody += [(7 * 4 + 0, m('F5'), 1), (7 * 4 + 1, m('E5'), 1), (7 * 4 + 2, m('D5'), 1), (7 * 4 + 3, m('G5'), 1)]
    for b, n, d in melody:
        s.add('bell', bell(hz(n), d * s.spb * 0.9), b, pan=0.15, gain=0.13)
        s.add('bell', pluck(hz(n), d * s.spb * 0.6, bright=1.4), b, pan=-0.15, gain=0.07)
    s.add('drums', crash(), 0, gain=0.6)
    duck = s.duck
    keys = s.bus('keys') * duck; bl = s.bus('bell')
    mix = s.bus('drums') + s.bus('bass') * duck + keys + bl
    mix += 0.3 * reverb(keys + bl, 1.8)
    mix += 0.2 * delay(bl, 0.5 * s.spb, 0.35)
    return s.finish(mix, 0.55)

# ---------------------------------------------------------------- 書き出し

# ---------------------------------------------------------------- 2 人対戦の準備画面

def low_bass(f, dur, growl=0.55):
    """重低音：太いサイン波に、2・3 倍音を少しだけ足す（小さなスピーカーでも低音の気配が残るように）"""
    return additive(f, dur, lambda k: {1: 1.0, 2: growl, 3: growl * 0.4}.get(k, 0),
                    decay=lambda k: 0.6 + 0.8 * k, attack=0.008, release=0.12, hold_decay=1.2)

def ready():
    """タブレットを置いて READY を待つあいだ。96 BPM・8 小節。
    深いキックと重低音のベースの短いくり返しだけ。上には低いドローンと、低い木の「コッ」を小さく足す。
    全体も 1.2 kHz より上を落として、高い音を出さない"""
    s = Song(96, 8)
    roots = [m('A1'), m('A1'), m('F1'), m('G1')]
    k = kick(f0=72, f1=36, length=0.55, decay=0.16, click=0.0)
    ghost = kick(f0=60, f1=34, length=0.3, decay=0.1, click=0.0)
    tock = additive(hz(m('A3')), 0.08, lambda q: {1: 1.0, 2: 0.25}.get(q, 0), decay=lambda q: 22.0,
                    attack=0.001, release=0.04)
    for bar in range(8):
        b0 = bar * 4; r = roots[bar % 4]
        # ドン・・(ドッ)・ドン・・
        s.add('drums', k, b0, gain=0.8); s.pump(b0, depth=0.45, release=0.25)
        s.add('drums', ghost, b0 + 1.75, gain=0.35)
        s.add('drums', k, b0 + 2, gain=0.7); s.pump(b0 + 2, depth=0.45, release=0.25)
        s.add('drums', tock, b0 + 3, pan=0.2, gain=0.08)
        # ベース：ドゥーン（付点 4 分）・ドゥン・（小節の最後に 1 オクターブ上へ跳ねる）
        s.add('bass', low_bass(hz(r), 1.4 * s.spb), b0, gain=0.55)
        s.add('bass', low_bass(hz(r), 0.6 * s.spb), b0 + 1.5, gain=0.4)
        s.add('bass', low_bass(hz(r), 1.2 * s.spb), b0 + 2.5, gain=0.45)
        s.add('bass', low_bass(hz(r + 12), 0.4 * s.spb, growl=0.25), b0 + 3.5, gain=0.3)
    # 低いドローン（A2 と E3。8 小節ずっと）
    for note in (m('A2'), m('E3')):
        s.add('pad', pad_voice(hz(note), 8 * 4 * s.spb, cutoff=300), 0, gain=0.05)
    duck = s.duck
    mix = s.bus('drums') + s.bus('bass') * duck + s.bus('pad') * duck
    mix += 0.2 * reverb(s.bus('pad') + s.bus('drums') * 0.3, 1.4, dark=0.9)
    return s.finish(mix, 0.5, lowpass=1200)

# 書き出すファイルの前後に付ける「のりしろ」（フレーム数）。
# 1 周の最後の MARGIN を頭に、最初の MARGIN を終わりに付けておく。
# m4a（AAC）にすると頭に数十ミリ秒の無音とひずみが入るが、アプリ（BGMPlayer）は
# 先頭から MARGIN 進んだところから 1 周ぶんだけを切り出してくり返すので、つなぎ目は途切れない。
# BGMPlayer.margin と同じ値にすること
MARGIN = 8192

def write(path, x, margin=MARGIN):
    if margin:
        x = np.concatenate([x[:, -margin:], x, x[:, :margin]], axis=1)
    data = (np.clip(x.T, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data)

def fresh(fn):
    global rng
    rng = np.random.default_rng(11)
    return fn()

if __name__ == '__main__':
    tracks = {'title_bgm': title, 'menu_bgm': menu, 'play_bgm': play,
              'play_tension_bgm': play_tension, 'result_bgm': result, 'ready_bgm': ready}
    rendered = {name: fresh(fn) for name, fn in tracks.items()}
    for out in sys.argv[1:]:
        for name, x in rendered.items():
            write(f'{out}/{name}.wav', x)
            # 1 周のフレーム数は BGMPlayer.loopFrames に書く
            print(f'{out}/{name}.wav  1 周 {x.shape[1]} フレーム（{x.shape[1] / SR:.2f} 秒）')
