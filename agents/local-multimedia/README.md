# Local multimedia

Created 2026-12-26. Updated 2026-12-26.

Speech to text, beat and silence detection for local audio and video, plus a skill that tells Claude and Codex how to use them. Everything runs on this PC. Made for Windows with an NVIDIA graphics card.

## Set up a new PC

Double-click `setup.cmd`. It asks for two folders, one for the toolkit (about 4 GB) and one for the `transcribe` command, then:

- installs PowerShell 7, FFmpeg and Python 3.12 if they are missing
- downloads [Whisper](https://github.com/ggml-org/whisper.cpp/releases) and its [model](https://huggingface.co/ggerganov/whisper.cpp/tree/main), and verifies both
- fills the toolkit folder into `SKILL.md` and `transcribe.cmd`, and gives the skill to Claude and Codex
- adds the folder of `transcribe` to PATH, so it works from any terminal

Open a new terminal afterwards, and start a new Claude or Codex session. After editing anything here, run it again: it finds both folders by itself. Replaced files are backed up in `~\.config\multimedia-backups`.

For video editing with code, the official [Remotion skills](https://www.remotion.dev/docs/agents/skills) are optional: `npx skills@latest add remotion-dev/skills -g -y -a codex claude-code`

## Transcribe

```powershell
transcribe interview.mp4
transcribe interview.mp4 -l es -o D:\Edits\interview-es
```

This writes `.txt`, `.srt` and `.json` files next to the video. Running it again reuses them, unless you add `--force`. The `.transcribe-cache.json` file is what makes that work.

It uses the first audio track. Check the timing before using it for edit points.

## Beats and silence

Run scripts with `audio-env\Scripts\python.exe` from the toolkit folder. Take the audio out of a video first: `ffmpeg -i clip.mkv -map 0:a:0 clip.wav`

```python
import librosa

y, sr = librosa.load("clip.wav", sr=None)
tempo, beats = librosa.beat.beat_track(y=y, sr=sr, units="time")
onsets = librosa.onset.onset_detect(y=y, sr=sr, units="time")
rms = librosa.feature.rms(y=y)[0]
not_silent = librosa.effects.split(y, top_db=35) / sr  # seconds, 35 dB below the loudest part
```

`check-audio.py` tests this on a generated click track. Setup runs it at the end.
