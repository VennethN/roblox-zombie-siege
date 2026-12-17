#!/usr/bin/env python3
"""The game's audio is now made with LMMS; this runs audio/build_lmms.py (see audio/README.md).

    python3 audio/build_audio.py   # same as python3 audio/build_lmms.py

Kept so older instructions that name this script still work. The numpy synthesiser that used to live
here, and the Music/Ambience_Night/SFX files it wrote, have been replaced.
"""

import runpy
import sys
from pathlib import Path

if __name__ == "__main__":
    script = Path(__file__).with_name("build_lmms.py")
    sys.argv[0] = str(script)
    runpy.run_path(str(script), run_name="__main__")
