"""効果音を、ニャンドクの効果音（ElevenLabs で生成した音）から作る。

    python3 -I tools/make_sfx.py

元の音は tools/audio_src/ にある 4 つ（ニャンドク src/assets/sfx/ からの写し）:
    cross.wav     短い「コッ」。動かす・すべる・もどす・動けない
    cat.wav       柔らかい「ポン」。合体と出口
    conflict.wav  失敗の音。失敗と炎
    win.wav       クリアの音

音程は再生速度を変えるのと同じ方法（読み出す速さを変えて並べ直す）で上げ下げし、
音量をそろえて 44.1kHz・16bit・モノラルの WAV にする。音そのものは合成しない。
書き出し先: number_puzzle/assets/audio/sfx_*.wav（SoundService が読む名前）
"""

import os
import struct
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "audio_src")
OUT = os.path.join(HERE, "..", "number_puzzle", "assets", "audio")
SR = 44100

# 出力名: (元の音, 半音, 音量(dB, ピーク), 長さの上限(秒) or None)
PLAN = {
    "sfx_move": ("cross", 0, -3.0, None),
    "sfx_slide": ("cross", -4, -5.0, None),
    "sfx_undo": ("cross", -7, -5.0, None),
    "sfx_blocked": ("cross", -11, -7.0, None),
    "sfx_merge": ("cat", 0, -1.5, None),
    "sfx_merge_plus": ("cat", 2, -1.5, None),
    "sfx_merge_minus": ("cat", -2, -1.5, None),
    "sfx_merge_times": ("cat", 5, -1.5, None),
    "sfx_merge_div": ("cat", -5, -1.5, None),
    "sfx_exit": ("cat", 7, -1.5, None),
    "sfx_burn": ("conflict", 5, -4.0, 0.28),
    "sfx_fail": ("conflict", 0, -1.5, None),
    "sfx_win": ("win", 0, -1.0, None),
}


def read_mono(path):
    with wave.open(path) as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    assert width == 2, path
    vals = struct.unpack("<%dh" % (len(raw) // 2), raw)
    mono = [sum(vals[i * ch:(i + 1) * ch]) / ch / 32768 for i in range(n)]
    return mono, rate


def resample(x, src_rate, semis):
    """音程を semis 半音動かし、SR に並べ直す（速く読むほど高く短くなる）。"""
    step = src_rate / SR * (2 ** (semis / 12))
    out, pos = [], 0.0
    while pos < len(x) - 1:
        i = int(pos)
        f = pos - i
        out.append(x[i] * (1 - f) + x[i + 1] * f)
        pos += step
    return out


def finish(x, peak_db, max_sec):
    while x and abs(x[-1]) < 1e-4:
        x.pop()
    if max_sec is not None:
        x = x[: int(SR * max_sec)]
    fade = min(len(x), int(SR * 0.03))
    for k in range(fade):
        x[len(x) - fade + k] *= 1 - (k + 1) / fade
    peak = max((abs(v) for v in x), default=0) or 1
    g = 10 ** (peak_db / 20) / peak
    return [v * g for v in x]


def write(path, x):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", max(-32768, min(32767, round(v * 32767)))) for v in x))


def main():
    cache = {}
    for name, (src, semis, peak_db, max_sec) in PLAN.items():
        if src not in cache:
            cache[src] = read_mono(os.path.join(SRC, src + ".wav"))
        x, rate = cache[src]
        y = finish(resample(x, rate, semis), peak_db, max_sec)
        write(os.path.join(OUT, name + ".wav"), y)
        print(f"{name}.wav  <- {src} {semis:+d} 半音  {len(y) / SR:.2f} 秒")


if __name__ == "__main__":
    main()
