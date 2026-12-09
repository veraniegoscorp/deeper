"""Genera los assets originales del modo Supervivencia de DEEPER.

Todo se crea por código (síntesis de audio y pixel art dibujado píxel a píxel),
así que son assets propios del grupo y no necesitan licencia de terceros.

Salidas:
  assets/audio/sfx/*.wav          efectos de sonido
  assets/audio/musica/*.ogg       música en loop (necesita ffmpeg en el PATH)
  assets/enemigos/*.png           hojas de sprites de enemigos
  assets/enemigos/*_frames.tres   SpriteFrames para AnimatedSprite2D
  assets/efectos/*.png            moneda, proyectil y sombra

Uso (desde la raíz del proyecto):  python herramientas/generar_assets.py
Solo usa la biblioteca estándar de Python.
"""

import math
import os
import random
import struct
import subprocess
import sys
import wave
import zlib

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SR = 22050
random.seed(7)


def ruta(*partes):
    p = os.path.join(RAIZ, *partes)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    return p


# ============================================================== AUDIO

def midi(nombre):
    """'A4' -> 69, 'C#5' -> 73."""
    notas = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    base = notas[nombre[0]]
    resto = nombre[1:]
    if resto.startswith("#"):
        base += 1
        resto = resto[1:]
    elif resto.startswith("b"):
        base -= 1
        resto = resto[1:]
    return 12 * (int(resto) + 1) + base


def freq(n):
    if isinstance(n, str):
        n = midi(n)
    return 440.0 * 2 ** ((n - 69) / 12.0)


def cuadrada(fase, duty=0.5):
    return 1.0 if (fase % 1.0) < duty else -1.0


def triangular(fase):
    f = fase % 1.0
    return 4.0 * f - 1.0 if f < 0.5 else 3.0 - 4.0 * f


def sierra(fase):
    return 2.0 * (fase % 1.0) - 1.0


def guardar_wav(path, muestras, volumen=0.85):
    pico = max(1e-6, max(abs(m) for m in muestras))
    escala = volumen / pico
    datos = bytearray()
    for m in muestras:
        datos += struct.pack("<h", int(max(-1.0, min(1.0, m * escala)) * 32767))
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(datos))


def envolvente(i, n, ataque=0.005, liberacion=0.04):
    t = i / SR
    total = n / SR
    a = min(1.0, t / ataque) if ataque > 0 else 1.0
    r = min(1.0, (total - t) / liberacion) if liberacion > 0 else 1.0
    return max(0.0, min(a, r))


def tono(duracion, f_ini, f_fin=None, forma="cuadrada", duty=0.5, decaimiento=0.0, vibrato=0.0, vib_hz=6.0,
         ataque=0.004, liberacion=0.03, vol=1.0):
    n = int(duracion * SR)
    f_fin = f_ini if f_fin is None else f_fin
    out = []
    fase = 0.0
    for i in range(n):
        t = i / SR
        k = i / max(1, n - 1)
        f = f_ini * (f_fin / f_ini) ** k
        if vibrato:
            f *= 1.0 + vibrato * math.sin(2 * math.pi * vib_hz * t)
        fase += f / SR
        if forma == "cuadrada":
            s = cuadrada(fase, duty)
        elif forma == "triangular":
            s = triangular(fase)
        elif forma == "sierra":
            s = sierra(fase)
        else:
            s = math.sin(2 * math.pi * fase)
        amp = envolvente(i, n, ataque, liberacion) * vol
        if decaimiento:
            amp *= math.exp(-decaimiento * t)
        out.append(s * amp)
    return out


def ruido(duracion, decaimiento=20.0, corte_ini=1.0, corte_fin=None, vol=1.0, ataque=0.002):
    """Ruido blanco con un filtro pasa-bajos de un polo que puede barrer."""
    n = int(duracion * SR)
    corte_fin = corte_ini if corte_fin is None else corte_fin
    out = []
    y = 0.0
    for i in range(n):
        k = i / max(1, n - 1)
        a = corte_ini + (corte_fin - corte_ini) * k
        y += a * (random.uniform(-1, 1) - y)
        t = i / SR
        out.append(y * math.exp(-decaimiento * t) * min(1.0, t / ataque) * vol)
    return out


