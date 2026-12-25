#!/usr/bin/env python3
"""Gerador procedural dos sons provisórios de UCS: Rio Underworld.

Sintetiza (só com numpy) passos, porta, trovão, sons de interface, ambientes em loop
(cidade, praia, morro, noite, chuva, túnel, cais, gente conversando) e dois temas musicais originais. Grava WAV temporários
e converte para OGG Vorbis com o ffmpeg em assets/audio/.

Uso:  python3 tools/audio/gen_audio.py            (gera tudo)
      python3 tools/audio/gen_audio.py ui_hover   (gera só os nomes indicados)

Os sons são placeholders de produção: a pasta pode receber gravações reais com os mesmos
nomes, sem mudar código.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
RNG = np.random.default_rng(1977)


# ---------------------------------------------------------------- utilidades
def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def noise(n):
    return RNG.standard_normal(n)


def spectral(x, fn):
    """Filtra x no domínio da frequência (circular: ideal para loops)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(X * fn(np.maximum(f, 1e-3)), len(x))


def lowpass(x, fc, order=2):
    return spectral(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return spectral(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / f) ** (2 * order)))


def bandpass(x, lo, hi, order=2):
    return highpass(lowpass(x, hi, order), lo, order)


def pink(n):
    return spectral(noise(n), lambda f: 1.0 / np.sqrt(np.maximum(f, 20.0) / 20.0))


def brown(n):
    return spectral(noise(n), lambda f: 1.0 / (np.maximum(f, 15.0) / 15.0))


def env_exp(n, decay_s, attack_s=0.002):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack_s, 1e-4), 0.0, 1.0)
    return a * np.exp(-t / decay_s)


def normalize(x, peak_db=-1.0):
    p = np.max(np.abs(x)) + 1e-9
    return x / p * (10 ** (peak_db / 20.0))


def rms_normalize(x, rms_db):
    r = np.sqrt(np.mean(x ** 2)) + 1e-9
    y = x / r * (10 ** (rms_db / 20.0))
    p = np.max(np.abs(y))
    return y / p * 0.97 if p > 0.97 else y


