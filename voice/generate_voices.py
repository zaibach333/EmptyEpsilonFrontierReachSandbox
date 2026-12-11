"""Generate Frontier Reach voice clips with Piper TTS and a radio-comms filter.

Usage (from the project folder):
    python voice/generate_voices.py            # generate new/changed clips
    python voice/generate_voices.py --force    # regenerate everything
    python voice/generate_voices.py --only mw_ghost,pirate_toll_1   # just these ids
    python voice/generate_voices.py --dry      # no radio filter (for comparison)

Setup (once):
    python -m pip install piper-tts numpy scipy soundfile praat-parselmouth
    python -m piper.download_voices --download-dir voice/models <model names from lines.json>

Inputs:  voice/lines.json (script and casting), voice/models/*.onnx
Outputs: install/resources/audio/scenario/frontier/fr_<id>.ogg, install/scripts/frontier_voice_clips.lua (durations, groups and spoken text)
"""
import argparse
import hashlib
import io
import json
import os
import sys
import wave

import numpy as np
import soundfile as sf
from scipy import signal

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
MODELS = os.path.join(HERE, "models")
AUDIO = os.path.join(PROJECT, "install", "resources", "audio", "scenario", "frontier")
CACHE = os.path.join(HERE, ".voice_cache.json")
LUA_OUT = os.path.join(PROJECT, "install", "scripts", "frontier_voice_clips.lua")
FILTER_VERSION = "radio-v5-prosody"
import re


def load_voice(model_name, cache={}):
    from piper import PiperVoice
    if model_name not in cache:
        path = os.path.join(MODELS, model_name + ".onnx")
        if not os.path.exists(path):
            sys.exit(f"Missing voice model {path}. Run: python -m piper.download_voices --download-dir voice/models {model_name}")
        cache[model_name] = PiperVoice.load(path)
    return cache[model_name]


def model_defaults(model_name, cache={}):
    if model_name not in cache:
        path = os.path.join(MODELS, model_name + ".onnx.json")
        cache[model_name] = json.load(open(path, encoding="utf-8")).get("inference", {}) if os.path.exists(path) else {}
    return cache[model_name]


PROSODY_KEYS = ("range", "fall", "declination", "jitter", "vibrato", "breath", "tilt", "pause",
                "drive", "tremolo", "lowboost", "peak")


def apply_emotion(text, cfg, emo):
    """Merge an emotion preset into the voice config and adjust punctuation.

    Piper has no emotion input, so emotion is built from the cues speech research
    links to each feeling (pitch level, pitch RANGE, phrase-final contour, tempo,
    pauses, loudness, spectral tilt, breathiness, irregularity).

    Preset keys (all optional):
      speed       length_scale multiplier (<1 faster, >1 slower)
      noise       multiplier on the model's noise_scale (expressiveness)
      noise_w     multiplier on the model's noise_w (rhythm variation; keep near 1)
      pitch       semitones, mean pitch shift (Praat PSOLA: keeps tempo and timbre)
      range       pitch-range multiplier around the speaker's median (<1 flat, >1 lively)
      fall        semitones each sentence drops over its last half second (negative = rises)
      declination semitones each sentence drifts down from start to end
      jitter      random pitch irregularity, semitones (fear, fury)
      vibrato     voice tremor depth, semitones (fear, pleading, tears)
      breath      breathiness: aspiration noise mixed under the voice
      tilt        spectral tilt: negative = darker/softer, positive = brighter/tenser
      pause       extra silence between sentences, seconds
      drive       radio saturation (>1 = shouting into an overloaded mic)
      tremolo     amplitude wobble depth
      lowboost    close-mic low-mid boost (menace, whispers)
      peak        output level (0.6 quiet .. 0.84 loud)
      exclaim     turn sentence-ending periods into exclamation marks
      drawl       turn sentence breaks into trailing pauses
    """
    c = dict(cfg)
    # the voice's own pitch is a resample (it changes timbre and tempo, which is the point
    # for character voices): compensate its tempo. Emotion pitch goes through PSOLA.
    c["length_scale"] = cfg.get("length_scale", 1.0) * emo.get("speed", 1.0) * (2 ** (cfg.get("pitch", 0) / 12.0))
    inf = model_defaults(cfg["model"])
    c["noise_scale"] = round(inf.get("noise_scale", 0.667) * emo.get("noise", 1.0), 4)
    c["noise_w_scale"] = round(inf.get("noise_w", 0.8) * emo.get("noise_w", 1.0), 4)
    c["pitch"] = cfg.get("pitch", 0)
    c["emo_pitch"] = emo.get("pitch", 0)
    for k in PROSODY_KEYS:
        if k in emo:
            c[k] = emo[k]
    if emo.get("exclaim"):
        text = re.sub(r"(?<![.!?])\.(?=\s|$)", "!", text)
    if emo.get("drawl"):
        text = re.sub(r"(?<![.!?])\.\s+(?=\S)", "... ", text)
    return text, c


