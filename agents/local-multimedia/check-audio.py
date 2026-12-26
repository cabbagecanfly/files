import librosa
import numpy as np
import soundfile as sf
from pathlib import Path
from tempfile import TemporaryDirectory


with TemporaryDirectory() as work:
    sample_rate = 22050
    times = np.arange(1, 11, 0.5)
    clicks = librosa.clicks(times=times, sr=sample_rate, length=12 * sample_rate)
    path = Path(work) / "clicks.wav"
    sf.write(path, clicks, sample_rate)
    audio, rate = librosa.load(path, sr=None)
    tempo, beats = librosa.beat.beat_track(y=audio, sr=rate, units="time")
    onsets = librosa.onset.onset_detect(y=audio, sr=rate, units="time")
    rms = librosa.feature.rms(y=audio)[0]
    sections = librosa.effects.split(audio, top_db=35) / rate
    bpm = float(np.asarray(tempo).item())
    assert 115 < bpm < 125 and len(beats) >= 16, (bpm, beats)
    assert len(onsets) >= 18 and abs(onsets[0] - 1) < 0.08, onsets
    assert rms[0] == 0 and rms[-1] == 0 and rms.max() > 0.01, rms
    assert sections[0, 0] > 0.9 and sections[-1, 1] < 11, sections
    print(f"Librosa {librosa.__version__}: {bpm:.2f} BPM, {len(beats)} beats, {len(onsets)} onsets, RMS and silence verified")
