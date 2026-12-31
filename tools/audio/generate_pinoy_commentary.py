#!/usr/bin/env python3
"""Generate Filipino-accented Pinoy streetball commentary MP3s using edge-tts.

Usage:
    pip install edge-tts
    python tools/audio/generate_pinoy_commentary.py
    python tools/audio/generate_pinoy_commentary.py --voice fil-PH-BlessicaNeural
"""

import argparse
import asyncio
import os
import sys
from pathlib import Path

LINES = [
    # (filename, spoken_text, rate, pitch)
    ("make_bang.mp3", "Bang!", "+14%", "+6Hz"),
    ("make_pusa.mp3", "Pusa!", "+10%", "+5Hz"),
    ("make_ilista.mp3", "Ilista mo na!", "+12%", "+4Hz"),
    ("brick_patay.mp3", "Patay ka diyan!", "+6%", "-4Hz"),
    ("brick_putragis.mp3", "Putragis!", "+8%", "-5Hz"),
    ("brick_sakit.mp3", "Sakit sa mata!", "+4%", "-6Hz"),
]

DEFAULT_VOICE = "fil-PH-AngeloNeural"
DEFAULT_OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "commentary"


async def generate_all(voice: str, out_dir: Path) -> None:
    import edge_tts

    out_dir.mkdir(parents=True, exist_ok=True)
    for filename, text, rate, pitch in LINES:
        dest = out_dir / filename
        print(f"Generating {dest.name} ({voice}, rate={rate}, pitch={pitch}): {text}")
        communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate, pitch=pitch)
        await communicate.save(str(dest))
    print(f"\nDone! Generated {len(LINES)} Pinoy commentary clips in:\n  {out_dir}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Pinoy streetball commentary MP3 clips.")
    parser.add_argument(
        "--voice",
        default=DEFAULT_VOICE,
        help=f"edge-tts voice name (default: {DEFAULT_VOICE}; try fil-PH-BlessicaNeural too)",
    )
    parser.add_argument(
        "--out",
        default=str(DEFAULT_OUT),
        help="Output folder (default: assets/audio/commentary/)",
    )
    args = parser.parse_args()

    try:
        import edge_tts  # noqa: F401
    except ImportError:
        print("ERROR: 'edge-tts' is not installed yet.")
        print("Install it with:")
        print("  pip install edge-tts")
        print("Or double-click tools/audio/generate_pinoy_commentary.bat on Windows.")
        return 1

    asyncio.run(generate_all(args.voice, Path(os.path.abspath(args.out))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