#	Words espeak would spell out or mispronounce, replaced by raw phonemes ([[ ]] blocks)
#	in the spoken text only: the screen still shows the script's words.
SPOKEN_FIXES = [
    # "Hm"/"Hmm"/"Hmmm": a closed-mouth hum, not the letters "aitch em"
    (re.compile(r"\b[Hh]m+\b[.!?]?"), "[[ ʰmmmmmmmmmmmm. ]]"),
]


def spoken(text):
    for pattern, repl in SPOKEN_FIXES:
        text = pattern.sub(repl, text)
    return text


def synthesize(text, cfg):
    """One array per sentence, so contours and pauses can be shaped per sentence."""
    from piper import SynthesisConfig
    voice = load_voice(cfg["model"])
    syn = SynthesisConfig(speaker_id=cfg.get("speaker"), length_scale=cfg.get("length_scale", 1.0),
                          noise_scale=cfg.get("noise_scale"), noise_w_scale=cfg.get("noise_w_scale"))
    chunks, rate = [], 22050
    for ch in voice.synthesize(text, syn_config=syn):
        rate = ch.sample_rate
        chunks.append(np.asarray(ch.audio_float_array, dtype=np.float32).reshape(-1))
    return chunks, rate


def shape_pitch(x, rate, cfg, rng):
    """Reshape one sentence's pitch contour with Praat (PSOLA), keeping timing and timbre."""
    shift = cfg.get("emo_pitch", 0)
    rng_mult = cfg.get("range", 1.0)
    fall = cfg.get("fall", 0)
    decl = cfg.get("declination", 0)
    jit = cfg.get("jitter", 0)
    vib = cfg.get("vibrato", 0)
    if not (shift or rng_mult != 1.0 or fall or decl or jit or vib) or len(x) < rate * 0.15:
        return x
    import parselmouth
    from parselmouth.praat import call
    snd = parselmouth.Sound(x.astype(np.float64), sampling_frequency=rate)
    manip = call(snd, "To Manipulation", 0.01, 60, 500)
    tier = call(manip, "Extract pitch tier")
    n = int(call(tier, "Get number of points"))
    if n < 3:
        return x
    ts = np.array([call(tier, "Get time from index", i) for i in range(1, n + 1)])
    hz = np.array([call(tier, "Get value at index", i) for i in range(1, n + 1)])
    st = 12 * np.log2(np.maximum(hz, 1.0))
    med = np.median(st)
    t0, t1 = ts[0], ts[-1]
    span = max(t1 - t0, 1e-3)
    new = med + shift + (st - med) * rng_mult
    new -= decl * (ts - t0) / span
    if fall:
        tail = min(0.7, span * 0.6)
        u = np.clip((ts - (t1 - tail)) / tail, 0, 1)
        new -= fall * np.sqrt(u)
    if jit:
        j = rng.normal(0, jit, n)
        new += np.convolve(j, np.ones(3) / 3, mode="same") * 1.7
    if vib:
        rate_hz = 5.2 + rng.random() * 1.2
        new += vib * np.sin(2 * np.pi * rate_hz * ts + rng.random() * 6)
    out_tier = call("Create PitchTier", "shaped", snd.xmin, snd.xmax)
    for t, s in zip(ts, new):
        call(out_tier, "Add point", float(t), float(2 ** (s / 12)))
    call([out_tier, manip], "Replace pitch tier")
    y = call(manip, "Get resynthesis (overlap-add)").values[0]
    y = np.asarray(y, dtype=np.float32)
    if len(y) >= len(x):
        return y[:len(x)]
    return np.concatenate([y, np.zeros(len(x) - len(y), dtype=np.float32)])


