---
name: local-multimedia
description: Analyze or edit local audio and video on this Windows PC. Use for speech transcripts, captions, beats and onsets, silence, frames, media conversion, and planning programmatic edits.
---

Prefer `transcribe "D:\media\clip.mkv"` for routine local speech recognition, especially longer recordings. It uses multilingual Whisper Large-v3 Turbo with automatic language detection and writes TXT, timestamped SRT and timestamped JSON. Use `-l es` to specify Spanish, `-o "D:\work\clip"` for an output prefix or `--force` to regenerate. It processes the first audio stream. Extract another track with FFmpeg first if needed.

Use `{{TOOLKIT}}\audio-env\Scripts\python.exe` for Librosa beat times, onset times, RMS and silence. Use the original sample rate when exact timing matters. Convert a container's audio with FFmpeg before loading it into Librosa. See `{{TOOLKIT}}\README.md` for examples and how to validate the setup.

Use FFmpeg for extraction, trimming, remuxing, encoding and sampling frames. Inspect selected frames or use an available native multimodal tool when visual context, speaker attribution, tone or sound events matter. Treat transcripts and inferred musical timing as estimates and check alignment against the media.

Use Remotion for programmatic compositions with animated captions, graphics, transitions or beat-synchronized sequences. Consult the official Remotion skills if they are installed and keep npm packages local to each project.