def mezclar(*pistas, desfases=None):
    desfases = desfases or [0.0] * len(pistas)
    largo = max(int(d * SR) + len(p) for p, d in zip(pistas, desfases))
    out = [0.0] * largo
    for p, d in zip(pistas, desfases):
        o = int(d * SR)
        for i, m in enumerate(p):
            out[o + i] += m
    return out


def secuencia(notas, dur_nota, forma="cuadrada", duty=0.5, vol=1.0, decaimiento=4.0):
    pistas = []
    desfases = []
    for idx, n in enumerate(notas):
        pistas.append(tono(dur_nota * 1.6, freq(n), forma=forma, duty=duty, decaimiento=decaimiento, vol=vol))
        desfases.append(idx * dur_nota)
    return mezclar(*pistas, desfases=desfases)


def generar_sfx():
    d = lambda nombre: ruta("assets", "audio", "sfx", nombre + ".wav")
    # Ataque con espada: silbido de ruido que baja de tono.
    guardar_wav(d("espada"), mezclar(
        ruido(0.2, decaimiento=12, corte_ini=0.65, corte_fin=0.08, ataque=0.03),
        tono(0.16, 900, 260, forma="seno", vol=0.25, liberacion=0.05)))
    # Disparo de arco: cuerda que vibra + soplido.
    guardar_wav(d("arco"), mezclar(
        tono(0.22, 190, 140, forma="triangular", decaimiento=14, vol=0.9),
        ruido(0.18, decaimiento=18, corte_ini=0.4, corte_fin=0.05, vol=0.6),
        tono(0.03, 1200, 600, vol=0.3)))
    # Jugador recibe daño: golpe grave + quejido descendente.
    guardar_wav(d("jugador_herido"), mezclar(
        ruido(0.08, decaimiento=30, corte_ini=0.5, vol=0.9),
        tono(0.3, 330, 110, duty=0.5, vibrato=0.04, vib_hz=25, vol=0.7, liberacion=0.08)))
    # Golpe a un enemigo.
    guardar_wav(d("enemigo_golpe"), mezclar(
        ruido(0.07, decaimiento=40, corte_ini=0.9, vol=0.8),
        tono(0.08, 640, 280, duty=0.25, vol=0.6)))
    # Muerte de enemigo: pop + caída de tono.
    guardar_wav(d("enemigo_muerte"), mezclar(
        tono(0.38, 520, 55, duty=0.5, vol=0.7, liberacion=0.1),
        ruido(0.35, decaimiento=9, corte_ini=0.6, corte_fin=0.1, vol=0.8)))
    # Moneda / puntos: dos notas agudas (B5 -> E6).
    guardar_wav(d("moneda"), mezclar(
        tono(0.07, freq("B5"), duty=0.25, vol=0.7),
        tono(0.22, freq("E6"), duty=0.25, decaimiento=10, vol=0.7), desfases=[0, 0.065]))
    # Disparo mágico del hechicero (se reproduce posicional).
    guardar_wav(d("disparo_enemigo"), mezclar(
        tono(0.32, 260, 950, forma="seno", vibrato=0.08, vib_hz=28, vol=0.8, liberacion=0.08),
        tono(0.32, 520, 1900, forma="triangular", vol=0.25, liberacion=0.08)))
    # Inicio de oleada: fanfarria corta.
    guardar_wav(d("oleada"), secuencia(["A4", "C#5", "E5", "A5"], 0.11, duty=0.5, vol=0.6, decaimiento=3))
    # Rugido del jefe.
    guardar_wav(d("jefe_rugido"), mezclar(
        tono(1.2, 95, 48, forma="sierra", vibrato=0.08, vib_hz=7, ataque=0.15, liberacion=0.35, vol=0.8),
        tono(1.2, 143, 70, duty=0.3, vibrato=0.06, vib_hz=9, ataque=0.15, liberacion=0.35, vol=0.35),
        ruido(1.2, decaimiento=1.6, corte_ini=0.25, corte_fin=0.08, ataque=0.15, vol=0.7)))
    # Golpe fuerte del jefe al caer.
    guardar_wav(d("jefe_golpe"), mezclar(
        tono(0.45, 120, 35, forma="seno", vol=1.0, liberacion=0.15),
        ruido(0.3, decaimiento=10, corte_ini=0.35, corte_fin=0.05, vol=0.8)))
    # Mejora obtenida: arpegio ascendente.
    guardar_wav(d("mejora"), secuencia(["C5", "E5", "G5", "C6", "E6"], 0.06, duty=0.25, vol=0.6, decaimiento=6))
    # Curación: brillo suave.
    guardar_wav(d("curacion"), secuencia(["E5", "G#5", "B5", "E6"], 0.08, forma="triangular", vol=0.8,
                                          decaimiento=5))
    # Victoria y derrota.
    guardar_wav(d("victoria"), mezclar(
        secuencia(["C5", "E5", "G5", "C6"], 0.14, duty=0.5, vol=0.5, decaimiento=3),
        tono(0.9, freq("C6"), duty=0.25, vibrato=0.01, decaimiento=2, vol=0.5),
        tono(0.9, freq("G5"), forma="triangular", decaimiento=2, vol=0.5),
        desfases=[0, 0.6, 0.6]))
    guardar_wav(d("derrota"), mezclar(
        secuencia(["G4", "F#4", "F4"], 0.28, forma="triangular", vol=0.8, decaimiento=2),
        tono(1.0, freq("E4"), freq("D4"), duty=0.5, vibrato=0.02, vib_hz=5, decaimiento=1.5, vol=0.45),
        tono(1.0, freq("E2"), forma="triangular", decaimiento=1.5, vol=0.8),
        desfases=[0, 0.84, 0.84]))
    # Clic de interfaz.
    guardar_wav(d("clic"), tono(0.05, 820, 620, duty=0.25, liberacion=0.02, vol=0.6), volumen=0.5)
    # Combo: nota aguda corta (se le cambia el pitch según el multiplicador).
    guardar_wav(d("combo"), mezclar(tono(0.12, freq("A5"), duty=0.125, decaimiento=12, vol=0.6),
                                    tono(0.12, freq("E6"), duty=0.25, decaimiento=12, vol=0.4), desfases=[0, 0.04]))