def voice_quality(x, rate, cfg, rng):
    """Breathiness, then spectral tilt (dark/soft vs bright/tense) over voice and breath alike."""
    br = cfg.get("breath", 0)
    if br:
        env = signal.sosfilt(signal.butter(2, 25, btype="lowpass", fs=rate, output="sos"), np.abs(x))
        noise = signal.sosfilt(signal.butter(2, [900, 4000], btype="bandpass", fs=rate, output="sos"),
                               rng.normal(0, 1, len(x)))
        noise /= (np.sqrt(np.mean(noise ** 2)) or 1.0)
        x = x * (1 - 0.3 * br) + br * 0.6 * env * noise
    tilt = cfg.get("tilt", 0)
    if tilt:
        hi = signal.sosfilt(signal.butter(2, 1800, btype="highpass", fs=rate, output="sos"), x)
        x = x + tilt * hi
    return x.astype(np.float32)


def perform(chunks, rate, cfg, rng):
    """Shape each sentence, then join them with the emotion's pauses."""
    gap = np.zeros(int(max(0.0, cfg.get("pause", 0)) * rate), dtype=np.float32)
    parts = []
    for i, ch in enumerate(chunks):
        if i:
            parts.append(gap)
        parts.append(shape_pitch(ch, rate, cfg, rng))
    x = np.concatenate(parts) if parts else np.zeros(1, dtype=np.float32)
    return voice_quality(x, rate, cfg, rng)


def pitch_shift(x, semitones):
    """Lower/raise pitch by resampling (also changes speed slightly, which suits the effect)."""
    if not semitones:
        return x
    factor = 2 ** (-semitones / 12.0)	# >1 = longer/lower
    up, down = int(round(factor * 100)), 100
    return signal.resample_poly(x, up, down).astype(np.float32)


def color(x, rate, cfg, rng):
    """Emotion colouring before the radio: close-mic boost and fear tremolo."""
    lb = cfg.get("lowboost", 0)
    if lb:
        band = signal.sosfilt(signal.butter(2, [220, 650], btype="bandpass", fs=rate, output="sos"), x)
        x = x + lb * band
    tr = cfg.get("tremolo", 0)
    if tr:
        t = np.arange(len(x)) / rate
        f = 6.5 + 1.5 * np.sin(2 * np.pi * 0.4 * t + rng.random() * 6)	# wavering 5-8 Hz
        phase = 2 * np.pi * np.cumsum(f) / rate
        x = x * (1 + tr * np.sin(phase))
    return x.astype(np.float32)


def radio_filter(x, rate, rng, drive=1.0):
    # band-limit like a radio channel
    sos = signal.butter(4, [300, 3400], btype="bandpass", fs=rate, output="sos")
    y = signal.sosfilt(sos, x)
    # gentle saturation
    y = y / (np.max(np.abs(y)) or 1.0)
    k = 2.2 * drive
    y = np.tanh(k * y) / np.tanh(k)
    # static bed with a little crackle
    noise = rng.normal(0, 1, len(y))
    noise = signal.sosfilt(signal.butter(2, [800, 5000], btype="bandpass", fs=rate, output="sos"), noise)
    crackle = (rng.random(len(y)) > 0.9985) * rng.normal(0, 3, len(y))
    y = y + 0.012 * noise + 0.02 * crackle
    # squelch bursts at start and end
    sq_len = int(0.07 * rate)
    sq = rng.normal(0, 1, sq_len) * np.linspace(1, 0, sq_len) * 0.25
    sq = signal.sosfilt(sos, sq)
    click = np.zeros(int(0.01 * rate))
    click[0] = 0.6
    pad = np.zeros(int(0.05 * rate))
    return np.concatenate([click, sq, pad, y, pad, sq[::-1] * 0.7, click])


def normalize(x, peak=0.78):
    m = np.max(np.abs(x)) or 1.0
    return (x / m * peak).astype(np.float32)


def line_hash(text, cfg, dry):
    blob = json.dumps({"t": text, "c": cfg, "f": FILTER_VERSION, "d": dry}, sort_keys=True)
    return hashlib.sha1(blob.encode()).hexdigest()


