import argparse
import hashlib
import json
import msvcrt
from pathlib import Path
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parent
MODEL = ROOT / "models" / "ggml-large-v3-turbo.bin"
WHISPER = ROOT / "whisper" / "Release" / "whisper-cli.exe"
FORMATS = ("txt", "srt", "json")


def signature(path):
    info = path.stat()
    return [str(path), info.st_size, info.st_mtime_ns]


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def transcribe(args):
    source = args.input.resolve(strict=True)
    if not source.is_file():
        raise ValueError("Input must be a media file.")
    prefix = args.output_prefix.resolve() if args.output_prefix else source
    outputs = {ext: prefix.with_name(f"{prefix.name}.{ext}") for ext in FORMATS}
    manifest = prefix.with_name(f"{prefix.name}.transcribe-cache.json")
    lock_path = prefix.with_name(f"{prefix.name}.transcribe.lock")
    for path in (*outputs.values(), manifest, lock_path):
        if path.resolve() == source or (path.exists() and path.samefile(source)):
            raise ValueError(f"Output overlaps the input: {path}")
        if path.is_symlink():
            raise ValueError(f"Choose an output prefix without symlinked outputs: {path}")
    prefix.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("a+b") as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError as exc:
            raise ValueError(f"Output prefix is in use: {prefix}") from exc
        receipt = {}
        try:
            receipt = json.loads(manifest.read_text(encoding="utf-8"))
        except (FileNotFoundError, ValueError):
            pass
        if not isinstance(receipt, dict) or not isinstance(receipt.get("recipe"), dict):
            receipt = {}
        previous_input = receipt.get("recipe", {}).get("input")
        previous_hashes = receipt.get("outputs")
        recipe = {
            "input": signature(source),
            "model": signature(MODEL),
            "whisper": signature(WHISPER),
            "language": args.language.lower(),
            "schema": 1,
        }
        if not args.force and receipt.get("recipe") == recipe and isinstance(previous_hashes, dict) and all(
            path.is_file() and digest(path) == previous_hashes.get(ext)
            for ext, path in outputs.items()
        ):
            print("Reusing existing transcript.")
        else:
            owns_prefix = isinstance(previous_input, list) and previous_input[:1] == [str(source)]
            if not args.force and not owns_prefix:
                if any(path.exists() for path in (*outputs.values(), manifest)):
                    raise ValueError("Output already exists. Choose a different prefix or use --force.")
            with tempfile.TemporaryDirectory(prefix=".transcribe-", dir=prefix.parent) as temp:
                work = Path(temp)
                subprocess.run(
                    ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error",
                     "-i", str(source), "-map", "0:a:0", "-vn", "-ac", "1",
                     "-ar", "16000", "-c:a", "pcm_s16le", "audio.wav"],
                    cwd=work, check=True,
                )
                subprocess.run(
                    [str(WHISPER), "-m", str(MODEL), "-f", "audio.wav",
                     "-l", recipe["language"], "-of", "result", "-otxt", "-osrt", "-oj"],
                    cwd=work, check=True,
                )
                data = json.loads((work / "result.json").read_text(encoding="utf-8"))
                if not isinstance(data.get("transcription"), list):
                    raise ValueError("Whisper returned invalid transcript JSON.")
                if signature(source) != recipe["input"]:
                    raise ValueError("Input changed during transcription. Retry when it is stable.")
                hashes = {ext: digest(work / f"result.{ext}") for ext in FORMATS}
                staged_manifest = work / "receipt.json"
                staged_manifest.write_text(
                    json.dumps({"recipe": recipe, "outputs": hashes}), encoding="utf-8"
                )
                for ext, path in outputs.items():
                    (work / f"result.{ext}").replace(path)
                staged_manifest.replace(manifest)
        for path in outputs.values():
            print(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Transcribe local media into TXT, SRT and JSON.")
    parser.add_argument("input", type=Path, help="Audio or video file supported by FFmpeg")
    parser.add_argument("-l", "--language", default="auto", help="auto (default) or a Whisper code such as en")
    parser.add_argument("-o", "--output-prefix", type=Path, help="Defaults to the full input filename")
    parser.add_argument("--force", action="store_true", help="Regenerate and replace outputs at this prefix")
    try:
        transcribe(parser.parse_args())
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(f"transcribe: {exc}")