# --------------------------------------------------------- música

class Pista:
    def __init__(self, bpm, compases):
        self.paso = 60.0 / bpm / 4.0  # semicorchea
        self.n = int(round(compases * 16 * self.paso * SR))
        self.buf = [0.0] * self.n

    def poner(self, muestras, paso):
        """Suma muestras desde un paso; lo que sobra al final da la vuelta (loop sin cortes)."""
        o = int(round(paso * self.paso * SR))
        n = self.n
        b = self.buf
        for i, m in enumerate(muestras):
            b[(o + i) % n] += m

    def nota(self, nota, paso, pasos, forma="cuadrada", duty=0.5, vol=0.3, decaimiento=0.0, vibrato=0.0,
             liberacion=0.04):
        if nota is None:
            return
        dur = pasos * self.paso
        self.poner(tono(dur, freq(nota), forma=forma, duty=duty, vol=vol, decaimiento=decaimiento,
                        vibrato=vibrato, vib_hz=5.5, liberacion=liberacion), paso)

    def bombo(self, paso, vol=0.9):
        self.poner(tono(0.16, 150, 42, forma="seno", vol=vol, liberacion=0.04), paso)

    def caja(self, paso, vol=0.45):
        self.poner(mezclar(ruido(0.14, decaimiento=22, corte_ini=0.8, vol=vol),
                           tono(0.06, 190, 150, forma="triangular", vol=vol * 0.6)), paso)

    def charles(self, paso, vol=0.12):
        r = ruido(0.04, decaimiento=80, corte_ini=1.0, vol=vol)
        # pasa-altos simple: diferencia entre muestras
        self.poner([r[i] - (r[i - 1] if i else 0) for i in range(len(r))], paso)


