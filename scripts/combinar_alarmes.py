"""Generate the combined sound from the checked-in PCM WAV resources."""
import struct
import sys
import wave
from pathlib import Path

directory = Path(sys.argv[1])
with wave.open(str(directory / "miau_alerta.wav"), "rb") as meow:
    if (meow.getnchannels(), meow.getsampwidth(), meow.getframerate()) != (1, 2, 22050):
        raise ValueError("miau_alerta.wav must be mono PCM16 at 22050 Hz")
    samples = meow.readframes(meow.getnframes())
with wave.open(str(directory / "miau_alarme.wav"), "rb") as alarm:
    if (alarm.getnchannels(), alarm.getsampwidth(), alarm.getframerate()) != (2, 2, 44100):
        raise ValueError("miau_alarme.wav must be stereo PCM16 at 44100 Hz")
    alarm_frames = alarm.readframes(alarm.getnframes())
destination = Path(sys.argv[2]) if len(sys.argv) > 2 else directory / "miau_alarme_com_miau.wav"
with wave.open(str(destination), "wb") as output:
    output.setparams((2, 2, 44100, 0, "NONE", "not compressed"))
    output.writeframes(b"".join(struct.pack("<hhhh", s, s, s, s)
                                 for (s,) in struct.iter_unpack("<h", samples)))
    output.writeframes(alarm_frames)
