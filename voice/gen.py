import sys, json, os, re, subprocess, torch, numpy as np, soundfile as sf
torch.set_num_threads(1)
from synth import load
speaker = sys.argv[1]; out = f"wav-{speaker}"; os.makedirs(out, exist_ok=True)
syn = load(); sr = syn.output_sample_rate
FX = "atempo=0.93,highpass=f=70,lowpass=f=9500,aecho=0.85:0.6:35|60:0.10|0.06,loudnorm=I=-20:TP=-2:LRA=7"
items = json.load(open("phrases.json"))
for i, p in enumerate(items):
    dst = f"{out}/{p['id']}.wav"
    if os.path.exists(dst): continue
    parts = [s.strip() for s in re.split(r'(?<=[.?!।])\s+', p['text']) if s.strip()]
    chunks = []
    for s in parts:
        w = np.array(syn.tts(s, speaker_name=speaker), dtype=np.float32)
        chunks += [w, np.zeros(int(sr*0.55), dtype=np.float32)]
    raw = dst + ".raw.wav"; sf.write(raw, np.concatenate(chunks[:-1]), sr)
    subprocess.run(["ffmpeg","-y","-loglevel","error","-i",raw,"-af",FX,"-ar","24000","-ac","1",dst], check=True); os.remove(raw)
    print(i+1, "/", len(items), flush=True)
print("DONE", flush=True)
