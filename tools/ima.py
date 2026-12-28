"""Turn the sound of a Godot AudioStreamWAV into mono, resample it and encode it as Godot's IMA ADPCM."""
import math
import numpy as np
STEPS = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
         337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358,
         5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
# For each step size: the step, a half, a quarter and an eighth of it, and the next step size for each of the 8 codes.
TABLE = [(s, s >> 1, s >> 2, s >> 3, [max(0, min(88, i + n)) for n in (-1, -1, -1, -1, 2, 4, 6, 8)]) for i, s in enumerate(STEPS)]

def resample(x, rate, new_rate, count):
    """count samples of x at new_rate, through a windowed sinc filter. Works in blocks, so that a long track needs little memory."""
    step = rate / new_rate
    if step == 1: return np.concatenate([x[:count], np.zeros(max(0, count - len(x)))])
    cut = 1 / step * 0.95 if step > 1 else 1.0; half = math.ceil(16 * max(step, 1)); out = np.empty(count)
    x = np.concatenate([np.zeros(half), x, np.zeros(max(0, math.floor((count - 1) * step) + half + 1 - len(x)))])
    whole = step == int(step)  # then every sample has the same weights
    for a in range(0, count, 1 << 14):
        at = np.arange(a, min(a + (1 << 14), count)); p = at * step; q = np.floor(p).astype(np.int64); y = np.zeros(len(at)); total = 0.0
        for j in range(1 - half, half + 1):
            d = (p - (q + j))[:1 if whole else None]; r = np.pi * d * cut; r[np.abs(r) < 1e-9] = 1e-9  # sin(r) / r is 1 there
            weight = np.sin(r) / r * (0.5 + 0.5 * np.cos(np.pi * d / half)); total = total + weight; y += x[q + j + half] * weight
        out[a:a + len(at)] = y / total
    return out

def encode(pcm):
    """List of 16-bit samples -> 4 bits each, after an empty header."""
    out = bytearray(4); index = last = low = 0; odd = False
    for s in pcm + [0] * (len(pcm) & 1):
        step, half, quarter, change, after = TABLE[index]; d = s - last; code = 0
        if d < 0: d = -d; sign = 8
        else: sign = 0
        if d >= step: code = 4; d -= step; change += step
        if d >= half: code |= 2; d -= half; change += half
        if d >= quarter: code |= 1; change += quarter
        index = after[code]
        if sign:
            last -= change
            if last < -32768: last = -32768
        else:
            last += change
            if last > 32767: last = 32767
        if odd: out.append(low | (code | sign) << 4); odd = False
        else: low = code | sign; odd = True
    return bytes(out)

def convert(data, wide, channels, rate, new_rate, count):
    """data: signed 8-bit samples, or 16-bit ones when wide."""
    x = np.frombuffer(data, "<i2" if wide else "i1", len(data) // (2 if wide else 1) // channels * channels).astype(np.float64) * (1 if wide else 256)
    y = resample(x.reshape(-1, channels).sum(1) / channels, rate, new_rate, count)
    return encode(np.clip(np.rint(y), -32768, 32767).astype(int).tolist())