def leer_melodia(texto):
    """'A4:2 C5:2 R:4' -> [(nota|None, pasos)]"""
    out = []
    for tok in texto.split():
        n, p = tok.split(":")
        out.append((None if n == "R" else n, int(p)))
    return out


ACORDES = {
    "Am": ["A", "C", "E"], "F": ["F", "A", "C"], "C": ["C", "E", "G"], "G": ["G", "B", "D"],
    "E": ["E", "G#", "B"], "Dm": ["D", "F", "A"], "Bb": ["Bb", "D", "F"], "A": ["A", "C#", "E"],
    "Gm": ["G", "Bb", "D"],
}


def acorde(nombre, octava):
    notas = ACORDES[nombre]
    raiz = midi(notas[0] + str(octava))
    out = []
    for n in notas:
        m = midi(n + str(octava))
        if m < raiz:
            m += 12
        out.append(m)
    return out


def tocar_melodia(pista, texto, inicio, **kw):
    paso = inicio
    for nota, pasos in leer_melodia(texto):
        pista.nota(nota, paso, pasos, **kw)
        paso += pasos


def musica_juego():
    p = Pista(132, 16)
    acordes = ["Am", "F", "C", "G", "Am", "F", "G", "E"] * 2
    melodia = (
        "A4:2 C5:2 E5:2 A5:2 G5:2 E5:2 C5:2 D5:2 "
        "C5:4 A4:2 C5:2 F5:4 E5:2 C5:2 "
        "E5:2 G5:2 C6:2 G5:2 E5:2 G5:2 E5:2 D5:2 "
        "D5:6 B4:2 G4:4 R:4 "
        "A5:2 G5:2 E5:2 C5:2 D5:2 E5:2 A4:4 "
        "F5:3 E5:1 C5:2 A4:2 C5:4 F5:4 "
        "G5:2 F5:2 D5:2 B4:2 D5:2 G5:2 B5:4 "
        "G#5:4 E5:4 B4:4 E5:4 "
    )
    tocar_melodia(p, melodia, 0, duty=0.25, vol=0.22, decaimiento=1.5, vibrato=0.006)
    # segunda vuelta: melodía una octava arriba más suave + arpegio
    tocar_melodia(p, melodia, 128, duty=0.125, vol=0.12, decaimiento=2.0)
    for c, nombre in enumerate(acordes):
        base = c * 16
        raiz = acorde(nombre, 2)[0]
        patron = [0, 0, 12, 0, 7, 0, 12, 7]
        for k, inter in enumerate(patron):
            p.nota(raiz + inter, base + k * 2, 2, forma="triangular", vol=0.5, liberacion=0.02)
        for paso in (0, 6, 8):
            p.bombo(base + paso)
        for paso in (4, 12):
            p.caja(base + paso)
        for paso in range(0, 16, 2):
            p.charles(base + paso, vol=0.08 if paso % 4 == 0 else 0.13)
        if c >= 8:
            tonos = acorde(nombre, 4)
            for k in range(16):
                p.nota(tonos[k % 3] + (12 if k % 6 >= 3 else 0), base + k, 1, duty=0.125, vol=0.06,
                       decaimiento=8)
    return p


