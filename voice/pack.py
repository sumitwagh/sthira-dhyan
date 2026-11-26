import json, os, subprocess, soundfile as sf, numpy as np
items = json.load(open("phrases.json")); SR = 24000; GAP = np.zeros(int(SR*0.35), dtype=np.float32)
vm = {}; os.makedirs("../audio", exist_ok=True); sizes = 0
for voice in ["female","male"]:
    vm[voice] = {}; os.makedirs(f"../audio/{voice}", exist_ok=True)
    packs = {}
    for p in items: packs.setdefault(p["pack"], []).append(p)
    for pack, ps in packs.items():
        buf = [GAP]; pos = len(GAP)/SR
        for p in ps:
            w, sr = sf.read(f"wav-{voice}/{p['id']}.wav", dtype="float32"); assert sr == SR
            if w.ndim > 1: w = w.mean(axis=1)
            nz = np.where(np.abs(w) > 0.004)[0]
            if len(nz): w = w[max(0, nz[0]-int(.04*SR)): nz[-1]+int(.12*SR)]
            fade = min(len(w)//4, int(.015*SR)); w[:fade] *= np.linspace(0,1,fade); w[-fade:] *= np.linspace(1,0,fade)
            vm[voice][p["text"]] = [pack, round(pos, 3), round(len(w)/SR, 3)]
            buf += [w, GAP]; pos += (len(w)+len(GAP))/SR
        wav = f"/tmp/pack-{voice}-{pack}.wav"; sf.write(wav, np.concatenate(buf), SR)
        out = f"../audio/{voice}/{pack}.mp3"
        subprocess.run(["ffmpeg","-y","-loglevel","error","-i",wav,"-c:a","libmp3lame","-b:a","48k","-ac","1","-ar",str(SR),out], check=True); os.remove(wav)
        sizes += os.path.getsize(out)
open("../voice-map.js","w").write("const VOICE_MAP = " + json.dumps(vm, ensure_ascii=False, separators=(",",":")) + ";\n")
print("packs", len(packs), "total MB", round(sizes/1e6,1))