def fade(x, fin=0.002, fout=0.01):
    n = len(x)
    a = min(int(fin * SR), n // 2)
    b = min(int(fout * SR), n // 2)
    y = x.copy()
    if a > 0:
        y[:a] *= np.linspace(0, 1, a)
    if b > 0:
        y[-b:] *= np.linspace(1, 0, b)
    return y


def add_at(buf, sig, start, wrap=False):
    """Soma sig em buf a partir de start (com volta ao início para loops)."""
    n = len(buf)
    idx = (np.arange(len(sig)) + start)
    if wrap:
        idx %= n
        np.add.at(buf, idx, sig)
    else:
        m = idx < n
        buf[idx[m]] += sig[m]


def tone(freq, seconds, harmonics=((1, 1.0),), decay=None, phase_jitter=True):
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for h, amp in harmonics:
        ph = RNG.uniform(0, 2 * np.pi) if phase_jitter else 0.0
        out += amp * np.sin(2 * np.pi * freq * h * t + ph)
    if decay is not None:
        out *= env_exp(len(t), decay)
    return out


def write(name, x, stereo=False, quality=4):
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(x, -1.0, 1.0)
    if stereo and data.ndim == 1:
        data = np.stack([data, data], axis=1)
    pcm = (data * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as td:
        wav_path = os.path.join(td, name + ".wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(2 if pcm.ndim == 2 else 1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        ogg = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path,
                        "-c:a", "libvorbis", "-q:a", str(quality), ogg], check=True)
    secs = len(pcm) / SR
    print(f"  {name}.ogg  {secs:5.2f}s  {os.path.getsize(os.path.join(OUT, name + '.ogg')) / 1024:6.1f} KB")


# ---------------------------------------------------------------- passos
def footstep(kind):
    n = int(0.22 * SR)
    x = np.zeros(n)
    if kind == "asfalto":
        click = bandpass(noise(n), 250, 3200) * env_exp(n, 0.018)
        thump = tone(85, 0.22, ((1, 1.0), (2, 0.3)), decay=0.03)
        grit = highpass(noise(n), 2500) * env_exp(n, 0.05, 0.01) * 0.25
        x = click + thump * 0.8 + grit
    elif kind == "concreto":
        click = bandpass(noise(n), 500, 5000) * env_exp(n, 0.012)
        thump = tone(110, 0.22, ((1, 1.0), (2.7, 0.25)), decay=0.025)
        tail = bandpass(noise(n), 1200, 4000) * env_exp(n, 0.035, 0.004) * 0.3
        x = click * 1.2 + thump * 0.6 + tail
    else:  # areia: grãos curtos e abafados
        for _ in range(70):
            s = int(RNG.uniform(0.0, 0.13) * SR)
            g = noise(int(0.006 * SR)) * np.hanning(int(0.006 * SR)) * RNG.uniform(0.2, 1.0)
            add_at(x, g, s)
        x = lowpass(x, 2400) * env_exp(n, 0.07, 0.015) + tone(70, 0.22, decay=0.04) * 0.25
    return fade(normalize(x, -3.0), 0.0005, 0.03)


# ---------------------------------------------------------------- porta (chapa pintada)
def knock_once():
    n = int(0.45 * SR)
    modes = ((175, 1.0, 0.16), (410, 0.55, 0.12), (760, 0.35, 0.09), (1240, 0.22, 0.06), (2150, 0.1, 0.04))
    x = np.zeros(n)
    t = np.arange(n) / SR
    for f, a, d in modes:
        x += a * np.sin(2 * np.pi * f * t + RNG.uniform(0, 6.28)) * np.exp(-t / d)
    x += lowpass(noise(n), 1800) * env_exp(n, 0.008) * 1.2
    return x


def door_knock():
    x = np.zeros(int(1.0 * SR))
    for i, (st, g) in enumerate(((0.0, 1.0), (0.21, 0.85), (0.43, 0.95))):
        add_at(x, knock_once() * g * RNG.uniform(0.9, 1.05), int(st * SR))
    return fade(normalize(x, -2.0), 0.0005, 0.08)


def door_open():
    dur = 1.1
    t = t_axis(dur)
    n = len(t)
    latch = bandpass(noise(int(0.03 * SR)), 2000, 7000) * env_exp(int(0.03 * SR), 0.006)
    x = np.zeros(n)
    add_at(x, latch, 0)
    add_at(x, latch * 0.6, int(0.05 * SR))
    # rangido: pulso com frequência oscilante passando por ressonâncias
    f0 = 260 + 180 * np.sin(2 * np.pi * 0.9 * t) + 40 * lowpass(noise(n), 6.0) * 6
    ph = np.cumsum(f0) / SR
    pulse = (np.mod(ph, 1.0) < 0.12).astype(float) - 0.12
    creak = bandpass(pulse, 600, 3500) * (np.clip((t - 0.12) / 0.1, 0, 1) * np.exp(-(t - 0.12).clip(0) / 0.55))
    x += creak * 0.6
    return fade(normalize(x, -3.0), 0.0005, 0.1)


def door_close():
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    thud = np.sin(2 * np.pi * (70 + 40 * np.exp(-t / 0.03)) * t) * np.exp(-t / 0.09)
    body = lowpass(noise(n), 900) * env_exp(n, 0.05) * 0.8
    ring = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
               for f, a, d in ((180, 0.4, 0.18), (420, 0.25, 0.12), (900, 0.12, 0.07)))
    latch = np.zeros(n)
    add_at(latch, bandpass(noise(int(0.02 * SR)), 2500, 8000) * env_exp(int(0.02 * SR), 0.004), int(0.035 * SR))
    return fade(normalize(thud + body + ring + latch * 0.7, -2.0), 0.0005, 0.08)


# ---------------------------------------------------------------- trovão
def thunder():
    dur = 5.5
    n = int(dur * SR)
    t = np.arange(n) / SR
    rumble = brown(n)
    swell = np.zeros(n)
    for _ in range(9):
        c = RNG.uniform(0.15, 3.8)
        w = RNG.uniform(0.25, 0.9)
        swell += RNG.uniform(0.4, 1.0) * np.exp(-((t - c) / w) ** 2)
    rumble = lowpass(rumble, 220) * (swell + 0.15) * np.exp(-t / 2.4)
    crack = highpass(noise(n), 600) * env_exp(n, 0.12, 0.005) * 0.35
    return fade(normalize(rumble + crack, -1.5), 0.002, 0.6)


# ---------------------------------------------------------------- interface
def ui_hover():
    t = t_axis(0.05)
    x = np.sin(2 * np.pi * 2100 * t) * env_exp(len(t), 0.008) * 0.6
    x += np.sin(2 * np.pi * 3150 * t) * env_exp(len(t), 0.004) * 0.2
    return fade(normalize(x, -10.0), 0.0005, 0.01)


def mallet(freq, dur, decay):
    return tone(freq, dur, ((1, 1.0), (2.0, 0.18), (3.98, 0.08)), decay=decay)


def ui_confirm():
    x = np.zeros(int(0.45 * SR))
    add_at(x, mallet(659.3, 0.4, 0.09), 0)
    add_at(x, mallet(987.8, 0.38, 0.12), int(0.065 * SR))
    return fade(normalize(x, -6.0), 0.0005, 0.05)


def ui_evidencia():
    x = np.zeros(int(1.3 * SR))
    for i, f in enumerate((880.0, 1108.7, 1318.5, 1760.0)):
        s = mallet(f, 1.0, 0.35) + mallet(f * 1.004, 1.0, 0.35) * 0.5
        add_at(x, s * (0.9 - i * 0.1), int(i * 0.075 * SR))
    return fade(normalize(x, -5.0), 0.0005, 0.2)


def ui_objetivo():
    x = np.zeros(int(1.1 * SR))
    add_at(x, mallet(587.3, 1.0, 0.3), 0)
    add_at(x, mallet(880.0, 0.9, 0.38), int(0.12 * SR))
    add_at(x, mallet(1174.7, 0.7, 0.25) * 0.4, int(0.12 * SR))
    return fade(normalize(x, -6.0), 0.0005, 0.25)


def ui_anotar():
    """Lápis no papel: duas voltas rápidas em torno de um detalhe."""
    x = np.zeros(int(0.5 * SR))
    for at, d, g in ((0.0, 0.17, 1.0), (0.15, 0.2, 0.8)):
        n = int(d * SR)
        t = np.arange(n) / SR
        grain = 0.55 + 0.45 * np.abs(np.repeat(RNG.standard_normal(n // 60 + 1), 60)[:n]).clip(0, 1.6)
        turn = 0.65 + 0.35 * np.sin(2 * np.pi * 7.5 * t + at * 9.0)
        add_at(x, bandpass(noise(n), 1700, 6200) * grain * turn * np.hanning(n) ** 0.6 * g, int(at * SR))
    add_at(x, mallet(1174.7, 0.25, 0.06) * 0.12, int(0.2 * SR))
    return fade(normalize(x, -10.0), 0.002, 0.08)


def ui_ligar():
    """Duas pontas que se encontram: a batida do alfinete, a linha esticando e o acorde da conclusão."""
    x = np.zeros(int(1.7 * SR))
    knock = lowpass(noise(int(0.09 * SR)), 420) * env_exp(int(0.09 * SR), 0.018)
    add_at(x, normalize(knock, -5.0), 0)
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    add_at(x, np.sin(2 * np.pi * (240 * t + 210 * t ** 2)) * np.hanning(n) * 0.16, int(0.03 * SR))
    for i, f in enumerate((440.0, 554.4, 659.3, 987.8)):
        s = mallet(f, 1.4, 0.5) + mallet(f * 1.003, 1.4, 0.5) * 0.4
        add_at(x, s * (0.62 - i * 0.08), int((0.2 + i * 0.045) * SR))
    return fade(normalize(x, -5.0), 0.0005, 0.3)


def ui_erro():
    """Não encosta: duas batidas surdas, sem castigo."""
    x = np.zeros(int(0.42 * SR))
    add_at(x, mallet(233.1, 0.3, 0.05), 0)
    add_at(x, mallet(207.7, 0.3, 0.07) * 0.85, int(0.11 * SR))
    return fade(normalize(x, -9.0), 0.0005, 0.06)


# ---------------------------------------------------------------- ambientes (loops)
# ---------------------------------------------------------------- trabalho policial
def radio_chiado():
    """Abertura de canal do rádio: estalo, chiado estreito e o estalo de fechar."""
    n = int(0.34 * SR)
    x = bandpass(noise(n), 700, 3000, 3) * 0.5
    env = np.ones(n) * 0.35
    env[:int(0.05 * SR)] = 1.0
    env[int(0.27 * SR):] = 0.8
    x = x * env
    for at, f0 in ((0.0, 1400.0), (0.27, 900.0)):
        add_at(x, tone(f0, 0.03, ((1, 1.0), (2.7, 0.5)), 0.006) * 0.8, int(at * SR))
    return normalize(fade(x, 0.001, 0.03), -7.0)


def radio_chamado():
    """Aviso de chamado: dois bipes curtos com timbre de alto-falante pequeno."""
    x = np.zeros(int(0.62 * SR))
    for i, (at, f0) in enumerate(((0.0, 1046.5), (0.14, 1396.9), (0.34, 1396.9))):
        add_at(x, fade(tone(f0, 0.11, ((1, 1.0), (3, 0.28), (5, 0.12))), 0.004, 0.03) * (0.9 if i < 2 else 0.6), int(at * SR))
    return normalize(bandpass(x, 500, 4200, 2), -8.0)


def algema():
    """Catraca curta e dois fechos de metal."""
    x = np.zeros(int(0.85 * SR))

    def click(f0, gain, decay):
        c = tone(f0, 0.16, ((1, 1.0), (1.51, 0.7), (2.23, 0.5), (3.4, 0.3)), decay)
        c[:200] += noise(200) * 0.7
        return c * gain

    for k in range(6):
        add_at(x, click(2900 + 60 * k, 0.35, 0.010), int((0.02 + 0.026 * k) * SR))
    add_at(x, click(2300, 1.0, 0.035), int(0.19 * SR))
    for k in range(5):
        add_at(x, click(3000 + 50 * k, 0.32, 0.010), int((0.44 + 0.025 * k) * SR))
    add_at(x, click(2150, 0.9, 0.04), int(0.59 * SR))
    return normalize(highpass(x, 900), -5.0)


def sirene_curta():
    """Toque curto de sirene (dois uivos), para anunciar a chegada."""
    t = t_axis(1.9)
    cyc = np.clip((t % 0.8) / 0.8, 0, 1)
    freq = 560 + 760 * np.sin(np.pi * cyc) ** 0.8
    ph = 2 * np.pi * np.cumsum(freq) / SR
    x = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.22 * np.sin(3 * ph)
    x *= np.clip(t / 0.05, 0, 1) * np.clip((1.62 - t) / 0.12, 0, 1)
    d = int(0.11 * SR)
    y = x.copy()
    y[d:] += x[:-d] * 0.22      # rebate nos prédios
    return normalize(lowpass(y, 3600), -4.0)


def carro_porta():
    x = tone(78, 0.4, ((1, 1.0), (2.1, 0.5), (3.7, 0.2)), 0.07)
    x[:int(0.05 * SR)] += bandpass(noise(int(0.05 * SR)), 300, 2600) * 1.1 * env_exp(int(0.05 * SR), 0.012)
    add_at(x, bandpass(noise(int(0.04 * SR)), 1200, 4200) * 0.35 * env_exp(int(0.04 * SR), 0.01), int(0.055 * SR))
    return normalize(fade(x, 0.001, 0.05), -3.0)


def papel():
    x = np.zeros(int(0.5 * SR))
    for at, d, g in ((0.0, 0.12, 0.7), (0.13, 0.09, 1.0), (0.27, 0.16, 0.6)):
        n = int(d * SR)
        grain = np.repeat(np.abs(RNG.standard_normal(n // 90 + 1)), 90)[:n]
        add_at(x, highpass(noise(n), 2600) * grain * np.hanning(n) * g, int(at * SR))
    return normalize(x, -12.0)


def roupa():
    x = np.zeros(int(0.75 * SR))
    for at, d, g in ((0.0, 0.22, 0.8), (0.2, 0.2, 1.0), (0.43, 0.28, 0.7)):
        n = int(d * SR)
        add_at(x, bandpass(noise(n), 350, 2400) * np.hanning(n) * g, int(at * SR))
    return normalize(x, -11.0)


def periodic_env(n, cycles, depth, phase=0.0):
    t = np.arange(n) / n
    return 1.0 - depth * 0.5 * (1 - np.cos(2 * np.pi * cycles * t + phase))


def amb_cidade():
    dur = 24.0
    n = int(dur * SR)
    hum = lowpass(pink(n), 520, 2) * periodic_env(n, 3, 0.35)
    hiss = bandpass(pink(n), 900, 5000) * 0.08 * periodic_env(n, 5, 0.5, 1.0)
    x = hum + hiss
    # carros passando (varredura de ruído) e uma buzina distante
    for _ in range(7):
        st = int(RNG.uniform(0, dur) * SR)
        ln = int(RNG.uniform(2.5, 4.5) * SR)
        tt = np.linspace(-1, 1, ln)
        e = np.exp(-(tt * 2.2) ** 2)
        car = bandpass(noise(ln), 150, 1400) * e * RNG.uniform(0.25, 0.5)
        add_at(x, car, st, wrap=True)
    for st in (6.3, 17.8):
        ln = int(0.35 * SR)
        tb = np.arange(ln) / SR
        horn = (np.sign(np.sin(2 * np.pi * 415 * tb)) + np.sign(np.sin(2 * np.pi * 523 * tb))) * 0.5
        horn = lowpass(horn, 1500) * np.clip(tb / 0.02, 0, 1) * np.clip((0.35 - tb) / 0.05, 0, 1) * 0.06
        add_at(x, horn, int(st * SR), wrap=True)
    return rms_normalize(x, -21.0)


def amb_praia():
    dur = 24.0
    n = int(dur * SR)
    t = np.arange(n) / n
    swell = np.zeros(n)
    for k, ph in ((4, 0.0), (3, 2.1)):   # ondas com períodos de 6 e 8 s
        swell += np.clip(np.sin(2 * np.pi * k * t + ph), 0, None) ** 3
    surf = lowpass(pink(n), 900) * (0.35 + swell)
    wash = bandpass(pink(n), 1500, 9000) * (0.05 + 0.35 * np.roll(swell, int(0.6 * SR)) ** 2)
    wind = lowpass(pink(n), 300) * 0.25 * periodic_env(n, 2, 0.6)
    return rms_normalize(surf + wash + wind, -19.0)


def bird_chirp(f0, f1, dur, vib=0.0):
    t = t_axis(dur)
    f = np.linspace(f0, f1, len(t)) + vib * np.sin(2 * np.pi * 35 * t) * f0 * 0.03
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.sin(np.pi * np.arange(len(t)) / len(t)) ** 2


def amb_morro():
    dur = 24.0
    n = int(dur * SR)
    x = lowpass(pink(n), 380) * 0.55 * periodic_env(n, 2, 0.3)       # cidade lá embaixo
    x += lowpass(pink(n), 180) * 0.3 * periodic_env(n, 3, 0.7, 0.5)    # vento no morro
    # pássaros: trinados curtos e uma frase melódica que se repete (assobio)
    for _ in range(26):
        st = int(RNG.uniform(0, dur) * SR)
        f0 = RNG.uniform(2600, 4200)
        c = bird_chirp(f0, f0 * RNG.uniform(1.1, 1.5), RNG.uniform(0.05, 0.12)) * RNG.uniform(0.02, 0.06)
        add_at(x, c, st, wrap=True)
    phrase = ((1568, 0.22), (1760, 0.18), (1568, 0.16), (1318, 0.34))
    for base in (2.0, 13.5):
        p = int(base * SR)
        for f, d in phrase:
            add_at(x, bird_chirp(f, f * 1.02, d, vib=1.0) * 0.045, p, wrap=True)
            p += int((d + 0.06) * SR)
    return rms_normalize(x, -22.0)


def amb_noite():
    dur = 20.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = lowpass(pink(n), 300) * 0.3
    for f, rate, amp, ph in ((4300, 3.0, 0.05, 0.0), (4750, 2.25, 0.035, 1.3), (3900, 3.75, 0.025, 2.2)):
        gate = (np.sin(2 * np.pi * rate * t + ph) > 0.55).astype(float)
        gate = lowpass(gate, 60)
        trill = np.sin(2 * np.pi * f * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 45 * t))
        x += trill * gate * amp
    return rms_normalize(x, -24.0)


def amb_chuva():
    dur = 14.0
    n = int(dur * SR)
    x = highpass(pink(n), 700) * 0.6 + lowpass(pink(n), 400) * 0.35
    drops = np.zeros(n)
    for _ in range(900):
        st = int(RNG.uniform(0, dur) * SR)
        ln = int(0.004 * SR)
        add_at(drops, noise(ln) * np.hanning(ln) * RNG.uniform(0.1, 0.6), st, wrap=True)
    x += bandpass(drops, 1500, 8000) * 0.8
    return rms_normalize(x, -18.0)


def amb_tunel():
    dur = 18.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    # o ar parado do túnel: ronco grave que cresce e some, com a ressonância da abóbada
    x = lowpass(pink(n), 150, 2) * periodic_env(n, 2, 0.35)
    x += bandpass(pink(n), 95, 210) * 0.5 * periodic_env(n, 3, 0.6, 0.7)
    # os ventiladores do teto: o tom das pás e o chiado do ar
    for k, amp in ((1, 0.03), (2, 0.018), (3, 0.008)):
        f = round(97.0 * k * dur) / dur                       # número inteiro de voltas: o laço emenda
        x += np.sin(2 * np.pi * f * t + k) * amp * (0.8 + 0.2 * np.sin(2 * np.pi * (3 / dur) * t))
    x += bandpass(pink(n), 700, 2400) * 0.05
    # carros longe, um atrás do outro, com o rastro comprido que o túnel dá
    for _ in range(5):
        st = int(RNG.uniform(0, dur) * SR)
        ln = int(RNG.uniform(5.0, 8.0) * SR)
        tt = np.linspace(-1, 1.6, ln)
        e = np.where(tt < 0, np.exp(-(tt * 2.6) ** 2), np.exp(-tt * 1.9)) * np.clip((1.6 - tt) / 0.5, 0, 1)
        add_at(x, bandpass(noise(ln), 90, 620) * e * RNG.uniform(0.2, 0.4), st, wrap=True)
    return rms_normalize(x, -20.0)


def tail(x, seconds, decay, top=900.0):
    """O rastro que o som deixa no ar quando vem de longe (convolução com um eco difuso)."""
    n = len(x)
    m = int(seconds * SR)
    ir = lowpass(noise(m) * np.exp(-np.arange(m) / SR / decay), top)
    size = n + m
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:n]
    return y / (np.max(np.abs(y)) + 1e-9)


def hollow(peaks, seconds, thud=2.0):
    """Caixa de aço grande que leva uma pancada: o baque e as chapas que ressoam."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    x = lowpass(noise(n), 170.0) * np.exp(-t / 0.06) * thud
    for freq, decay, amp in peaks:
        x += np.sin(2 * np.pi * freq * t + RNG.uniform(0, 6.28)) * np.exp(-t / decay) * amp
    return x * np.clip(t / 0.003, 0, 1)


STEEL_BOX = ((88, 0.55, 0.9), (137, 0.5, 0.7), (221, 0.42, 0.6), (348, 0.36, 0.42), (517, 0.3, 0.3), (803, 0.2, 0.2),
             (1240, 0.12, 0.14))


def amb_porto():
    """Beira do cais: a água na pedra e no casco dos barcos, o gerador de um navio e o trabalho ao longe."""
    dur = 24.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = lowpass(pink(n), 420) * 0.34 * periodic_env(n, 5, 0.5)
    x += bandpass(pink(n), 500, 2600) * 0.05 * periodic_env(n, 7, 0.8, 0.6)
    for _ in range(58):                                       # a água batendo
        ln = int(RNG.uniform(0.7, 1.5) * SR)
        k = np.arange(ln) / SR
        e = np.clip(k / RNG.uniform(0.08, 0.2), 0, 1) ** 1.5 * np.exp(-k / RNG.uniform(0.18, 0.4)) * np.clip((ln / SR - k) / 0.2, 0, 1)
        slap = bandpass(noise(ln), 220, RNG.uniform(900, 2200)) * e * RNG.uniform(0.1, 0.42)
        add_at(x, slap, int(RNG.uniform(0, dur) * SR), wrap=True)
    for _ in range(38):                                       # o gole dela por baixo do cais
        m = int(RNG.uniform(0.07, 0.18) * SR)
        k = np.arange(m) / m
        ph = 2 * np.pi * np.cumsum(RNG.uniform(150, 330) * (1.0 + 0.8 * k)) / SR
        add_at(x, np.sin(ph) * np.hanning(m) * RNG.uniform(0.06, 0.2), int(RNG.uniform(0, dur) * SR), wrap=True)
    for _ in range(4):                                        # cabo de amarração rangendo
        m = int(RNG.uniform(0.5, 0.9) * SR)
        k = np.arange(m) / m
        ph = np.cumsum(RNG.uniform(55, 80) * (1.0 + 0.6 * np.sin(np.pi * k))) / SR
        creak = bandpass(2.0 * (ph % 1.0) - 1.0, 480, 1500) * np.hanning(m) ** 1.5
        add_at(x, creak * RNG.uniform(0.1, 0.2), int(RNG.uniform(0, dur) * SR), wrap=True)
    for f0, amp in ((48.0, 0.03), (96.0, 0.022), (144.0, 0.012), (192.0, 0.009)):      # gerador do navio
        f = round(f0 * dur) / dur                             # número inteiro de voltas: o laço emenda
        x += np.sin(2 * np.pi * f * t + f0) * amp * (0.85 + 0.15 * np.sin(2 * np.pi * (5 / dur) * t))
    for _ in range(3):                                        # ferro com ferro, lá no pátio
        far = lowpass(hollow(STEEL_BOX, 2.4), 700)
        add_at(x, (far + tail(far, 1.6, 0.5, 500) * 0.8) * RNG.uniform(0.05, 0.1), int(RNG.uniform(0, dur) * SR), wrap=True)
    return rms_normalize(x, -21.0)


VOWELS = ((750, 1300, 2500), (480, 1950, 2600), (300, 2250, 2950), (470, 850, 2500), (320, 750, 2400), (620, 1200, 2400))


def murmur(pitch, seconds):
    """Alguém falando sem que se entenda: tom de voz, vogais que se emendam e um chiado aqui e ali."""
    n = int(seconds * SR)
    u = np.arange(n) / n
    wob = lowpass(noise(n), 2.5)
    wob /= np.max(np.abs(wob)) + 1e-9
    ph = np.cumsum(pitch * (1.08 - 0.16 * u + 0.12 * wob)) / SR
    voice = 2.0 * (ph % 1.0) - 1.0
    marks, amps = [0.0], [0.0]                                # sílabas: quando cada uma soa, e com que força
    while marks[-1] < seconds:
        marks.append(marks[-1] + RNG.uniform(0.11, 0.24))
        amps.append(RNG.uniform(0.45, 1.0))
    marks = np.array(marks)
    s = np.clip(np.searchsorted(marks, np.arange(n) / SR, side="right") - 1, 0, len(marks) - 2)
    inside = (np.arange(n) / SR - marks[s]) / (marks[s + 1] - marks[s])
    env = np.array(amps)[s] * (0.25 + 0.75 * np.sin(np.pi * np.clip(inside, 0, 1)) ** 0.7)
    which = RNG.integers(0, len(VOWELS), len(marks))
    out = np.zeros(n)
    for v, peaks in enumerate(VOWELS):
        w = lowpass((which[s] == v).astype(float), 18.0)
        def shape(f, peaks=peaks):
            return sum(a / (1.0 + ((f - fc) / bw) ** 2) for fc, bw, a in zip(peaks, (70, 100, 150), (1.0, 0.5, 0.22)))
        out += spectral(voice, shape) * w
    for k in range(1, len(marks) - 1):
        if RNG.random() < 0.3:                                # s, x, ch
            m = int(RNG.uniform(0.04, 0.08) * SR)
            add_at(out, bandpass(noise(m), 2600, 6200) * np.hanning(m) * 0.12, int(marks[k] * SR))
    return fade(out * env, 0.05, 0.12)


def amb_gente():
    """Burburinho de muita gente conversando na rua: ninguém se entende, e um riso ou um prato se destaca."""
    dur = 22.0
    n = int(dur * SR)
    x = np.zeros(n)
    for v in range(18):
        pitch = RNG.uniform(100, 145) if v % 2 == 0 else RNG.uniform(180, 245)
        gain, top = RNG.uniform(0.25, 1.0), RNG.uniform(1500, 4200)
        at = RNG.uniform(0, 3.0)
        while at < dur:
            length = RNG.uniform(1.1, 3.4)
            add_at(x, lowpass(murmur(pitch * RNG.uniform(0.94, 1.08), length), top) * gain, int(at * SR), wrap=True)
            at += length + RNG.uniform(0.3, 2.2)
    for _ in range(3):                                        # uma risada
        at, pitch = RNG.uniform(0, dur), RNG.uniform(170, 260)
        for k in range(int(RNG.integers(4, 7))):
            m = int(0.13 * SR)
            u = np.arange(m) / m
            ph = np.cumsum(pitch * (1.25 - 0.05 * k - 0.25 * u)) / SR
            ha = spectral(2.0 * (ph % 1.0) - 1.0, lambda f: 1.0 / (1.0 + ((f - 800) / 160) ** 2) + 0.4 / (1.0 + ((f - 1500) / 220) ** 2))
            add_at(x, ha * np.hanning(m) * 0.55 * 0.9 ** k, int((at + k * 0.19) * SR), wrap=True)
    for _ in range(7):                                        # copo e talher
        m = int(0.4 * SR)
        k = np.arange(m) / SR
        f = RNG.uniform(2600, 5200)
        ting = (np.sin(2 * np.pi * f * k) + 0.5 * np.sin(2 * np.pi * f * 2.42 * k)) * np.exp(-k / 0.05)
        add_at(x, ting * RNG.uniform(0.03, 0.08) * np.std(x) * 6.0, int(RNG.uniform(0, dur) * SR), wrap=True)
    x += np.roll(lowpass(x, 1400), int(0.043 * SR)) * 0.35    # o eco nas fachadas
    x += lowpass(pink(n), 300) * np.std(x) * 0.35
    return rms_normalize(x, -21.0)


# ---------------------------------------------------------------- sons de um lugar (data/world/sons.json)
def navio_apito():
    """Apito grave de navio ao largo: dois tons, o ar que escapa e a volta que o som dá nos morros."""
    hold = 3.2
    n = int((hold + 4.0) * SR)
    t = np.arange(n) / SR
    e = np.clip(t / 0.22, 0, 1) ** 0.7 * np.clip((hold - t) / 0.4, 0, 1)
    x = np.zeros(n)
    for f0, amp in ((98.0, 1.0), (130.8, 0.55)):
        ph = 2 * np.pi * np.cumsum(f0 * (1.0 - 0.07 * np.exp(-t / 0.09))) / SR
        for k in range(1, 15):
            fk = f0 * k
            w = k ** -0.7 * (0.35 + np.exp(-((fk - 330) / 260) ** 2) + 0.5 * np.exp(-((fk - 780) / 300) ** 2))
            x += np.sin(k * ph + RNG.uniform(0, 6.28)) * w * amp
    x = x / np.max(np.abs(x)) * e + bandpass(noise(n), 250, 1600) * e * 0.05
    out = lowpass(x, 1700)
    for late, amp in ((0.62, 0.3), (1.15, 0.16), (1.9, 0.08)):
        add_at(out, lowpass(x, 700) * amp, int(late * SR))
    out += tail(x, 2.6, 0.7) * 0.35
    return normalize(fade(out, 0.01, 0.8), -3)


def gull_cry(f0, dur, drop):
    t = t_axis(dur)
    u = t / dur
    f = f0 * (0.8 + 0.36 * np.sin(np.pi * np.clip(u * 1.25, 0, 1) ** 0.55) - drop * u) * (1 + 0.012 * np.sin(2 * np.pi * 31 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(a * np.exp(-((f0 * k - 2600) / 2600) ** 2) * np.sin(k * ph) for k, a in enumerate((1.0, 0.85, 0.6, 0.38, 0.2, 0.1), 1))
    rough = 1.0 - 0.35 * (0.5 + 0.5 * np.sin(2 * np.pi * 73 * t))
    return x * rough * np.clip(u / 0.08, 0, 1) * np.clip((1 - u) / 0.3, 0, 1) ** 0.8


def gaivota(cries):
    """Gaivota: [(quando, tom, duração, quanto cai, força)…]."""
    out = np.zeros(int((cries[-1][0] + cries[-1][2] + 0.7) * SR))
    for at, f0, dur, drop, amp in cries:
        add_at(out, gull_cry(f0, dur, drop) * amp, int(at * SR))
    far = lowpass(out, 5200)
    add_at(far, lowpass(out, 2400) * 0.16, int(0.11 * SR))
    return normalize(fade(far, 0.005, 0.2), -4)


def conteiner():
    """Um contêiner encostando no outro: o baque, o caixote que ressoa e a trava."""
    out = np.zeros(int(3.2 * SR))
    add_at(out, hollow(STEEL_BOX, 2.4), 0)
    add_at(out, hollow([(f * 1.04, d * 0.8, a) for f, d, a in STEEL_BOX], 2.0) * 0.45, int(0.27 * SR))
    add_at(out, metal_click(690, 0.05) * 0.35, int(0.98 * SR))
    add_at(out, metal_click(840, 0.04) * 0.25, int(1.21 * SR))
    out += tail(out, 1.8, 0.45, 700) * 0.5
    return normalize(fade(lowpass(out, 3800), 0.001, 0.5), -3)


def solda():
    """Eletrodo pegando: o estalo, o chiado que falha e o zumbido da máquina."""
    dur = 2.4
    n = int(dur * SR)
    t = np.arange(n) / SR
    step = SR // 45
    hold = np.repeat(RNG.uniform(0.15, 1.0, n // step + 1), step)[:n]
    arc = bandpass(noise(n), 1800, 9000) * lowpass(hold, 200) * (0.7 + 0.3 * np.sign(np.sin(2 * np.pi * 120 * t)))
    arc /= np.max(np.abs(arc))
    pops = np.clip(bandpass(noise(n) * (RNG.random(n) > 0.9994), 900, 7000) * 4.0, -0.7, 0.7)
    hum = np.sin(2 * np.pi * 120 * t) * 0.03 + np.sin(2 * np.pi * 240 * t) * 0.02
    gate = np.clip(t / 0.01, 0, 1) * np.clip((dur - 0.15 - t) / 0.05, 0, 1)
    return normalize(fade((arc + pops + hum) * gate, 0.001, 0.05), -5)


def prensa_motor():
    """Bomba hidráulica tocada a diesel, em marcha de trabalho: o motor grave, o canto da bomba e a chapa tremendo."""
    dur = 4.0
    x = engine_loop(1050.0, dur, 0.5, 9.0, 0.34, [(44, 18, 1.0), (88, 26, 0.95), (176, 50, 0.6), (620, 200, 0.2)], 1700.0)
    n = len(x)
    t = np.arange(n) / SR
    whine = sum(a * np.sin(2 * np.pi * round(f * dur) / dur * t + p) for f, a, p in ((412.0, 1.0, 0.3), (824.0, 0.5, 1.1), (1236.0, 0.24, 2.0)))
    whine *= 1.0 + 0.25 * np.sin(2 * np.pi * (6 / dur) * t)
    rattle = bandpass(noise(n), 1400, 4800) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * round(17.5 * dur) / dur * t))) * 0.1
    return rms_normalize(np.tanh(x / np.std(x) * 0.62 + whine * 0.1 + rattle), -17)


def prensa_fecha():
    """A tampa desce: a bomba força, a chapa cede aos trancos, o vidro estoura e tudo acaba num baque."""
    dur = 4.6
    n = int(dur * SR)
    t = np.arange(n) / SR
    push = np.clip(t / 0.4, 0, 1) * np.clip((3.5 - t) / 0.15, 0, 1)
    ph = 2 * np.pi * np.cumsum(330.0 - 70.0 * np.clip(t / 3.4, 0, 1)) / SR
    x = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)) * push * 0.16
    for _ in range(26):                                       # a lataria dobrando
        at = 0.9 + 2.5 * RNG.beta(1.6, 1.1)
        m = int(RNG.uniform(0.18, 0.5) * SR)
        k = np.arange(m) / m
        f = RNG.uniform(140, 420)
        groan = 2.0 * ((np.cumsum(f * (1.0 + RNG.uniform(-0.35, 0.5) * k)) / SR) % 1.0) - 1.0
        x_ = bandpass(groan, 260, RNG.uniform(1400, 3200)) * np.hanning(m) ** 0.7 * RNG.uniform(0.2, 0.7)
        add_at(x, x_, int(at * SR))
        add_at(x, metal_click(RNG.uniform(380, 1500), RNG.uniform(0.02, 0.05)) * RNG.uniform(0.15, 0.5), int(at * SR))
    for _ in range(40):                                       # e os vidros
        m = int(RNG.uniform(0.02, 0.08) * SR)
        s = np.sin(2 * np.pi * RNG.uniform(3400, 9000) * np.arange(m) / SR) * env_exp(m, m / SR / 4.0)
        add_at(x, s * RNG.uniform(0.04, 0.16), int((1.25 + RNG.exponential(0.22)) * SR))
    add_at(x, hollow([(f0 * 0.8, d * 0.7, a) for f0, d, a in STEEL_BOX], 1.1, 3.0) * 1.3, int(3.42 * SR))
    return normalize(np.tanh(fade(x, 0.02, 0.3) * 0.9), -2)


def prensa_para():
    """Desligada: o motor morre aos poucos, o ar escapa e a tampa descansa."""
    dur = 2.8
    n = int(dur * SR)
    t = np.arange(n) / SR
    rate = 17.5 * np.exp(-t / 0.75)
    ph = np.cumsum(rate) / SR
    beat = np.exp(-((ph * 2.0) % 1.0) * 5.0)
    x = lowpass(noise(n), 260) * beat * np.exp(-t / 1.0) * 5.0
    whine = np.sin(2 * np.pi * np.cumsum(412.0 * np.exp(-t / 0.8)) / SR) * np.exp(-t / 0.7) * 0.25
    hiss = bandpass(noise(n), 1800, 7000) * np.clip((t - 0.5) / 0.05, 0, 1) * np.exp(-np.clip(t - 0.5, 0, None) / 0.4) * 0.4
    x = x + whine + hiss
    add_at(x, hollow(STEEL_BOX, 0.9) * 0.35, int(1.75 * SR))
    return normalize(fade(x, 0.004, 0.4), -4)


def lata_batida():
    """Alguém batendo de dentro de um carro: palmadas surdas na lataria."""
    out = np.zeros(int(1.6 * SR))
    for at, amp in ((0.0, 1.0), (0.24, 0.85), (0.47, 1.0), (0.86, 0.6)):
        add_at(out, hollow([(118, 0.09, 1.0), (203, 0.07, 0.8), (331, 0.05, 0.5), (612, 0.03, 0.25)], 0.6, 2.4) * amp * RNG.uniform(0.9, 1.1), int(at * SR))
    return normalize(fade(lowpass(out, 1500), 0.001, 0.2), -4)


def telefone_toca():
    """Celular simples tocando duas vezes, com a mesa vibrando embaixo."""
    out = np.zeros(int(3.3 * SR))
    for ring in (0.0, 1.7):
        for i, note in enumerate((88, 91, 95, 91, 88, 91, 95, 98)):
            m = int(0.11 * SR)
            k = np.arange(m) / SR
            f = hz(note)
            s = (np.sin(2 * np.pi * f * k) + 0.35 * np.sin(4 * np.pi * f * k)) * np.clip(k / 0.004, 0, 1) * np.exp(-k / 0.07)
            add_at(out, s * 0.6, int((ring + i * 0.125) * SR))
        m = int(1.0 * SR)
        k = np.arange(m) / SR
        buzz = np.sign(np.sin(2 * np.pi * 155 * k)) * np.clip(k / 0.02, 0, 1) * np.clip((1.0 - k) / 0.03, 0, 1)
        add_at(out, bandpass(buzz, 140, 1900) * 0.22, int(ring * SR))
    return normalize(fade(out, 0.002, 0.05), -5)


# ---------------------------------------------------------------- música (original)
NOTE = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def midi(name, octave):
    return 12 * (octave + 1) + NOTE[name]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def saw_band(freq, seconds, nh=14, detune=0.0):
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for h in range(1, nh + 1):
        if freq * h > 9000:
            break
        out += np.sin(2 * np.pi * freq * (1 + detune) * h * t + RNG.uniform(0, 6.28)) / h
    return out


def pad_chord(notes, seconds, stereo_detune=0.004):
    L = np.zeros(int(seconds * SR))
    R = np.zeros_like(L)
    for m in notes:
        f = hz(m)
        L += saw_band(f, seconds, 10, -stereo_detune) + saw_band(f, seconds, 10, stereo_detune * 0.4)
        R += saw_band(f, seconds, 10, stereo_detune) + saw_band(f, seconds, 10, -stereo_detune * 0.4)
    n = len(L)
    a = np.clip(np.arange(n) / (0.6 * SR), 0, 1)
    r = np.clip((n - np.arange(n)) / (0.5 * SR), 0, 1)
    e = a * r
    return np.stack([lowpass(L, 1400) * e, lowpass(R, 1400) * e], axis=1)


def vib_note(m, seconds):
    f = hz(m)
    t = t_axis(seconds)
    x = (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 4.0 * t) * np.exp(-t / 0.15))
    x *= np.exp(-t / 0.9) * (1 + 0.12 * np.sin(2 * np.pi * 5.5 * t))
    return x


def bass_note(m, seconds):
    f = hz(m)
    t = t_axis(seconds)
    x = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * 2 * f * t)
    x = np.tanh(1.6 * x) * np.exp(-t / 0.6)
    return fade(x, 0.004, 0.03)


def surdo(seconds=0.6):
    t = t_axis(seconds)
    f = 52 + 30 * np.exp(-t / 0.05)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.28) + lowpass(noise(len(t)), 400) * env_exp(len(t), 0.02) * 0.3


def shaker(seconds=0.08):
    n = int(seconds * SR)
    return highpass(noise(n), 4500) * env_exp(n, 0.025, 0.004)


def block(seconds=0.12, f=1250.0):
    t = t_axis(seconds)
    return np.sin(2 * np.pi * f * t) * np.exp(-t / 0.025) + highpass(noise(len(t)), 2000) * env_exp(len(t), 0.004) * 0.4


def song(bpm, bars, chords, drums=True, melody=None, swing=0.08):
    beat = 60.0 / bpm
    dur = bars * 4 * beat
    n = int(dur * SR)
    mix = np.zeros((n, 2))

    def put(sig, t0, gain=1.0, pan=0.0):
        st = int(t0 * SR)
        if sig.ndim == 1:
            l, r = sig * gain * (1 - max(pan, 0)), sig * gain * (1 + min(pan, 0))
            sig2 = np.stack([l, r], axis=1)
        else:
            sig2 = sig * gain
        idx = (np.arange(len(sig2)) + st) % n
        np.add.at(mix, idx, sig2)

    bars_per_chord = bars // len(chords)
    for ci, (root, notes) in enumerate(chords):
        t0 = ci * bars_per_chord * 4 * beat
        put(pad_chord(notes, bars_per_chord * 4 * beat + 0.4), t0, 0.08)
        for b in range(bars_per_chord):
            bt = t0 + b * 4 * beat
            # baixo: tônica no 1, antecipação no "e" do 2 e quinta no 4
            put(bass_note(root, beat * 1.4), bt, 0.32)
            put(bass_note(root, beat * 0.8), bt + 1.5 * beat, 0.24)
            put(bass_note(root + 7, beat * 0.9), bt + 3.0 * beat, 0.22)
            if drums:
                put(surdo(), bt + 1.0 * beat, 0.42)
                put(surdo(), bt + 3.0 * beat, 0.55)
                for s in range(16):
                    sw = swing * beat * 0.25 if s % 2 == 1 else 0.0
                    acc = 1.0 if s % 4 == 0 else (0.7 if s % 2 == 0 else 0.45)
                    put(shaker(), bt + s * beat * 0.25 + sw, 0.09 * acc, pan=0.35)
                # síncope de bloco (padrão próprio, inspirado no partido-alto)
                for s in (0, 3, 6, 10, 12, 14):
                    put(block(), bt + s * beat * 0.25, 0.08, pan=-0.3)
    if melody:
        for (m, start_beats, length_beats) in melody:
            put(vib_note(m, length_beats * beat + 0.8), start_beats * beat, 0.16, pan=0.15)
    # "sala": eco curto em estéreo
    out = mix.copy()
    for delay, g in ((0.11, 0.22), (0.23, 0.12), (0.37, 0.07)):
        d = int(delay * SR)
        out[:, 0] += np.roll(mix[:, 1], d) * g
        out[:, 1] += np.roll(mix[:, 0], d) * g
    peak = np.max(np.abs(out)) + 1e-9
    return out / peak * 0.85


def tema_prologo():
    A2, F2, D2, E2 = midi("A", 2), midi("F", 2), midi("D", 2), midi("E", 2)
    chords = [
        (A2, [midi("A", 3), midi("C", 4), midi("E", 4), midi("G", 4), midi("B", 4)]),
        (F2, [midi("F", 3), midi("A", 3), midi("C", 4), midi("E", 4)]),
        (D2, [midi("D", 3), midi("F", 3), midi("A", 3), midi("C", 4), midi("E", 4)]),
        (E2, [midi("E", 3), midi("G#", 3), midi("B", 3), midi("D", 4)]),
    ]
    # motivo melancólico em lá menor (compassos 3–8)
    mel = [(midi("E", 5), 8, 1.5), (midi("D", 5), 9.5, 0.5), (midi("C", 5), 10, 2), (midi("A", 4), 12, 3),
           (midi("C", 5), 16, 1), (midi("D", 5), 17, 1), (midi("E", 5), 18, 1.5), (midi("G", 5), 19.5, 2.5),
           (midi("E", 5), 24, 1.5), (midi("D", 5), 25.5, 0.5), (midi("C", 5), 26, 1), (midi("B", 4), 27, 1),
           (midi("G#", 4), 28, 2), (midi("B", 4), 30, 2)]
    return song(92, 8, chords, True, mel)


def tema_menu():
    chords = [
        (midi("D", 2), [midi("D", 3), midi("F", 3), midi("A", 3), midi("C", 4), midi("E", 4)]),
        (midi("A#", 1), [midi("A#", 2), midi("D", 3), midi("F", 3), midi("A", 3)]),
        (midi("G", 2), [midi("G", 3), midi("A#", 3), midi("D", 4), midi("F", 4)]),
        (midi("A", 2), [midi("A", 3), midi("C#", 4), midi("E", 4), midi("G", 4)]),
    ]
    mel = [(midi("A", 4), 2, 2), (midi("F", 5), 4, 2), (midi("E", 5), 6, 2), (midi("D", 5), 10, 4),
           (midi("D", 5), 18, 2), (midi("F", 5), 20, 1), (midi("G", 5), 21, 1), (midi("A", 5), 22, 4),
           (midi("G", 5), 26, 2), (midi("E", 5), 28, 4)]
    return song(78, 8, chords, False, mel)


def pandeiro(kind):
    """Batida de pandeiro: 'g' grave (pele), 't' tapa, 'p' platinela."""
    n = int({"g": 0.22, "t": 0.12, "p": 0.07}[kind] * SR)
    jingle = bandpass(noise(n), 5200, 9500) * env_exp(n, 0.03, 0.002)
    if kind == "p":
        return jingle * 0.55
    t = np.arange(n) / SR
    f = 118.0 if kind == "g" else 260.0
    skin = np.sin(2 * np.pi * (f + 40 * np.exp(-t / 0.02)) * t) * np.exp(-t / (0.09 if kind == "g" else 0.03))
    return skin * (0.9 if kind == "g" else 0.6) + jingle * 0.4


def cavaquinho(notes, seconds=0.22):
    """Acorde curto e palhetado, agudo (síntese própria)."""
    out = np.zeros(int(seconds * SR))
    for i, m in enumerate(notes):
        t = t_axis(seconds)
        f = hz(m)
        s = sum(np.sin(2 * np.pi * f * h * t) / h ** 1.3 for h in range(1, 7)) * np.exp(-t / 0.075)
        add_at(out, s, int(i * 0.006 * SR))
    return out


def festa():
    """Música que toca nas festas de calçada: samba de roda instrumental, em ciclo de 8 compassos."""
    bpm, bars = 126, 8
    beat = 60.0 / bpm
    n = int(round(bars * 4 * beat * SR))
    mix = np.zeros(n)

    def put(sig, beats, gain):
        idx = (np.arange(len(sig)) + int(round(beats * beat * SR))) % n
        np.add.at(mix, idx, sig * gain)

    harmony = [("G", ["B", "D", "G"]), ("E", ["G#", "B", "D"]), ("A", ["A", "C", "E"]), ("D", ["A", "C", "F#"])]
    for bar in range(bars):
        root, notes = harmony[(bar // 1) % 4]
        chord = [midi(notes[0], 5), midi(notes[1], 5) if NOTE[notes[1]] > NOTE[notes[0]] else midi(notes[1], 6), midi(notes[2], 6)]
        b0 = bar * 4.0
        for b in range(4):
            put(surdo(0.45), b0 + b, 0.62 if b % 2 == 1 else 0.3)
        put(bass_note(midi(root, 2), beat * 0.9), b0, 0.5)
        put(bass_note(midi(root, 2) + 7, beat * 0.6), b0 + 1.5, 0.36)
        put(bass_note(midi(root, 2), beat * 0.7), b0 + 2.0, 0.44)
        put(bass_note(midi(root, 2) + 4, beat * 0.5), b0 + 3.5, 0.36)
        for s in range(16):
            put(pandeiro("gptpgptpgptpgptp"[s] if s % 8 != 6 else "g"), b0 + s * 0.25, 0.34 if s % 4 == 0 else 0.24)
        for s in (0, 2, 3, 5, 7, 9, 10, 12, 14):
            put(cavaquinho(chord), b0 + s * 0.25, 0.11)
        for s in (0, 3, 6, 8, 11, 14):
            put(block(0.09, 2100.0 if s % 2 else 1650.0), b0 + s * 0.25, 0.16)
    # melodia de sopro, com um respiro a cada quatro compassos
    mel = [("B", 4, 0.0, 1.0), ("D", 5, 1.0, 0.5), ("E", 5, 1.5, 1.5), ("D", 5, 3.5, 0.5), ("B", 4, 4.0, 1.5), ("G#", 4, 6.0, 1.0),
           ("A", 4, 8.0, 0.75), ("C", 5, 8.75, 0.75), ("E", 5, 9.5, 2.0), ("F#", 5, 12.0, 0.5), ("E", 5, 12.5, 0.5), ("D", 5, 13.0, 2.0)]
    for rep, up in ((0.0, 0), (16.0, 0)):
        for name, octave, at, length in mel:
            m = midi(name, octave) + (12 if rep > 0 and at >= 12.0 and name == "D" else 0)
            t = t_axis(length * beat)
            f = hz(m) * (1 + 0.004 * np.sin(2 * np.pi * 5.2 * t))
            ph = 2 * np.pi * np.cumsum(f) / SR
            s = sum(np.sin(ph * h) * g for h, g in ((1, 1.0), (2, 0.55), (3, 0.4), (4, 0.18), (5, 0.1)))
            put(fade(s, 0.02, 0.06), rep + at, 0.13)
    # caixa de som de rua: grave cheio e um pouco de compressão
    mix = np.tanh(1.5 * (mix + lowpass(np.concatenate([mix, mix]), 160)[n:] * 0.5))
    return rms_normalize(mix, -15.0)


def caixa(accent=False):
    """Caixa de escola de samba: pele curta e esteira."""
    n = int(0.13 * SR)
    t = np.arange(n) / SR
    wires = bandpass(noise(n), 1800, 8200) * env_exp(n, 0.045 if accent else 0.022, 0.001)
    skin = np.sin(2 * np.pi * (196 + 60 * np.exp(-t / 0.01)) * t) * np.exp(-t / 0.03)
    return (wires * 0.8 + skin * 0.6) * (1.0 if accent else 0.42)


def pulse_low(m, seconds):
    """Nota grave curta e áspera (ostinato)."""
    t = t_axis(seconds)
    f = hz(m)
    s = sum(np.sin(2 * np.pi * f * h * t + h * 0.4) / h for h in range(1, 9))
    return fade(np.tanh(1.6 * s) * np.exp(-t / (seconds * 0.45)), 0.004, 0.02)


def tension(bpm, bars, line, stabs, density):
    """Percussão de perseguição: surdo, caixa em semicolcheias, tamborim sincopado e um ostinato
    grave. `line`: nota do ostinato por colcheia (None = pausa), um compasso por linha."""
    beat = 60.0 / bpm
    n = int(round(bars * 4 * beat * SR))
    mix = np.zeros((n, 2))

    def put(sig, beats, gain, pan=0.0):
        idx = (np.arange(len(sig)) + int(round(beats * beat * SR))) % n
        both = np.stack([sig * (1 - max(pan, 0)), sig * (1 + min(pan, 0))], axis=1) * gain
        np.add.at(mix, idx, both)

    for bar in range(bars):
        b0 = bar * 4.0
        for b, g in ((0.0, 0.62), (1.0, 0.9), (2.0, 0.55), (2.75, 0.4), (3.0, 1.0)):
            put(surdo(0.4), b0 + b, 0.3 * g)
        for s in range(16):
            strong = s in (0, 3, 6, 10, 12)
            if strong or density > 0.5 or s % 2 == 0:
                put(caixa(strong), b0 + s * 0.25, 0.34 if strong else 0.22, 0.2)
        for s in (0, 2, 5, 7, 9, 12, 14) if bar % 2 == 0 else (1, 3, 5, 8, 10, 12, 15):
            put(block(0.07, 2350.0), b0 + s * 0.25, 0.2 * density, -0.4)
        for e, note in enumerate(line[bar % len(line)]):
            if note is not None:
                # a oitava de cima carrega o ostinato nos alto-falantes pequenos (celular)
                put(pulse_low(note, beat * 0.5), b0 + e * 0.5, 0.13)
                put(pulse_low(note + 12, beat * 0.45), b0 + e * 0.5, 0.2, -0.1)
        # virada no último compasso, para o ciclo empurrar para o começo
        if bar == bars - 1:
            for s in range(8):
                put(caixa(s % 2 == 0), b0 + 2.0 + s * 0.25, 0.18 + 0.035 * s, 0.1)
    for at, notes, length in stabs:
        t = t_axis(length * beat)
        chord = sum(saw_band(hz(m), length * beat, nh=9) for m in notes) / len(notes)
        chord = chord[: len(t)] * np.minimum(1.0, t / 0.03) * np.exp(-t / (length * beat * 0.7))
        put(fade(chord, 0.01, 0.08), at, 0.55, 0.0)
    out = mix.copy()
    for delay, g in ((0.09, 0.16), (0.21, 0.09)):
        d = int(delay * SR)
        out[:, 0] += np.roll(mix[:, 1], d) * g
        out[:, 1] += np.roll(mix[:, 0], d) * g
    return np.tanh(1.2 * out / (np.max(np.abs(out)) + 1e-9)) * 0.85


def tema_perseguicao():
    D, F, G, A, Bb, C = midi("D", 2), midi("F", 2), midi("G", 2), midi("A", 2), midi("A#", 1), midi("C", 2)
    line = [[D, D, None, D, F, D, None, C], [D, D, None, D, G, F, D, None],
            [Bb, Bb, None, Bb, D, Bb, None, A - 12], [C, C, None, C, G - 12, C, None, C + 1]]
    d4, f4, a4 = midi("D", 4), midi("F", 4), midi("A", 4)
    stabs = [(0.0, [d4, f4, a4], 1.5), (6.5, [d4, f4, midi("A#", 4)], 1.5), (8.0, [midi("A#", 3), d4, f4], 1.5),
             (14.5, [midi("C", 4), midi("E", 4), midi("G", 4)], 1.5), (16.0, [d4, f4, a4], 1.5),
             (22.5, [d4, midi("G", 4), midi("A#", 4)], 1.5), (24.0, [midi("A#", 3), d4, f4], 1.5),
             (28.0, [midi("C", 4), midi("E", 4), midi("A#", 4)], 3.0)]
    return tension(144, 8, line, stabs, 1.0)


# ---------------------------------------------------------------- confronto
def shot(body_hz, crack, tail_s, grit):
    """Disparo de cinema: estalo, corpo grave que despenca e a rua respondendo em eco."""
    n = int((tail_s + 0.25) * SR)
    t = np.arange(n) / SR
    snap = highpass(noise(n), crack) * env_exp(n, 0.012, 0.0004)
    blast = bandpass(noise(n), 180, 5200) * env_exp(n, 0.045, 0.0006)
    sweep = np.cumsum(2 * np.pi * (body_hz * 0.45 + body_hz * np.exp(-t / 0.03))) / SR
    body = np.sin(sweep) * np.exp(-t / 0.075)
    out = np.tanh(grit * (snap * 0.6 + blast * 1.0 + body * 0.62))
    tail = bandpass(noise(n), 220, 2400) * env_exp(n, tail_s * 0.32, 0.02) * 0.2
    out += tail
    # fachadas em volta: três respostas, cada vez mais abafadas
    dry = out.copy()
    for delay, gain, fc in ((0.071, 0.2, 2600), (0.142, 0.12, 1500), (0.236, 0.07, 900)):
        d = int(delay * SR)
        out[d:] += lowpass(dry, fc)[:-d] * gain
    return normalize(fade(out, 0.0004, 0.12), -1.0)


def choque():
    """Enguia: estalo e o zumbido elétrico, picotado."""
    n = int(0.75 * SR)
    t = np.arange(n) / SR
    buzz = np.sign(np.sin(2 * np.pi * 62 * t)) * 0.35 + np.sin(2 * np.pi * 1240 * t) * 0.2
    gate = (np.sin(2 * np.pi * 31 * t) > -0.3).astype(float)
    crackle = highpass(noise(n), 2200) * (RNG.random(n) > 0.965) * 3.0
    out = (bandpass(buzz, 90, 5000) + crackle) * gate * np.exp(-t / 0.3)
    pop = bandpass(noise(n), 300, 6000) * env_exp(n, 0.012, 0.0005)
    return normalize(fade(out + pop * 1.4, 0.0005, 0.08), -3.0)


def metal_click(freq, decay):
    n = int(decay * 6 * SR)
    t = np.arange(n) / SR
    ring = sum(a * np.sin(2 * np.pi * freq * h * t) for h, a in ((1, 1.0), (1.53, 0.6), (2.31, 0.45), (3.7, 0.25)))
    return ring * np.exp(-t / decay) + highpass(noise(n), 2500) * env_exp(n, decay * 0.35, 0.0004) * 0.9


def recarga():
    """Tirar, encaixar e puxar: três gestos de metal e plástico."""
    out = np.zeros(int(1.45 * SR))
    for at, f, d, g in ((0.06, 900, 0.016, 0.45), (0.62, 620, 0.024, 0.8), (0.68, 1300, 0.014, 0.4),
                        (1.06, 1500, 0.02, 0.55), (1.2, 760, 0.028, 0.95)):
        add_at(out, metal_click(f, d) * g, int(at * SR))
    slide = bandpass(noise(int(0.12 * SR)), 900, 4200) * np.hanning(int(0.12 * SR)) * 0.5
    add_at(out, slide, int(1.07 * SR))
    return normalize(out, -4.0)


def clique_seco():
    return normalize(fade(metal_click(1900, 0.008)), -8.0)


def impacto_metal():
    out = metal_click(1050, 0.06)
    add_at(out, metal_click(2140, 0.035) * 0.6, 0)
    return normalize(fade(out), -5.0)


def zunido():
    """Algo passou perto demais: um sopro que desce de tom."""
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    env = np.exp(-((t - 0.07) / 0.05) ** 2)
    phase = np.cumsum(2 * np.pi * (3100 * np.exp(-t / 0.22) + 500)) / SR
    return normalize(fade((bandpass(noise(n), 1500, 7000) * 0.8 + np.sin(phase) * 0.5) * env), -6.0)


def coldre():
    """Couro e um estalo de fecho."""
    n = int(0.32 * SR)
    rub = bandpass(noise(n), 350, 2600) * np.interp(np.arange(n) / SR, [0, 0.05, 0.14, 0.3], [0, 1, 0.3, 0])
    add_at(rub, metal_click(1700, 0.01) * 0.9, int(0.17 * SR))
    return normalize(fade(rub), -8.0)


def alerta():
    """Foi visto: duas notas graves e secas, com surdo."""
    n = int(1.3 * SR)
    out = np.zeros(n)
    add_at(out, surdo(0.6), 0)
    for at, m in ((0.0, midi("D", 3)), (0.0, midi("G#", 3)), (0.16, midi("D#", 3)), (0.16, midi("A", 3))):
        s = saw_band(hz(m), 1.0, nh=10)
        s = s * np.exp(-np.arange(len(s)) / SR / 0.38)
        add_at(out, fade(s, 0.004, 0.1) * 0.35, int(at * SR))
    return normalize(fade(out, 0.001, 0.2), -4.0)


def coracao():
    """Batimento abafado (loop de 0,9 s), com pouca vida."""
    n = int(0.9 * SR)
    out = np.zeros(n)
    for at, g in ((0.02, 1.0), (0.24, 0.65)):
        m = int(0.22 * SR)
        t = np.arange(m) / SR
        add_at(out, np.sin(2 * np.pi * (44 + 30 * np.exp(-t / 0.03)) * t) * np.exp(-t / 0.06) * g, int(at * SR))
    return normalize(lowpass(out, 180), -5.0)


def tema_impasse():
    """Impasse: pedal grave, relógio de tamborim e um acorde que nunca resolve."""
    beat = 60.0 / 66
    n = int(8 * 4 * beat * SR)
    mix = np.zeros((n, 2))

    def put(sig, beats, gain, pan=0.0):
        idx = (np.arange(len(sig)) + int(round(beats * beat * SR))) % n
        np.add.at(mix, idx, np.stack([sig * (1 - max(pan, 0)), sig * (1 + min(pan, 0))], axis=1) * gain)

    for bar in range(8):
        b0 = bar * 4.0
        put(surdo(0.7), b0, 0.4)
        put(surdo(0.7), b0 + 2.5, 0.2)
        for s in range(8):
            put(block(0.05, 1900.0 if s % 4 else 2300.0), b0 + s * 0.5, 0.07, 0.35 if s % 2 else -0.35)
        root = [midi("D", 2), midi("D", 2), midi("D#", 2), midi("D", 2)][bar % 4]
        put(fade(bass_note(root, 3.8 * beat), 0.05, 0.4), b0, 0.42)
    for b0, notes in ((0.0, ("D", "F", "G#")), (8.0, ("D", "G", "A#")), (16.0, ("D#", "F", "A")), (24.0, ("D", "F", "G#"))):
        pad = pad_chord([midi(x, 3) for x in notes], 8.0 * beat)
        idx = (np.arange(len(pad)) + int(b0 * beat * SR)) % n
        env = np.clip(np.minimum(np.arange(len(pad)) / (1.2 * SR), (len(pad) - np.arange(len(pad))) / (1.2 * SR)), 0, 1)
        np.add.at(mix, idx, (pad if pad.ndim == 2 else np.stack([pad, pad], axis=1)) * env[:, None] * 0.3)
    return np.tanh(1.1 * mix / (np.max(np.abs(mix)) + 1e-9)) * 0.75


def tema_confronto():
    """Tiroteio: mais pesado e mais lento que a perseguição, com espaço para ouvir a cena."""
    D, Eb, F, A, Bb, C = midi("D", 2), midi("D#", 2), midi("F", 2), midi("A", 1), midi("A#", 1), midi("C", 2)
    line = [[D, None, D, D, None, D, Eb, None], [D, None, D, None, F, None, Eb, D],
            [Bb, None, Bb, Bb, None, Bb, C, None], [A, None, A, A, None, C, Eb, None]]
    d3, g3, a3 = midi("D", 3), midi("G#", 3), midi("A", 3)
    stabs = [(0.0, [d3, a3, midi("D", 4)], 2.0), (7.0, [d3, g3], 1.0), (8.0, [d3, midi("F", 3), a3], 2.0),
             (15.0, [midi("D#", 3), a3], 1.0), (16.0, [midi("A#", 2), d3, midi("F", 3)], 2.0),
             (24.0, [midi("A", 2), midi("D#", 3), g3], 3.0), (30.0, [midi("A", 2), midi("C#", 3), midi("G", 3)], 2.0)]
    return tension(112, 8, line, stabs, 0.7)


# ---------------------------------------------------------------- veículos
def resonances(peaks, floor=0.12):
    """Filtro de escapamento ou carroceria: picos (freq, largura, ganho) sobre um chão."""
    def fn(f):
        y = np.full_like(f, floor)
        for fc, width, gain in peaks:
            y += gain * np.exp(-0.5 * ((f - fc) / width) ** 2)
        return y
    return fn


def firing(pos, uneven, sharp, rasp):
    """Trem de explosões: cada cilindro com a sua força, mais o sopro do escapamento."""
    k = pos.astype(int)
    ph = pos - k
    amps = 1.0 + uneven * np.array([0.0, -0.8, 0.45, -0.35])[k % 4]
    pulse = amps * (np.exp(-ph * sharp) - np.exp(-ph * sharp * 6.0))
    pulse -= pulse.mean()
    hiss = noise(len(pos)) * (0.25 + np.clip(pulse, 0.0, None) * 2.0)
    return pulse + rasp * highpass(lowpass(hiss, 3200.0), 260.0) * 0.35


def engine_loop(rpm, seconds, uneven, sharp, rasp, peaks, top):
    """Motor de quatro cilindros em giro constante (loop): duas explosões por volta."""
    n = int(seconds * SR)
    cycles = round(rpm / 60.0 * 2.0 * seconds / 4.0) * 4       # voltas completas dos quatro cilindros
    x = firing(np.arange(n) * cycles / n, uneven, sharp, rasp)
    x = lowpass(spectral(x, resonances(peaks)), top)
    return highpass(x, 28.0)


def motor_baixo():
    """Motor a gasolina a 1300 rpm (VehicleAudio.LOW_RPM)."""
    x = engine_loop(1300.0, 2.0, 0.3, 5.0, 0.22, [(62, 26, 1.0), (128, 40, 0.75), (260, 80, 0.4), (520, 160, 0.2)], 1500.0)
    return rms_normalize(np.tanh(x / np.std(x) * 0.6), -17)


def motor_diesel():
    """Diesel de furgão e picape a 1300 rpm: mais grave, com o martelar dos bicos."""
    x = engine_loop(1300.0, 2.0, 0.42, 7.0, 0.3, [(48, 20, 1.0), (96, 30, 0.9), (190, 60, 0.5), (840, 260, 0.16)], 2100.0)
    n = len(x)
    knock = np.zeros(n)
    hits = round(1300.0 / 60.0 * 2.0 * 2.0 / 4.0) * 4
    for i in range(hits):
        m = int(0.012 * SR)
        s = np.zeros(m)
        for f in (1150.0, 1720.0, 2600.0):
            s += np.sin(2 * np.pi * f * np.arange(m) / SR + RNG.uniform(0, 6.28)) * np.exp(-np.arange(m) / SR / 0.0025)
        add_at(knock, s * RNG.uniform(0.6, 1.0), int(i * n / hits), wrap=True)
    y = x / np.std(x) * 0.6 + knock * 0.16
    return rms_normalize(np.tanh(y), -17)


def motor_alto():
    """O mesmo motor cheio, a 3600 rpm (VehicleAudio.HIGH_RPM)."""
    x = engine_loop(3600.0, 2.0, 0.16, 3.4, 0.42, [(120, 45, 0.8), (240, 60, 1.0), (430, 120, 0.7), (900, 260, 0.38), (1700, 420, 0.16)], 3400.0)
    return rms_normalize(np.tanh(x / np.std(x) * 0.85), -16)


def motor_moto():
    """Moto pequena de um cilindro a 3000 rpm: estalos espaçados e metálicos."""
    n = int(2.0 * SR)
    pos = np.arange(n) * 50.0 / n
    ph = pos - pos.astype(int)
    pulse = np.exp(-ph * 9.0) - np.exp(-ph * 70.0)
    pulse -= pulse.mean()
    x = pulse + 0.3 * bandpass(noise(n), 500.0, 3800.0) * np.exp(-ph * 7.0)
    x = lowpass(spectral(x, resonances([(75, 28, 0.9), (180, 60, 1.0), (430, 130, 0.7), (1300, 420, 0.3)])), 3600.0)
    return rms_normalize(np.tanh(x / np.std(x) * 0.8), -17)


def motor_moto_alto():
    """O mesmo cilindro cheio, a 7000 rpm (VehicleAudio.MOTO): os estalos viram um zumbido rouco."""
    n = int(2.0 * SR)
    pos = np.arange(n) * 117.0 / n                            # explosões por loop: 7000 rpm, uma a cada duas voltas
    ph = pos - pos.astype(int)
    force = 1.0 + 0.16 * RNG.uniform(-1.0, 1.0, 118)[pos.astype(int)]
    pulse = force * (np.exp(-ph * 5.5) - np.exp(-ph * 46.0))
    pulse -= pulse.mean()
    x = pulse + 0.34 * bandpass(noise(n), 700.0, 5200.0) * np.exp(-ph * 4.0)
    x = lowpass(spectral(x, resonances([(117, 40, 0.8), (240, 70, 1.0), (520, 150, 0.8), (1150, 330, 0.5), (2300, 600, 0.2)])), 4800.0)
    return rms_normalize(np.tanh(x / np.std(x) * 0.95), -16)


def moto_descanso():
    """O descanso da moto: a mola estica e o pé de metal bate no fim do curso."""
    n = int(0.34 * SR)
    x = np.zeros(n)
    m = int(0.1 * SR)
    k = np.arange(m) / m
    spring = np.sin(2 * np.pi * np.cumsum(1500.0 + 900.0 * k) / SR) * np.hanning(m) * 0.12
    add_at(x, spring + bandpass(noise(m), 900.0, 3000.0) * np.hanning(m) * 0.1, 0)
    for f, a, d in ((520.0, 1.0, 0.03), (1310.0, 0.7, 0.045), (2470.0, 0.4, 0.035), (3900.0, 0.2, 0.02)):
        add_at(x, tone(f, 0.24, ((1, a),), decay=d), int(0.1 * SR))
    add_at(x, bandpass(noise(m), 300.0, 2600.0) * env_exp(m, 0.012) * 1.2, int(0.1 * SR))
    return normalize(fade(x, 0.002, 0.04), -6)


def capacete():
    """Capacete entrando na cabeça: a espuma roçando, abafada, e a viseira que fecha."""
    n = int(0.62 * SR)
    t = np.arange(n) / SR
    x = bandpass(pink(n), 180.0, 1500.0) * np.exp(-((t - 0.16) / 0.09) ** 2) * 1.1
    m = int(0.12 * SR)
    click = bandpass(noise(m), 1100.0, 5200.0) * env_exp(m, 0.006) + tone(880.0, 0.12, ((1, 0.5), (2.3, 0.3)), decay=0.014)[:m]
    add_at(x, click * 0.9, int(0.4 * SR))
    add_at(x, click * 0.35, int(0.435 * SR))
    return normalize(fade(x, 0.01, 0.08), -8)


def metal_arrasta():
    """Metal raspando no asfalto (loop): a moto que escorrega caída."""
    n = int(1.6 * SR)
    grit = np.abs(lowpass(noise(n), 90.0))
    grit = 0.35 + grit / np.std(grit) * 0.4
    x = bandpass(noise(n), 900.0, 6500.0) * grit
    x = spectral(x, resonances([(1450, 160, 1.0), (2380, 220, 0.9), (3650, 300, 0.7), (5200, 420, 0.35)], 0.3))
    x += bandpass(noise(n), 110.0, 520.0) * 0.5 * grit
    return rms_normalize(np.tanh(x / np.std(x) * 0.7), -17)


def slow_wave(n, cycles, phase=0.0):
    """Onda lenta de −1 a 1 que fecha no fim do loop."""
    return np.sin(2 * np.pi * cycles * np.arange(n) / n + phase)


def rodagem():
    """Pneu no asfalto (loop): sopro grave com o miudinho da pista."""
    n = int(3.0 * SR)
    low = bandpass(pink(n), 55.0, 340.0) * (1.0 + 0.15 * slow_wave(n, 7))
    grit = bandpass(noise(n), 420.0, 1500.0) * (1.0 + 0.3 * slow_wave(n, 19, 1.1))
    return rms_normalize(low / np.std(low) + grit / np.std(grit) * 0.32, -18)


def pneu_canta():
    """Pneu cantando (loop): vozes próximas que tremem, sem nota definida."""
    seconds = 1.8
    n = int(seconds * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f, a in ((690.0, 1.0), (735.0, 0.8), (1010.0, 0.55), (1390.0, 0.4), (2080.0, 0.22)):
        ph = 2 * np.pi * round(f * seconds) / seconds * t + RNG.uniform(0, 6.28)
        for k in (3, 5, 8, 13):
            ph += 0.9 * slow_wave(n, k, RNG.uniform(0, 6.28))
        x += a * np.sin(ph) * (1.0 + 0.33 * slow_wave(n, 20, RNG.uniform(0, 6.28)))
    air = bandpass(noise(n), 600.0, 3200.0)
    return rms_normalize(np.tanh(x * 0.6) + air / np.std(air) * 0.3, -17)


def buzina():
    """Buzina de carro (loop): duas cornetas em terça."""
    t = t_axis(1.0)
    x = np.zeros_like(t)
    for f in (415.0, 523.0):
        for h, a in ((1, 0.6), (2, 1.0), (3, 0.85), (4, 0.5), (5, 0.42), (7, 0.22), (9, 0.12)):
            x += a * np.sin(2 * np.pi * f * h * t + h * 0.7)
    return rms_normalize(np.tanh(x * 0.5), -14)


def buzina_moto():
    """Dois toques curtos de buzina pequena: a moto avisa que passa pelo corredor."""
    x = np.zeros(int(0.32 * SR))
    for start, long in ((0.0, 0.075), (0.145, 0.11)):
        t = t_axis(long)
        y = np.zeros_like(t)
        for h, a in ((1, 0.5), (2, 1.0), (3, 0.9), (4, 0.55), (5, 0.5), (6, 0.3), (8, 0.18)):
            y += a * np.sin(2 * np.pi * 505.0 * h * t + h * 0.9)
        add_at(x, np.tanh(y * 0.5) * np.clip(t / 0.006, 0, 1) * np.clip((long - t) / 0.014, 0, 1), int(start * SR))
    return rms_normalize(x, -17)


def sirene_longa():
    """Sirene de viatura em uivo lento (loop de 4,6 s): sobe depressa e desce devagar."""
    n = int(4.6 * SR)
    u = np.arange(n) / n
    rise = 0.42
    k = np.where(u < rise, 0.5 - 0.5 * np.cos(np.pi * u / rise), 0.5 + 0.5 * np.cos(np.pi * (u - rise) / (1.0 - rise)))
    freq = 610.0 * (1420.0 / 610.0) ** k
    turns = np.sum(freq) / SR
    freq *= round(turns) / turns                                # fecha o loop sem estalo
    ph = 2 * np.pi * np.cumsum(freq) / SR
    x = np.sin(ph) + 0.42 * np.sin(3 * ph + 0.4) + 0.2 * np.sin(5 * ph) + 0.16 * np.sin(2 * ph + 1.0)
    return rms_normalize(np.tanh(bandpass(x, 420.0, 3400.0) * 1.1), -15)


def partida():
    """Chave no contato: o arranque gira o motor e ele pega."""
    crank = int(0.52 * SR)
    t = np.arange(crank) / SR
    turn = 0.55 + 0.45 * np.sin(2 * np.pi * 7.6 * t - 1.2)
    whir = np.zeros(crank)
    for f, a in ((172.0, 1.0), (344.0, 0.6), (690.0, 0.45), (1380.0, 0.2)):
        whir += a * np.sin(2 * np.pi * f * t * (1.0 + 0.012 * np.sin(2 * np.pi * 7.6 * t)))
    a = (whir * 0.5 + bandpass(noise(crank), 300.0, 2400.0) * 0.5) * turn
    m = int(1.15 * SR)
    v = np.arange(m) / m
    rpm = 950.0 + 1150.0 * np.exp(-((v - 0.14) / 0.13) ** 2)
    b = firing(np.cumsum(rpm / 30.0) / SR, 0.25, 4.6, 0.3)
    b = lowpass(spectral(b, resonances([(70, 30, 1.0), (140, 45, 0.8), (300, 90, 0.5), (640, 200, 0.25)])), 2400.0)
    out = np.zeros(crank + m)
    out[:crank] += fade(a / np.std(a) * 0.5, 0.01, 0.05)
    at = crank - int(0.04 * SR)
    out[at:at + m] += fade(b / np.std(b) * 0.8, 0.03, 0.5)
    return normalize(np.tanh(out * 0.7), -3)


def batida_leve():
    """Encostão: para-choque de plástico e um baque curto."""
    n = int(0.45 * SR)
    thud = tone(78.0, 0.45, ((1, 1.0), (2, 0.4)), decay=0.07)[:n]
    plastic = bandpass(noise(n), 260.0, 1900.0) * env_exp(n, 0.045)
    tick = bandpass(noise(n), 2200.0, 6000.0) * env_exp(n, 0.012)
    return normalize(thud * 1.2 + plastic * 1.1 + tick * 0.4, -3)


def batida_forte():
    """Lataria: o baque, a chapa dobrando e o vidro caindo depois."""
    n = int(1.5 * SR)
    x = tone(52.0, 1.5, ((1, 1.6), (2, 0.7), (3, 0.3)), decay=0.13)[:n]
    x += lowpass(noise(n), 900.0) * env_exp(n, 0.09) * 2.4
    x += bandpass(noise(n), 700.0, 4200.0) * env_exp(n, 0.16) * 1.1
    for f in (214.0, 337.0, 521.0, 768.0, 1130.0, 1690.0):
        x += tone(f * RNG.uniform(0.97, 1.03), 1.5, ((1, 0.32),), decay=RNG.uniform(0.09, 0.3))[:n]
    for _ in range(34):
        m = int(RNG.uniform(0.02, 0.09) * SR)
        s = np.sin(2 * np.pi * RNG.uniform(3200.0, 9000.0) * np.arange(m) / SR) * env_exp(m, m / SR / 4.0)
        add_at(x, s * RNG.uniform(0.05, 0.22), int((0.07 + RNG.exponential(0.2)) * SR))
    return normalize(np.tanh(fade(x, 0.001, 0.2) * 0.8), -1.5)


def carro_porta_abre():
    """Trinco e a borracha descolando."""
    n = int(0.42 * SR)
    x = np.zeros(n)
    for at, g in ((0.0, 0.7), (0.05, 1.0)):
        m = int(0.05 * SR)
        s = bandpass(noise(m), 700.0, 3600.0) * env_exp(m, 0.008) + tone(410.0, 0.05, ((1, 0.5), (2.7, 0.3)), decay=0.012)[:m]
        add_at(x, s * g, int(at * SR))
    rub = bandpass(noise(n), 180.0, 900.0) * np.exp(-((np.arange(n) / SR - 0.2) / 0.07) ** 2) * 0.35
    return normalize(x + rub, -7)


def onibus_ar():
    """Ar comprimido do ônibus: a porta ou o freio."""
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    x = highpass(noise(n), 1400.0) * np.clip(t / 0.02, 0.0, 1.0) * np.exp(-t / 0.24)
    x += tone(96.0, 0.9, ((1, 0.8),), decay=0.05)[:n] * 0.6
    return normalize(fade(x, 0.002, 0.2), -6)


def vidro():
    """Vidro elétrico descendo: o motorzinho, a borracha e o batente no fim."""
    n = int(1.05 * SR)
    t = np.arange(n) / SR
    run = np.clip(t / 0.05, 0.0, 1.0) * np.clip((0.93 - t) / 0.03, 0.0, 1.0)
    f = 172.0 * (1.0 - 0.07 * t) * (1.0 + 0.012 * np.sin(2 * np.pi * 11.0 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = (np.sin(ph) * 0.5 + np.sin(ph * 2.0) * 0.34 + np.sin(ph * 5.0) * 0.16 + np.sin(ph * 9.0) * 0.07) * run
    x += bandpass(noise(n), 900.0, 3200.0) * 0.13 * run
    m = int(0.09 * SR)
    add_at(x, tone(88.0, 0.09, ((1, 1.0), (2.4, 0.4)), decay=0.02)[:m] * 0.8, int(0.92 * SR))
    return normalize(fade(x, 0.004, 0.04), -9)


def agua_queda():
    """Corpo caindo na água: o baque abafado, o leque de gotas e as bolhas que sobem."""
    n = int(1.9 * SR)
    t = np.arange(n) / SR
    x = lowpass(noise(n), 300.0) * np.exp(-t / 0.11) * 3.0
    x += bandpass(noise(n), 650.0, 5200.0) * np.clip(t / 0.018, 0.0, 1.0) * np.exp(-t / 0.24)
    late = np.maximum(t - 0.12, 0.0)
    x += highpass(noise(n), 3500.0) * np.clip(late / 0.2, 0.0, 1.0) * np.exp(-late / 0.4) * 0.3
    for _ in range(26):
        m = int(RNG.uniform(0.03, 0.09) * SR)
        k = np.arange(m) / m
        ph = 2 * np.pi * np.cumsum(RNG.uniform(240.0, 900.0) * (1.0 + 0.9 * k)) / SR
        add_at(x, np.sin(ph) * np.hanning(m) * RNG.uniform(0.15, 0.4), int((0.22 + RNG.uniform(0.0, 1.0) ** 1.6 * 1.3) * SR))
    return normalize(fade(x, 0.002, 0.3), -3)


# ---------------------------------------------------------------- catálogo
CATALOG = {
    "passo_asfalto": (lambda: footstep("asfalto"), False),
    "passo_concreto": (lambda: footstep("concreto"), False),
    "passo_areia": (lambda: footstep("areia"), False),
    "porta_batida": (door_knock, False),
    "porta_abrir": (door_open, False),
    "porta_fechar": (door_close, False),
    "trovao": (thunder, False),
    "ui_hover": (ui_hover, False),
    "ui_confirm": (ui_confirm, False),
    "ui_evidencia": (ui_evidencia, False),
    "ui_objetivo": (ui_objetivo, False),
    "ui_anotar": (ui_anotar, False),
    "ui_ligar": (ui_ligar, False),
    "ui_erro": (ui_erro, False),
    "radio_chiado": (radio_chiado, False),
    "radio_chamado": (radio_chamado, False),
    "algema": (algema, False),
    "sirene_curta": (sirene_curta, False),
    "carro_porta": (carro_porta, False),
    "papel": (papel, False),
    "roupa": (roupa, False),
    "motor_baixo": (motor_baixo, False),
    "motor_diesel": (motor_diesel, False),
    "motor_alto": (motor_alto, False),
    "motor_moto": (motor_moto, False),
    "motor_moto_alto": (motor_moto_alto, False),
    "moto_descanso": (moto_descanso, False),
    "capacete": (capacete, False),
    "metal_arrasta": (metal_arrasta, False),
    "rodagem": (rodagem, False),
    "pneu_canta": (pneu_canta, False),
    "buzina": (buzina, False),
    "buzina_moto": (buzina_moto, False),
    "sirene_longa": (sirene_longa, False),
    "partida": (partida, False),
    "batida_leve": (batida_leve, False),
    "batida_forte": (batida_forte, False),
    "carro_porta_abre": (carro_porta_abre, False),
    "onibus_ar": (onibus_ar, False),
    "vidro": (vidro, False),
    "agua_queda": (agua_queda, False),
    "festa": (festa, False),
    "tiro_arara": (lambda: shot(150, 1800, 0.75, 1.7), False),
    "tiro_carijo": (lambda: shot(110, 1200, 0.9, 1.9), False),
    "choque": (choque, False),
    "recarga": (recarga, False),
    "clique_seco": (clique_seco, False),
    "impacto_metal": (impacto_metal, False),
    "zunido": (zunido, False),
    "coldre": (coldre, False),
    "alerta": (alerta, False),
    "coracao": (coracao, False),
    "amb_cidade": (amb_cidade, False),
    "amb_praia": (amb_praia, False),
    "amb_morro": (amb_morro, False),
    "amb_noite": (amb_noite, False),
    "amb_chuva": (amb_chuva, False),
    "amb_tunel": (amb_tunel, False),
    "amb_porto": (amb_porto, False),
    "amb_gente": (amb_gente, False),
    "navio_apito": (navio_apito, False),
    "gaivota_1": (lambda: gaivota([(0.0, 1150, 0.46, 0.2, 1.0), (0.62, 1120, 0.42, 0.22, 0.85), (1.18, 1060, 0.4, 0.25, 0.7)]), False),
    "gaivota_2": (lambda: gaivota([(i * 0.23, 1240 - i * 28, 0.17, 0.12, 0.9 - i * 0.08) for i in range(7)]), False),
    "gaivota_3": (lambda: gaivota([(0.0, 980, 0.72, 0.3, 1.0), (0.95, 1020, 0.3, 0.15, 0.5)]), False),
    "conteiner": (conteiner, False),
    "solda": (solda, False),
    "prensa_motor": (prensa_motor, False),
    "prensa_fecha": (prensa_fecha, False),
    "prensa_para": (prensa_para, False),
    "lata_batida": (lata_batida, False),
    "telefone_toca": (telefone_toca, False),
    "music_tema_prologo": (tema_prologo, True),
    "music_tema_menu": (tema_menu, True),
    "music_perseguicao": (tema_perseguicao, True),
    "music_impasse": (tema_impasse, True),
    "music_confronto": (tema_confronto, True),
}


LOOPS = ["motor_baixo", "motor_diesel", "motor_alto", "motor_moto", "motor_moto_alto", "metal_arrasta", "rodagem", "prensa_motor", "pneu_canta", "buzina", "sirene_longa"]


def calm_start(x):
    """Gira um loop para ele começar num trecho calmo: a compactação erra mais no meio de um ataque."""
    m = int(0.004 * SR)
    ext = np.concatenate([x[-m:], x, x[:m]])
    rough = np.convolve(np.abs(np.diff(ext, prepend=ext[0])) + 0.15 * np.abs(ext), np.ones(2 * m), "same")[m:-m]
    return np.roll(x, -int(np.argmin(rough)))


def main(names):
    todo = names or list(CATALOG.keys())
    print(f"Gerando {len(todo)} sons em {os.path.normpath(OUT)}")
    for name in todo:
        fn, stereo = CATALOG[name]
        x = fn()
        if name in LOOPS:
            x = calm_start(x)
        write(name, x, stereo=stereo, quality=5 if name.startswith("music_") else (6 if name in LOOPS else 4))


if __name__ == "__main__":
    main(sys.argv[1:])