def musica_menu():
    p = Pista(84, 8)
    acordes = ["Am", "F", "C", "G", "Am", "F", "G", "E"]
    for c, nombre in enumerate(acordes):
        base = c * 16
        tonos = acorde(nombre, 3)
        arpegio = [tonos[0], tonos[1], tonos[2], tonos[0] + 12, tonos[2], tonos[1], tonos[2], tonos[0] + 12]
        for k, n in enumerate(arpegio):
            p.nota(n, base + k * 2, 3, forma="triangular", vol=0.28, decaimiento=2.5)
        p.nota(tonos[0] - 12, base, 16, forma="triangular", vol=0.35, decaimiento=0.5, liberacion=0.2)
    melodia = (
        "E5:6 D5:2 C5:4 B4:4 "
        "A4:8 C5:4 F5:4 "
        "E5:6 G5:2 E5:4 C5:4 "
        "D5:12 R:4 "
        "E5:6 D5:2 C5:4 E5:4 "
        "A5:8 G5:4 F5:4 "
        "D5:6 E5:2 F5:4 D5:4 "
        "G#4:8 B4:8 "
    )
    tocar_melodia(p, melodia, 0, duty=0.5, vol=0.09, decaimiento=0.6, vibrato=0.01, liberacion=0.12)
    tocar_melodia(p, melodia, 0, forma="seno", vol=0.16, decaimiento=0.6, vibrato=0.01, liberacion=0.12)
    return p


def musica_jefe():
    p = Pista(150, 8)
    acordes = ["Dm", "Dm", "Bb", "A", "Dm", "Gm", "Bb", "A"]
    riff = (
        "D5:2 R:1 D5:1 F5:2 E5:2 D5:2 C#5:2 D5:4 "
        "A5:2 R:1 A5:1 G5:2 F5:2 E5:2 F5:2 E5:4 "
        "D5:2 F5:2 Bb5:4 A5:2 G5:2 F5:4 "
        "E5:2 C#5:2 A4:4 C#5:2 E5:2 G5:4 "
    )
    tocar_melodia(p, riff + riff, 0, duty=0.25, vol=0.2, decaimiento=1.2, vibrato=0.008)
    for c, nombre in enumerate(acordes):
        base = c * 16
        raiz = acorde(nombre, 2)[0]
        for k in range(16):
            p.nota(raiz + (12 if k % 4 == 2 else 0), base + k, 1, duty=0.5, vol=0.16, decaimiento=6,
                   liberacion=0.01)
        for paso in (0, 4, 8, 12):
            p.bombo(base + paso, vol=1.0)
        for paso in (4, 12):
            p.caja(base + paso, vol=0.5)
        for paso in range(16):
            p.charles(base + paso, vol=0.06 if paso % 2 else 0.1)
        tonos = acorde(nombre, 4)
        for paso in (0, 3, 6, 10):
            for n in tonos:
                p.nota(n, base + paso, 1, duty=0.125, vol=0.04, decaimiento=10)
    return p


def generar_musica():
    for nombre, fn in (("menu", musica_menu), ("juego", musica_juego), ("jefe", musica_jefe)):
        print("  musica:", nombre)
        pista = fn()
        tmp = ruta("assets", "audio", "musica", nombre + "_tmp.wav")
        guardar_wav(tmp, pista.buf, volumen=0.8)
        ogg = ruta("assets", "audio", "musica", nombre + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-ar", "44100", "-c:a", "libvorbis",
                        "-q:a", "5", ogg], check=True)
        os.remove(tmp)


# ============================================================ SPRITES

