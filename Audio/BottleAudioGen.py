"""
Builds Bottle Drink Loop.wav from a CC0 field recording.

Source: BigSoundBank "Beer service #2" (s1933), CC0 / public domain, no account
and no attribution required. https://bigsoundbank.com/beer-service-2-s1933.html
The original is 21.6 s: a bottle poured into a glass, then the head settling. Only
the pour glugs are used (1.18 s to 3.00 s); after about 3.1 s it flattens into a
steady fizz with no glug character, which loops as a hiss rather than as drinking.

Seamless loop: the tail is crossfaded onto the head, so the head already contains
what naturally followed the last sample and the wrap is inaudible. The loop length
is picked by correlation over a search window rather than fixed, because a glug
period that does not divide the loop evenly is what makes a pour loop audibly tick.

Run: python BottleAudioGen.py
Developed by Cyrie.
"""
import io, os, urllib.request, wave
import numpy as np

SRC_URL = "https://bigsoundbank.com/UPLOAD/bwf-en/1933.wav"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Bottle Drink Loop.wav")
REGION = (1.18, 3.00)      # the glugging part of the pour
FADE = 0.12                # crossfade seconds
PEAK = 0.89                # leave headroom, VRChat applies its own gain


def load24(data):
    w = wave.open(io.BytesIO(data), "rb")
    sr, nf = w.getframerate(), w.getnframes()
    raw = w.readframes(nf)
    w.close()
    a = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3).astype(np.int32)
    x = a[:, 0] | (a[:, 1] << 8) | (a[:, 2] << 16)
    x = np.where(x & 0x800000, x - 0x1000000, x).astype(np.float64) / 8388608.0
    return x, sr


def main():
    req = urllib.request.Request(SRC_URL, headers={"User-Agent": "Mozilla/5.0"})
    x, sr = load24(urllib.request.urlopen(req, timeout=60).read())

    a = int(REGION[0] * sr)
    L = int(FADE * sr)
    lo, hi = int(1.5 * sr), int(REGION[1] * sr) - a - L

    # loop length that makes the crossfaded seam match best
    head = x[a:a + L]
    hn = np.linalg.norm(head) + 1e-9
    best, bestScore = lo, -2.0
    for N in range(lo, hi, 64):
        tail = x[a + N:a + N + L]
        score = float(np.dot(head, tail) / (hn * (np.linalg.norm(tail) + 1e-9)))
        if score > bestScore:
            bestScore, best = score, N
    N = best

    S = x[a:a + N + L].copy()
    out = S[:N].copy()
    t = np.linspace(0.0, 1.0, L, endpoint=False)
    fin, fout = np.sin(t * np.pi / 2) ** 2, np.cos(t * np.pi / 2) ** 2
    out[:L] = S[:L] * fin + S[N:N + L] * fout

    # drop handling rumble; a bottle has nothing to say below 90 Hz
    sp = np.fft.rfft(out)
    f = np.fft.rfftfreq(len(out), 1.0 / sr)
    sp *= np.clip((f / 90.0) ** 2, 0.0, 1.0)
    out = np.fft.irfft(sp, len(out))

    out *= PEAK / max(np.abs(out).max(), 1e-9)
    pcm = np.clip(np.round(out * 32767.0), -32768, 32767).astype("<i2")

    w = wave.open(OUT, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(sr)
    w.writeframes(pcm.tobytes())
    w.close()
    print("wrote %s  %.3fs  %d Hz mono 16-bit  seam corr %.3f"
          % (os.path.basename(OUT), N / sr, sr, bestScore))


if __name__ == "__main__":
    main()
