"""iOS 版で足した効果音を合成して wav に書き出す（44.1 kHz / 16 bit / モノラル）。"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(7)

def env(t, attack, tau):
    a = np.clip(t / attack, 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / tau)

def write(path, x, peak=0.8):
    x = x / np.max(np.abs(x)) * peak
    fade = int(SR * 0.004)
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (x * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data)

def tone(t, f, harmonics=(1, .45, .25, .12), detune=0.0):
    out = np.zeros_like(t)
    for k, a in enumerate(harmonics, start=1):
        out += a * np.sin(2 * np.pi * f * k * t)
        if detune:
            out += a * 0.6 * np.sin(2 * np.pi * f * k * (1 + detune) * t + 1.3)
    return out

# ---- ボタン：短く軽い「ポン」（高い音から少し下がる）+ ごく短い打撃音
def button():
    n = int(SR * 0.09); t = np.arange(n) / SR
    f = 700 + 700 * np.exp(-t / 0.012)                 # 1400 Hz → 700 Hz
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(phase) + 0.25 * np.sin(2 * phase)) * env(t, 0.0015, 0.022)
    noise = rng.standard_normal(n)
    noise = np.convolve(noise, np.ones(4) / 4, 'same') * env(t, 0.0005, 0.003)
    return body + 0.35 * noise

# ---- WIN：下から駆け上がる 3 音 → 和音で伸ばす + きらきら + 低い「ドン」
def win():
    dur = 1.5; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    def put(start, sig):
        i = int(start * SR); x[i:i + len(sig)] += sig[:n - i]
    notes = [(0.00, 392.0), (0.08, 523.25), (0.16, 659.25)]      # G4 C5 E5
    for s, f in notes:
        m = int(SR * 0.35); tt = np.arange(m) / SR
        put(s, 0.55 * tone(tt, f, detune=0.004) * env(tt, 0.004, 0.09))
    m = int(SR * (dur - 0.26)); tt = np.arange(m) / SR
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * tt) * np.clip((tt - 0.15) / 0.3, 0, 1)
    chord = sum(a * tone(tt, f * vib, detune=0.003) for f, a in
                [(523.25, .5), (659.25, .45), (783.99, .55), (1046.5, .4)])
    put(0.26, chord * env(tt, 0.006, 0.45))
    kick_n = int(SR * 0.16); kt = np.arange(kick_n) / SR
    kf = 50 + 90 * np.exp(-kt / 0.03)
    put(0.26, 0.9 * np.sin(2 * np.pi * np.cumsum(kf) / SR) * env(kt, 0.002, 0.05))
    for i in range(14):                                          # きらきら
        s = 0.28 + i * 0.055 + rng.uniform(0, 0.02)
        f = rng.choice([2093, 2349.3, 2637, 3136, 3520])
        m = int(SR * 0.18); tt = np.arange(m) / SR
        put(s, 0.12 * (1 - i / 16) * np.sin(2 * np.pi * f * tt) * env(tt, 0.002, 0.04))
    return x

def lowpass(x, cutoff):
    """1 次のローパス。cutoff は Hz（配列なら時間とともに変わる）"""
    c = np.broadcast_to(np.asarray(cutoff, float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc); y[i] = acc
    return y

def saw(t, f):
    ph = np.cumsum(np.broadcast_to(f, t.shape)) / SR
    return 2 * (ph % 1) - 1

def kick(dur=0.22, f0=150, f1=45, tau=0.07):
    n = int(SR * dur); t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.035)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.002, tau)

# ---- 延長戦：「ジャン！」（不安な和音が震える）→ 心臓の音「ドクン、ドクン」が速まる
#      → 細く高い音がじわじわ上がって、解決しないまま切れる（＝次の 1 点で決まる）
def overtime():
    dur = 2.1; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    def put(start, sig, gain=1.0):
        i = int(start * SR); x[i:i + len(sig)] += gain * sig[:n - i]
    # 衝撃：低いドン + シンバル + 減三和音（A C E♭ A）を細かく震わせる
    put(0.0, kick(0.35, 130, 38, 0.14), 1.0)
    noise = rng.standard_normal(int(SR * 0.9)); nt = np.arange(len(noise)) / SR
    put(0.0, (noise - lowpass(noise, 3000)) * env(nt, 0.002, 0.25), 0.22)
    m = int(SR * 1.6); tt = np.arange(m) / SR
    chord = np.zeros(m)
    for f, a in [(110.0, .6), (130.81, .5), (155.56, .5), (220.0, .45), (311.13, .25)]:
        for d in (-0.005, 0.0, 0.006):
            chord += a * saw(tt, np.full(m, f * (1 + d)))
    chord = lowpass(chord, 2600 * np.exp(-tt / 0.5) + 500)
    trem = 0.65 + 0.35 * np.sin(2 * np.pi * 13 * tt)
    put(0.0, chord * trem * env(tt, 0.004, 0.45), 0.30)
    # 心臓の音：ドクン（2 打）を 2 回、2 回目は間が詰まる
    def beat(gain):
        return kick(0.2, 75, 42, 0.06) * gain
    for s, g in [(0.62, 0.75), (0.80, 0.55), (1.18, 0.85), (1.33, 0.65)]:
        put(s, beat(g))
    # 高くて細い音：じわじわ上がり、大きくなって、解決しないまま切れる
    m = int(SR * 1.6); tt = np.arange(m) / SR
    f = 880 * 2 ** ((3 / 12) * (tt / 1.6))                        # A5 から短 3 度ぶん上がる
    shine = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.4 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR)
    shine *= (0.5 + 0.5 * np.sin(2 * np.pi * 7 * tt)) * np.clip(tt / 1.3, 0, 1) ** 2
    shine *= np.clip((1.6 - tt) / 0.06, 0, 1)
    put(0.45, shine, 0.10)
    return x

# ---- スタート：押した瞬間の「ダン！」→ 0.8 秒かけて駆け上がるうねり（スネアの連打が速まる）
#      → いちばん高まったところで切れて、すぐ「3」が鳴る
def start(stab=True):
    dur = 0.95; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    def put(start, sig, gain=1.0):
        i = int(start * SR); x[i:i + len(sig)] += gain * sig[:n - i]
    # 押した瞬間：低いドン + 明るい sus4 の和音（まだ解決しない響き）
    if stab:
        put(0.0, kick(0.25, 160, 45, 0.08), 1.0)
    m = int(SR * 0.3); tt = np.arange(m) / SR
    chord = sum(a * tone(tt, f, detune=0.004) for f, a in [(293.66, .5), (392.0, .45), (440.0, .45), (587.33, .35)])
    if stab:
        put(0.0, chord * env(tt, 0.003, 0.07), 0.45)
    # うねり：のこぎり波が 1 オクターブ上がり、こもった音から明るい音に
    rise_start, rise_len = 0.08, 0.80
    m = int(SR * rise_len); tt = np.arange(m) / SR; k = tt / rise_len
    f = 146.83 * 2 ** (k ** 1.6)                                  # D3 → D4
    riser = sum(saw(tt, f * r) for r in (1, 1.005, 1.5, 2.0))
    riser = lowpass(riser, 300 + 5000 * k ** 2)
    noise = rng.standard_normal(m)
    riser += 0.6 * (noise - lowpass(noise, 1500 + 6000 * k))
    riser *= k ** 2.2 * np.clip((rise_len - tt) / 0.012, 0, 1)
    put(rise_start, riser, 0.22)
    # スネアの連打：間が 0.14 秒から 0.035 秒へ詰まり、だんだん強く
    s = 0.12
    while s < 0.86:
        k = (s - 0.12) / 0.74
        hit_n = int(SR * 0.06); ht = np.arange(hit_n) / SR
        hn = rng.standard_normal(hit_n)
        hit = (hn - lowpass(hn, 1800)) * env(ht, 0.001, 0.018) + 0.5 * np.sin(2 * np.pi * 190 * ht) * env(ht, 0.001, 0.02)
        put(s, hit, 0.12 + 0.35 * k)
        s += 0.14 - 0.105 * k
    return x

# ---- 時間切れ：やや高めのブザーで「ぷっ・ぷー」（短く 1 回、間をあけて長く 1 回）
def timeup():
    dur = 1.0; n = int(SR * dur); t = np.arange(n) / SR
    body = sum(a * saw(t, np.full(n, f)) for f, a in [(392.0, 1.0), (392.0 * 1.006, .7), (466.16, .6), (196.0, .4)])
    body = lowpass(body, 3200)
    am = 1 + 0.15 * np.sin(2 * np.pi * 31 * t)                    # ブザーらしいうなり
    def gate(a, b):
        return np.clip((t - a) / 0.006, 0, 1) * np.clip((b - t) / 0.02, 0, 1)
    shape = gate(0.0, 0.15) + gate(0.25, 0.95)                    # ぷっ（0.15 秒）→ 間 → ぷー（0.7 秒）
    return body * am * shape

# ---- 結果画面：勝った側の帯が差し込む「シュッ」
def whoosh():
    dur = 0.42; n = int(SR * dur); t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    sweep = 300 + 5000 * np.sin(np.pi * np.clip(t / 0.36, 0, 1)) ** 2
    hi = lowpass(noise, sweep) - lowpass(noise, sweep * 0.25)       # 帯域を絞った風の音
    shape = np.sin(np.pi * np.clip(t / 0.38, 0, 1)) ** 1.5
    return hi * shape

# ---- 結果画面：得点が出る「ピコン」
def score_pop():
    dur = 0.32; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    for s, f in [(0.0, 1318.5), (0.07, 1975.5)]:                 # E6 → B6
        i = int(s * SR); tt = t[:n - i]
        x[i:] += tone(tt, f, harmonics=(1, .3, .1)) * env(tt, 0.002, 0.06)
    return x

# ---- 対戦カード画面の VS：お腹に響く重低音の「ドゥーン」
#      iPad のスピーカーは 100 Hz より下がほとんど出ないので、低音を歪ませて倍音を足し、
#      小さなスピーカーでも「低くて重い」と感じるようにしている
def vs_hit():
    dur = 1.3; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    # 本体：90 Hz から 34 Hz へ沈んでいく長いサブベース
    f = 34 + 56 * np.exp(-t / 0.09)
    sub = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.002, 0.42)
    x += 1.0 * sub
    # 歪ませた同じ音（倍音で小さなスピーカーにも低音を感じさせる）
    x += 0.45 * np.tanh(4.0 * sub) * env(t, 0.002, 0.25)
    # 1 オクターブ下に沈むうなり（のこぎり波をこもらせて）
    m = int(SR * 1.0); tt = np.arange(m) / SR
    growl = sum(saw(tt, np.full(m, 41.2 * r)) for r in (1, 1.01, 0.995))
    growl = lowpass(lowpass(growl, 220), 220) * env(tt, 0.01, 0.35)
    x[:m] += 0.55 * growl
    # 叩いた瞬間の短いアタック（低めのノイズ）
    noise = rng.standard_normal(int(SR * 0.08)); nt = np.arange(len(noise)) / SR
    x[:len(noise)] += 0.5 * lowpass(noise, 900) * env(nt, 0.0008, 0.015)
    return x

# ---- 対戦カード画面の帯が差し込む「シュッ」。帯は差し込み始めがいちばん速く、0.15 秒ほどでほぼ止まるので、
#      音も鳴り始めがいちばん強く高く、帯の速さ（(1 - t / 0.3) の 2 乗）に合わせて弱く低くなる。
#      結果画面の「シュッ」（whoosh）はゆっくりふくらむので、こちらとは別に作る
def band_swish():
    dur = 0.34; n = int(SR * dur); t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    pre = 0.03                                                     # 帯が動き出す 0.03 秒前から少しだけ鳴らす
    speed = np.where(t < pre, (t / pre) ** 2 * 0.5, np.clip(1 - (t - pre) / 0.3, 0, 1) ** 2)
    sweep = 400 + 6000 * speed
    hi = lowpass(noise, sweep) - lowpass(noise, sweep * 0.25)
    return hi * speed

# ---- 対戦カード画面の VS の「ドゥン」：重低音（vs_hit）に、小さなスピーカーでもはっきり聞こえる
#      中低音の「ドゥン」（110 Hz → 55 Hz を歪ませたもの）と、叩いた瞬間の「パン」を重ねる
def vs_boom():
    v = vs_hit(); v = v / np.max(np.abs(v))
    n = len(v); t = np.arange(n) / SR
    f = 55 + 55 * np.exp(-t / 0.06)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR)
    boom = lowpass(np.tanh(5.0 * body), 1600) * env(t, 0.001, 0.32)
    noise = rng.standard_normal(int(SR * 0.05)); nt = np.arange(len(noise)) / SR
    x = 0.8 * v + 0.55 * boom
    x[:len(noise)] += 0.45 * lowpass(noise, 3000) * env(nt, 0.0005, 0.012)
    return x

# ---- 対戦カード画面（3.4 秒）：帯ごとに、差し込む「シュッ」（帯の動きと同時）。
#      赤（0.35 秒）→ 間（音なしで焦らす）→ 青（1.05 秒）→ 1.55 秒に VS の「ドゥン」
#      → 最後の 1 秒ほどで駆け上がり、対戦画面に切り替わる瞬間に切れる。時間は MatchIntroView と同じ
def intro():
    dur = 3.4; n = int(SR * dur)
    x = np.zeros(n)
    def put(start, sig, gain=1.0):
        i = int(start * SR); x[i:i + len(sig)] += gain * sig[:n - i]
    w = band_swish(); w = w / np.max(np.abs(w))
    red, blue, vs = 0.35, 1.05, 1.55
    put(red - 0.03, w, 0.4)
    put(blue - 0.03, w, 0.5)
    v = vs_boom(); put(vs, v / np.max(np.abs(v)), 1.0)                           # VS が叩きつけられる瞬間
    r = start(stab=False); put(dur - 0.95, r / np.max(np.abs(r)), 0.7)
    return x

# ---- タイトル画面：ロゴが叩きつけられる音。VS と同じ重低音に、明るい和音の「ジャーン」とシンバルを重ねる
#      （対戦カードの VS より晴れやかに。これから始まるワクワク感）
def title_hit():
    dur = 1.6; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    v = vs_hit(); v = v / np.max(np.abs(v)); x[:len(v)] += 0.9 * v[:n]
    chord = np.zeros(n)
    for f, a in [(220.0, .5), (329.63, .45), (440.0, .45), (554.37, .4), (659.25, .3)]:   # A3 E4 A4 C#5 E5（長三和音）
        for d in (-0.005, 0.0, 0.006):
            chord += a * saw(t, np.full(n, f * (1 + d)))
    chord = lowpass(chord, 900 + 3600 * np.exp(-t / 0.25))
    x += 0.22 * chord * env(t, 0.004, 0.55)
    noise = rng.standard_normal(n)
    x += 0.25 * (noise - lowpass(noise, 4000)) * env(t, 0.002, 0.35)
    return x

# ---- 時間制の残り 5 秒：得点板の「ピッ」（1 秒ごと）
def tick():
    dur = 0.12; n = int(SR * dur); t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 1760 * t) + 0.3 * np.sin(2 * np.pi * 3520 * t)
    return x * np.clip(t / 0.003, 0, 1) * np.clip((0.07 - t) / 0.01, 0, 1)

# ---- 先取点で「あと 1 点」になった：MATCH POINT。電子音が「ウィーン↑」と上がって（220 Hz → 880 Hz）、
#      警報の「ピピッ・ピピッ」と低い「ドン」。試合の山場らしい、張りつめた緊張感
def matchpoint():
    dur = 1.3; n = int(SR * dur)
    x = np.zeros(n)
    def put(start, sig, gain=1.0):
        i = int(start * SR); x[i:i + len(sig)] += gain * sig[:n - i]
    m = int(SR * 0.55); t = np.arange(m) / SR
    f = 220 * (2 ** (2 * (t / 0.55) ** 1.6))
    ph = 2 * np.pi * np.cumsum(f) / SR
    rise = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sign(np.sin(ph))) * np.clip(t / 0.4, 0, 1)
    put(0.0, lowpass(rise, 3000), 0.45)
    for k, s in enumerate((0.58, 0.68, 0.9, 1.0)):                               # ピピッ・ピピッ（E6 と A6 を交互に）
        b = int(SR * 0.07); tt = np.arange(b) / SR
        f0 = 1318.5 if k % 2 == 0 else 1760.0
        beep = (np.sign(np.sin(2 * np.pi * f0 * tt)) * 0.5 + np.sin(2 * np.pi * f0 * tt)) \
            * np.clip(tt / 0.003, 0, 1) * np.clip((0.065 - tt) / 0.008, 0, 1)
        put(s, lowpass(beep, 5000), 0.35)
    put(0.55, kick(dur=0.25, f0=120, f1=40, tau=0.08), 0.8)
    return x

# ---- HOME のルールのパネル：開く「シュポッ↑」と閉じる「ポスッ↓」
#      ボタン音（短い「ポン」）と聞き分けられるよう、空気が抜けるような短い風の音に
#      上がる（開く）・下がる（閉じる）音程をのせる。閉じる音は最後に小さく「トッ」と収まる
def panel(opening):
    dur = 0.24 if opening else 0.22; n = int(SR * dur); t = np.arange(n) / SR
    k = np.clip(t / 0.11, 0, 1)
    # 風の音：帯域が上へ（開く）・下へ（閉じる）動く
    noise = rng.standard_normal(n)
    sweep = (900 + 3600 * k) if opening else (4500 - 3600 * k)
    air = (lowpass(noise, sweep) - lowpass(noise, sweep * 0.35)) * np.sin(np.pi * np.clip(t / 0.13, 0, 1)) ** 2
    # 音程：開くは 523 → 1047 Hz（C5 → C6）、閉じるは 988 → 494 Hz（B5 → B4）に滑る
    f = (523 * 2 ** k) if opening else (988 * 2 ** -k)
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(phase) + 0.2 * np.sin(2 * phase)) * env(t, 0.008, 0.05 if opening else 0.04)
    x = 0.5 * air + 0.6 * body
    if opening:
        # 開ききったところで軽い「ポッ」（1568 Hz = G6）
        i = int(0.1 * SR); tt = t[:n - i]
        x[i:] += 0.35 * tone(tt, 1568, harmonics=(1, .25)) * env(tt, 0.002, 0.03)
    else:
        # 閉じきったところで小さな「トッ」（低めの短い打撃）
        i = int(0.11 * SR); tt = t[:n - i]
        thud = np.sin(2 * np.pi * np.cumsum(220 * np.exp(-tt / 0.03) + 90) / SR) * env(tt, 0.001, 0.025)
        x[i:] += 0.7 * thud
    return x

def panel_open():
    return panel(True)

def panel_close():
    return panel(False)

# ---- 対戦の中断：レコードが止まるように音程が「ヴゥン↓」と落ちて、最後に「カチッ」
def pause_stop():
    dur = 0.42; n = int(SR * dur); t = np.arange(n) / SR
    k = np.clip(t / 0.32, 0, 1)
    f = 660 * (0.25 ** (k ** 1.4))                       # 660 Hz → 165 Hz（止まりかけるほど速く落ちる）
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.25 * np.sin(3 * phase))
    body = lowpass(body, 2500) * env(t, 0.004, 0.16) * (1 - k ** 3)
    # 止まったところの「カチッ」
    i = int(0.3 * SR); tt = t[:n - i]
    click = rng.standard_normal(n - i)
    click = (lowpass(click, 6000) - lowpass(click, 1500)) * env(tt, 0.0005, 0.008)
    x = 0.8 * body
    x[i:] += 0.6 * click
    return x

# ---- 中断画面を閉じた：明るい 2 音「ポポン↑」（G5 → D6）。このあと再開の 3・2・1
def resume_go():
    dur = 0.3; n = int(SR * dur); t = np.arange(n) / SR
    x = np.zeros(n)
    for s, f in [(0.0, 784.0), (0.075, 1174.7)]:
        i = int(s * SR); tt = t[:n - i]
        x[i:] += tone(tt, f, harmonics=(1, .35, .12)) * env(tt, 0.002, 0.07)
    return x

def fresh(fn):
    """音ごとに乱数を同じ種から始める（書き出す順番で音が変わらないように）"""
    global rng
    rng = np.random.default_rng(7)
    return fn()

if __name__ == '__main__':
    for out in sys.argv[1:]:
        write(out + '/overtime_sound.wav', fresh(overtime), peak=0.8)
        write(out + '/intro_sound.wav', fresh(intro), peak=0.8)
        write(out + '/timeup_sound.wav', fresh(timeup), peak=0.35)
        write(out + '/whoosh_sound.wav', fresh(whoosh), peak=0.5)
        write(out + '/score_pop_sound.wav', fresh(score_pop), peak=0.25)
        write(out + '/win_sound.wav', fresh(win), peak=0.85)
        write(out + '/title_hit_sound.wav', fresh(title_hit), peak=0.8)
        write(out + '/tick_sound.wav', fresh(tick), peak=0.3)
        write(out + '/matchpoint_sound.wav', fresh(matchpoint), peak=0.55)
        write(out + '/panel_open_sound.wav', fresh(panel_open), peak=0.45)
        write(out + '/panel_close_sound.wav', fresh(panel_close), peak=0.45)
        write(out + '/pause_sound.wav', fresh(pause_stop), peak=0.5)
        write(out + '/resume_sound.wav', fresh(resume_go), peak=0.35)
        print('wrote', out)