class Lienzo:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.p = [[(0, 0, 0, 0) for _ in range(w)] for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            if len(c) == 3:
                c = (c[0], c[1], c[2], 255)
            self.p[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[y][x]
        return (0, 0, 0, 0)

    def pegar(self, otro, ox, oy):
        for y in range(otro.h):
            for x in range(otro.w):
                c = otro.p[y][x]
                if c[3]:
                    self.set(ox + x, oy + y, c)

    def guardar(self, path):
        filas = b""
        for fila in self.p:
            filas += b"\x00" + b"".join(struct.pack("BBBB", *c) for c in fila)

        def chunk(tipo, datos):
            return (struct.pack(">I", len(datos)) + tipo + datos +
                    struct.pack(">I", zlib.crc32(tipo + datos) & 0xFFFFFFFF))

        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(filas, 9))
        png += chunk(b"IEND", b"")
        with open(path, "wb") as f:
            f.write(png)


def elipse(l, cx, cy, rx, ry, colores, y_max=None, sombreado=True):
    """colores = (oscuro, base, claro). Rellena con un sombreado simple de luz arriba a la izquierda."""
    oscuro, base, claro = colores
    for y in range(l.h):
        for x in range(l.w):
            nx = (x + 0.5 - cx) / rx
            ny = (y + 0.5 - cy) / ry
            if nx * nx + ny * ny <= 1.0 and (y_max is None or y <= y_max):
                c = base
                if sombreado:
                    if ny > 0.45 or (nx > 0.6 and ny > 0.0):
                        c = oscuro
                    elif nx < -0.15 and ny < -0.25:
                        c = claro
                l.set(x, y, c)


def triangulo(l, a, b, c, color):
    xs = [a[0], b[0], c[0]]
    ys = [a[1], b[1], c[1]]

    def lado(p, q, r):
        return (r[0] - p[0]) * (q[1] - p[1]) - (r[1] - p[1]) * (q[0] - p[0])

    for y in range(int(min(ys)), int(max(ys)) + 1):
        for x in range(int(min(xs)), int(max(xs)) + 1):
            pt = (x + 0.5, y + 0.5)
            w0, w1, w2 = lado(b, c, pt), lado(c, a, pt), lado(a, b, pt)
            if (w0 >= 0 and w1 >= 0 and w2 >= 0) or (w0 <= 0 and w1 <= 0 and w2 <= 0):
                l.set(x, y, color)


def contorno(l, color):
    llenos = {(x, y) for y in range(l.h) for x in range(l.w) if l.p[y][x][3]}
    for y in range(l.h):
        for x in range(l.w):
            if (x, y) in llenos:
                continue
            if any((x + dx, y + dy) in llenos for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                l.set(x, y, color)


def tira(cuadros):
    w, h = cuadros[0].w, cuadros[0].h
    hoja = Lienzo(w * len(cuadros), h)
    for i, c in enumerate(cuadros):
        hoja.pegar(c, i * w, 0)
    return hoja


def slime_cuadro(cx, cy, rx, ry, colores, contorno_color, ojo=(20, 24, 28), brillo=(240, 255, 240), tam=16,
                 enojado=False):
    l = Lienzo(tam, tam)
    elipse(l, cx, cy, rx, ry, colores, y_max=tam - 2)
    escala = tam / 16.0
    ex = 2.4 * escala
    ey = cy - ry * 0.15
    for lado in (-1, 1):
        x = int(cx + lado * ex)
        y = int(ey)
        for k in range(int(round(2 * escala))):
            l.set(x, y + k, ojo)
            if escala > 1:
                l.set(x + (1 if lado < 0 else -1), y + k, ojo)
        if enojado:
            # ceja inclinada hacia el centro
            for k in range(5):
                l.set(x + lado * (3 - k), y - 4 + k // 2, ojo)
    hx, hy = int(cx - rx * 0.55), int(cy - ry * 0.55)
    l.set(hx, hy, brillo)
    l.set(hx + 1, hy, brillo)
    l.set(hx, hy + 1, brillo)
    contorno(l, contorno_color)
    return l


def generar_slime():
    colores = ((52, 140, 64), (92, 196, 88), (160, 236, 130))
    params = [(8, 10.5, 6.0, 4.5), (8, 11.0, 6.7, 4.0), (8, 10.5, 6.0, 4.5), (8, 10.0, 5.3, 5.0)]
    cuadros = [slime_cuadro(cx, cy, rx, ry, colores, (22, 58, 32)) for cx, cy, rx, ry in params]
    tira(cuadros).guardar(ruta("assets", "enemigos", "slime.png"))
    return {"mover": ([0, 1, 2, 3], 7.0, True)}, 16, 16


def generar_rey_slime():
    colores = ((150, 40, 90), (206, 72, 130), (240, 140, 180))
    params = [(16, 20.5, 12.5, 9.0), (16, 21.5, 13.5, 8.0), (16, 20.5, 12.5, 9.0), (16, 19.5, 11.5, 10.0)]
    cuadros = []
    for cx, cy, rx, ry in params:
        l = slime_cuadro(cx, cy, rx, ry, colores, (60, 16, 40), tam=32, enojado=True)
        # corona dorada sobre la cabeza
        top = int(cy - ry) - 1
        oro, oro_osc, gema = (244, 200, 70), (170, 120, 30), (90, 200, 255)
        for x in range(10, 23):
            for y in range(top - 3, top + 1):
                l.set(x, y, oro if y < top else oro_osc)
        for px in (10, 16, 22):
            triangulo(l, (px - 2.5, top - 3), (px + 2.5, top - 3), (px, top - 8), oro)
        l.set(16, top - 2, gema)
        l.set(12, top - 2, (255, 80, 90))
        l.set(20, top - 2, (255, 80, 90))
        contorno(l, (60, 16, 40))
        cuadros.append(l)
    tira(cuadros).guardar(ruta("assets", "enemigos", "rey_slime.png"))
    return {"mover": ([0, 1, 2, 3], 6.0, True)}, 32, 32


def generar_murcielago():
    cuerpo = ((76, 40, 110), (110, 64, 150), (150, 100, 190))
    ala = (88, 50, 124)
    cuadros = []
    for dy in (-5, -1, 3, -1):
        l = Lienzo(16, 16)
        for s in (-1, 1):
            hombro = (8 + s * 2.5, 7.5)
            punta = (8 + s * 8.0, 7.0 + dy)
            abajo = (8 + s * 3.5, 10.5 + dy * 0.4)
            triangulo(l, hombro, punta, abajo, ala)
            triangulo(l, (8 + s * 5.0, 8.0 + dy * 0.6), punta, (8 + s * 6.5, 10.0 + dy * 0.7), ala)
        elipse(l, 8, 8.5, 3.2, 3.4, cuerpo)
        l.set(6, 4, cuerpo[1])
        l.set(6, 5, cuerpo[1])
        l.set(9, 4, cuerpo[1])
        l.set(9, 5, cuerpo[1])
        l.set(7, 8, (255, 70, 70))
        l.set(9, 8, (255, 70, 70))
        l.set(8, 10, (240, 240, 240))
        contorno(l, (34, 18, 44))
        cuadros.append(l)
    tira(cuadros).guardar(ruta("assets", "enemigos", "murcielago.png"))
    return {"volar": ([0, 1, 2, 3], 12.0, True)}, 16, 16


def hechicero_cuadro(bob, orbe_r, ojos):
    l = Lienzo(16, 16)
    tunica = ((84, 24, 52), (122, 38, 74), (170, 62, 100))
    oro = (230, 190, 80)
    # bastón
    for y in range(4, 16):
        l.set(13, y, (110, 74, 40))
    # túnica (trapecio)
    for y in range(6 + bob, 15):
        media = 2.5 + (y - 6 - bob) * 0.5
        for x in range(int(8 - media), int(8 + media) + 1):
            c = tunica[1]
            if x > 8 + media - 1.5:
                c = tunica[0]
            elif x < 8 - media + 1.5:
                c = tunica[2]
            l.set(x, y, c)
    for x in range(3, 14):
        if l.get(x, 14)[3]:
            l.set(x, 14, oro)
    for y in range(8 + bob, 14):
        l.set(8, y, oro)
    # capucha
    elipse(l, 8, 5.0 + bob, 3.8, 3.6, tunica)
    elipse(l, 8, 5.8 + bob, 2.2, 1.9, ((18, 10, 22), (18, 10, 22), (18, 10, 22)), sombreado=False)
    l.set(7, 6 + bob, ojos)
    l.set(9, 6 + bob, ojos)
    # mano
    l.set(12, 9 + bob, (230, 200, 170))
    contorno(l, (30, 10, 24))
    # orbe del bastón (sin contorno, brilla)
    for y in range(0, 6):
        for x in range(10, 16):
            dist = math.hypot(x + 0.5 - 13.5, y + 0.5 - 2.5)
            if dist <= orbe_r:
                l.set(x, y, (230, 255, 255) if dist < orbe_r * 0.5 else (90, 220, 255))
    return l


def generar_hechicero():
    cuadros = [hechicero_cuadro(b, 1.6, (120, 240, 255)) for b in (0, 0, 1, 1)]
    cuadros += [hechicero_cuadro(0, 2.4, (200, 255, 255)), hechicero_cuadro(0, 2.9, (255, 255, 255))]
    tira(cuadros).guardar(ruta("assets", "enemigos", "hechicero.png"))
    return {"quieto": ([0, 1, 2, 3], 5.0, True), "lanzar": ([4, 5], 8.0, True)}, 16, 16


def generar_efectos():
    # moneda girando
    cuadros = []
    for rx in (3.0, 2.0, 1.0, 2.0):
        l = Lienzo(8, 8)
        elipse(l, 4, 4, rx, 3.0, ((190, 140, 30), (250, 210, 70), (255, 245, 170)))
        contorno(l, (90, 60, 20))
        cuadros.append(l)
    tira(cuadros).guardar(ruta("assets", "efectos", "moneda.png"))
    # proyectil mágico (se tiñe con modulate)
    cuadros = []
    for r in (3.0, 2.5):
        l = Lienzo(8, 8)
        for y in range(8):
            for x in range(8):
                d = math.hypot(x + 0.5 - 4, y + 0.5 - 4)
                if d <= r:
                    l.set(x, y, (255, 255, 255) if d < r * 0.45 else (200, 230, 255))
                elif d <= r + 0.9:
                    l.set(x, y, (120, 160, 255, 140))
        cuadros.append(l)
    tira(cuadros).guardar(ruta("assets", "efectos", "proyectil.png"))
    # sombra
    l = Lienzo(16, 6)
    for y in range(6):
        for x in range(16):
            if ((x + 0.5 - 8) / 7.5) ** 2 + ((y + 0.5 - 3) / 2.6) ** 2 <= 1:
                l.set(x, y, (0, 0, 0, 90))
    l.guardar(ruta("assets", "efectos", "sombra.png"))
    # partícula cuadrada blanca (se tiñe en CPUParticles2D)
    l = Lienzo(2, 2)
    for y in range(2):
        for x in range(2):
            l.set(x, y, (255, 255, 255))
    l.guardar(ruta("assets", "efectos", "particula.png"))


def escribir_frames(nombre, animaciones, w, h):
    """Crea un SpriteFrames (.tres) a partir de la hoja horizontal."""
    lineas = ['[gd_resource type="SpriteFrames" format=3]', "",
              '[ext_resource type="Texture2D" path="res://assets/enemigos/%s.png" id="1_hoja"]' % nombre, ""]
    usados = sorted({i for frames, _, _ in animaciones.values() for i in frames})
    for i in usados:
        lineas += ['[sub_resource type="AtlasTexture" id="cuadro_%d"]' % i, 'atlas = ExtResource("1_hoja")',
                   "region = Rect2(%d, 0, %d, %d)" % (i * w, w, h), ""]
    anims = []
    for anim, (frames, velocidad, loop) in animaciones.items():
        cuadros = ", ".join('{\n"duration": 1.0,\n"texture": SubResource("cuadro_%d")\n}' % i for i in frames)
        anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": %.1f\n}'
                     % (cuadros, "true" if loop else "false", anim, velocidad))
    lineas += ["[resource]", "animations = [%s]" % ", ".join(anims), ""]
    with open(ruta("assets", "enemigos", nombre + "_frames.tres"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lineas))


def generar_sprites():
    for nombre, fn in (("slime", generar_slime), ("rey_slime", generar_rey_slime),
                       ("murcielago", generar_murcielago), ("hechicero", generar_hechicero)):
        anims, w, h = fn()
        escribir_frames(nombre, anims, w, h)
    generar_efectos()


if __name__ == "__main__":
    que = sys.argv[1:] or ["sprites", "sfx", "musica"]
    if "sprites" in que:
        print("sprites...")
        generar_sprites()
    if "sfx" in que:
        print("sfx...")
        generar_sfx()
    if "musica" in que:
        print("musica...")
        generar_musica()
    print("listo")
