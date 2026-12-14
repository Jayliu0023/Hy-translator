#!/usr/bin/python3
"""Install the local US English voice from verified upstream files on Apple Silicon."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import tempfile

ASSETS = {
    "kokoro.tar.bz2": (
        "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2",
        "72c347230107ef8a31098ec4d468a605244beef5f1ed00db97efa13518800653"),
    "runtime.tar.bz2": (
        "https://github.com/k2-fsa/sherpa-onnx/releases/download/v1.13.8/sherpa-onnx-v1.13.8-osx-arm64-shared-lib.tar.bz2",
        "ae77050cdae565496059d96f5ab33d77b397a0864282a4e4a26e3b3b3effb948"),
    "c-api.h": (
        "https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/v1.13.8/sherpa-onnx/c-api/c-api.h",
        "2a1b95084be8fd1deb3228fcad2fd3f7f0258b64582f7402281ec174c7b7f4ce"),
}
DEST = Path.home() / ".local/share/hy-translator-tts/kokoro-v1"
SOURCE = Path(__file__).resolve().parent / "runtime/english-voice.c"


def install(cache):
    if DEST.exists():
        raise SystemExit(f"Already installed at {DEST}")
    DEST.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DEST.parent) as temp:
        stage = Path(temp)
        for name, (url, digest) in ASSETS.items():
            file = (cache or stage) / name
            if cache is None:
                subprocess.run(["/usr/bin/curl", "--fail", "--location", "--proto", "=https",
                                "--show-error", "--output", str(file), url], check=True)
            if hashlib.sha256(file.read_bytes()).hexdigest() != digest:
                raise ValueError("SHA-256 mismatch for " + name)
            if name.endswith(".bz2"):
                subprocess.run(["/usr/bin/tar", "-xjf", str(file), "-C", str(stage)], check=True)
        package = stage / "voice"
        package.mkdir()
        model = stage / "kokoro-int8-multi-lang-v1_0"
        for name in ["model.int8.onnx", "voices.bin", "espeak-ng-data", "tokens.txt", "LICENSE"]:
            (model / name).rename(package / name)
        lib = package / "lib"
        lib.mkdir()
        for name in ["libsherpa-onnx-c-api.dylib", "libonnxruntime.dylib"]:
            (stage / "sherpa-onnx-v1.13.8-osx-arm64-shared-lib/lib" / name).rename(lib / name)
        subprocess.run(["/usr/bin/clang", "-O2", "-arch", "arm64", "-I", str(cache or stage),
                        str(SOURCE), "-L", str(lib), "-lsherpa-onnx-c-api",
                        "-Wl,-rpath,@executable_path/lib", "-o", str(package / "speak")], check=True)
        sample = subprocess.run([str(package / "speak")], cwd=package, input=b"Hello.\n",
                                stdout=subprocess.PIPE, check=True, timeout=45).stdout
        if sample[4:8] != b"RIFF" or len(sample) < 1000 or int.from_bytes(sample[:4], "little") != len(sample)-4:
            raise ValueError("Voice self-test failed")
        package.rename(DEST)
    print("Installed Kokoro af_heart at", DEST)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--offline", type=Path, help="Directory with kokoro.tar.bz2, runtime.tar.bz2 and c-api.h")
    install(parser.parse_args().offline)
