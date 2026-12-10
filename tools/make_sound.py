"""Synthesize the mail alert chime: RadioMast/42/media/sound/RadioMastAlert.wav

A short rising two-tone pager chime with a soft decay, 22.05 kHz mono 16-bit.
Run from the project root:  python tools/make_sound.py
"""
import math, os, struct, wave

RATE = 22050
TONES = [(880.0, 0.16), (1318.5, 0.30)]      # A5 then E6, seconds each
GAP = 0.03


def tone(freq, dur):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, i / (RATE * 0.008)) * math.exp(-5.0 * t / dur)   # quick attack, decay
        s = math.sin(2 * math.pi * freq * t) + 0.35 * math.sin(2 * math.pi * freq * 2 * t)
        out.append(0.55 * env * s / 1.35)
    return out


samples = []
for f, d in TONES:
    samples += tone(f, d) + [0.0] * int(RATE * GAP)

root = os.path.join(os.path.dirname(__file__), "..", "RadioMast", "42", "media", "sound")
os.makedirs(root, exist_ok=True)
path = os.path.join(root, "RadioMastAlert.wav")
with wave.open(path, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))
print("wrote", path, "%.2f s" % (len(samples) / RATE))
