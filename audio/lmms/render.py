"""Render LMMS projects headless and read the result.

    QT_QPA_PLATFORM=offscreen lmms --allowroot render project.mmp -f wav -a -o out.wav

LMMS mixes on several threads and its noise generators share one random number generator, so two
renders of the same project differ in their noise. While rendering, a tiny preloaded library
(onethread.c, compiled on first use) makes LMMS see one CPU, so it mixes on one thread and every
render is bit-identical. Without a C compiler the build still works, only not bit-identically.
"""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
CACHE = HERE.parent / ".cache"
SR = 44100


def lmms_binary() -> str:
    path = shutil.which("lmms")
    if not path:
        raise SystemExit("LMMS is required (lmms 1.2.x on PATH)")
    return path


def lmms_version() -> str:
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen")
    out = subprocess.run([lmms_binary(), "--allowroot", "--version"], capture_output=True, text=True, env=env)
    return (out.stdout.strip().splitlines() or ["unknown"])[0]


def shim() -> str | None:
    """Path of the compiled one-thread shim, or None when no C compiler is available."""
    source = HERE / "onethread.c"
    digest = hashlib.sha1(source.read_bytes()).hexdigest()[:10]
    lib = CACHE / f"libonethread-{digest}.so"
    if lib.exists():
        return str(lib)
    compiler = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")
    if not compiler:
        return None
    CACHE.mkdir(parents=True, exist_ok=True)
    subprocess.run([compiler, "-shared", "-fPIC", "-O2", "-o", str(lib), str(source)], check=True)
    return str(lib)


def render(project: Path, wav: Path, oversampling: int = 2, timeout: float = 1800) -> Path:
    """Renders an .mmp to a 32-bit float stereo WAV at 44.1 kHz."""
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen")
    lib = shim()
    if lib:
        env["LD_PRELOAD"] = lib
    wav.parent.mkdir(parents=True, exist_ok=True)
    if wav.exists():
        wav.unlink()
    cmd = [lmms_binary(), "--allowroot", "render", str(project), "-f", "wav", "-a", "-s", str(SR),
           "-x", str(oversampling), "-i", "sincmedium", "-o", str(wav)]
    result = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=timeout)
    if not wav.exists():
        raise RuntimeError(f"LMMS did not render {project.name}:\n{result.stdout[-2000:]}\n{result.stderr[-2000:]}")
    return wav


def read(wav: Path) -> np.ndarray:
    """channels x samples float64."""
    data, rate = sf.read(wav, always_2d=True, dtype="float64")
    if rate != SR:
        raise RuntimeError(f"{wav} is {rate} Hz")
    return data.T
