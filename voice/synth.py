import sys, json, os, hashlib, subprocess
from TTS.utils.synthesizer import Synthesizer
M = "/home/claude/tts/mr/mr"
def load():
    return Synthesizer(tts_checkpoint=f"{M}/fastpitch/best_model.pth", tts_config_path=f"{M}/fastpitch/config.json",
        vocoder_checkpoint=f"{M}/hifigan/best_model.pth", vocoder_config=f"{M}/hifigan/config.json", use_cuda=False)
FX = "atempo=0.93,highpass=f=70,lowpass=f=9000,aecho=0.85:0.6:35|60:0.10|0.06,loudnorm=I=-20:TP=-2:LRA=7"
def render(syn, text, speaker, out_wav):
    wav = syn.tts(text, speaker_name=speaker)
    raw = out_wav + ".raw.wav"; syn.save_wav(wav, raw)
    subprocess.run(["ffmpeg","-y","-loglevel","error","-i",raw,"-af",FX,"-ar","24000","-ac","1",out_wav], check=True); os.remove(raw)
if __name__ == "__main__":
    job = json.load(open(sys.argv[1])); syn = load()
    for it in job:
        if not os.path.exists(it["out"]): render(syn, it["text"], it["speaker"], it["out"]); print("ok", it["out"], flush=True)