def write_lua(lines, durations):
    groups = {}
    for line in lines:
        if line.get("group"):
            groups.setdefault(line["group"], []).append(line["id"])
    out = [
        "--\tFrontier Reach - voice clip table (GENERATED by voice/generate_voices.py; do not edit by hand)",
        "--\tDurations in seconds. Clips live in resources/audio/scenario/frontier/fr_<id>.ogg",
        "FR = FR or {}",
        "FR.VOICE_CLIPS = {",
    ]
    for line in lines:
        if line["id"] in durations:
            out.append('\t["%s"] = %.2f,' % (line["id"], durations[line["id"]]))
    out.append("}")
    out.append("FR.VOICE_GROUPS = {")
    for g in sorted(groups):
        ids = ", ".join('"%s"' % i for i in groups[g] if i in durations)
        out.append('\t["%s"] = {%s},' % (g, ids))
    out.append("}")
    # the exact spoken words, so the screen can show what's heard (FR.say)
    out.append("FR.VOICE_TEXT = {")
    for line in lines:
        if line["id"] in durations:
            out.append('	["%s"] = %s,' % (line["id"], json.dumps(line["text"], ensure_ascii=False)))
    out.append("}")
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--dry", action="store_true", help="skip the radio filter")
    ap.add_argument("--only", default="", help="comma-separated ids to (re)generate")
    args = ap.parse_args()

    script = json.load(open(os.path.join(HERE, "lines.json"), encoding="utf-8"))
    voices, lines = script["voices"], script["lines"]
    emotions = script.get("emotions", {})
    unknown = sorted({l["emotion"] for l in lines if l.get("emotion") and l["emotion"] not in emotions})
    if unknown:
        sys.exit(f"Unknown emotions in lines.json: {unknown}")
    ids = [l["id"] for l in lines]
    dupes = {i for i in ids if ids.count(i) > 1}
    if dupes:
        sys.exit(f"Duplicate ids in lines.json: {sorted(dupes)}")
    os.makedirs(AUDIO, exist_ok=True)
    cache = json.load(open(CACHE)) if os.path.exists(CACHE) else {}
    only = set(filter(None, args.only.split(",")))
    durations = {}
    made = 0
    for line in lines:
        text, cfg = apply_emotion(line["text"], voices[line["voice"]], emotions.get(line.get("emotion", "neutral"), {}))
        text = spoken(text)
        path = os.path.join(AUDIO, "fr_%s.ogg" % line["id"])
        h = line_hash(text, cfg, args.dry)
        wanted = args.force or (only and line["id"] in only) or (not only and cache.get(line["id"], {}).get("hash") != h)
        if not wanted and os.path.exists(path):
            durations[line["id"]] = cache[line["id"]]["dur"]
            continue
        chunks, rate = synthesize(text, cfg)
        rng = np.random.default_rng(int(h[:8], 16))
        x = perform(chunks, rate, cfg, rng)
        x = pitch_shift(x, cfg.get("pitch", 0))
        x = color(x, rate, cfg, rng)
        if not args.dry:
            x = radio_filter(x, rate, rng, cfg.get("drive", 1.0))
        x = normalize(x, cfg.get("peak", 0.76))
        sf.write(path, x, rate, format="OGG", subtype="VORBIS")
        # heavily driven (shouted) clips can overshoot after Vorbis encoding: pull them back
        for _ in range(3):
            peak = float(np.max(np.abs(sf.read(path, dtype="float32")[0])))
            if peak <= 0.97:
                break
            x = (x * 0.95 / peak).astype(np.float32)
            sf.write(path, x, rate, format="OGG", subtype="VORBIS")
        dur = len(x) / rate
        durations[line["id"]] = dur
        cache[line["id"]] = {"hash": h, "dur": round(dur, 3)}
        made += 1
        print(f"  {line['id']:24s} {dur:5.2f}s  [{line['voice']}/{line.get('emotion', 'neutral')}] {text[:56]}")
    # drop clips no longer in the script
    for name in os.listdir(AUDIO):
        cid = name[3:-4] if name.startswith("fr_") and name.endswith(".ogg") else None
        if cid and cid not in ids:
            os.remove(os.path.join(AUDIO, name))
            cache.pop(cid, None)
            print(f"  removed stale clip {name}")
    json.dump(cache, open(CACHE, "w"), indent=1)
    write_lua(lines, durations)
    total = sum(os.path.getsize(os.path.join(AUDIO, n)) for n in os.listdir(AUDIO))
    print(f"Generated {made} clip(s); {len(durations)} total, {total / 1e6:.1f} MB. Wrote {os.path.relpath(LUA_OUT, PROJECT)}")


if __name__ == "__main__":
    main()
