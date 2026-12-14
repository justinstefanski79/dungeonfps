#!/usr/bin/env python3
"""
Fetch and normalize permissive open-source SFX for Crypts of Ash & Iron (Godot edition).

Sources:
  1. Freedoom (https://github.com/freedoom/freedoom) - BSD-3-Clause
  2. Kenney Impact Sounds (https://kenney.nl/assets/impact-sounds) - CC0 1.0 Public Domain

Freedoom 8-bit unsigned PCM WAVs are converted to 16-bit signed PCM with DC-offset
removal and -1.5 dBFS peak normalization so they sit cleanly beside Kenney's OGGs.
"""

import io
import math
import struct
import sys
import urllib.request
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "assets" / "audio"
SFX_DIR = AUDIO_DIR / "sfx"

FREEDOOM_BASE = "https://raw.githubusercontent.com/freedoom/freedoom/master/sounds/"
KENNEY_BASE = (
    "https://raw.githubusercontent.com/Boyquotes/kenney-impact-sounds-for-godot/"
    "main/addons/kenney%20impact%20sounds/"
)

FREEDOOM_FILES = [
    # Weapons & reloads
    "dsdshtgn.wav",   # shotgun_blast
    "dspistol.wav",   # revolver_shot
    "dsshotgn.wav",   # machinegun_shot
    "dsclaw.wav",     # crossbow_twang
    "dsrlaunc.wav",   # mortar_launch
    "dsrxplod.wav",   # mortar_explode (1)
    "dsbarexp.wav",   # mortar_explode (2)
    "dsbfg.wav",      # astral_cast
    "dsplasma.wav",   # astral_chain
    "dsskeswg.wav",   # mace_swing
    "dsdbopn.wav",    # reload_start
    "dsdbload.wav",   # reload_done (1)
    "dssgcock.wav",   # reload_done (2)
    # Enemies & bosses
    "dsskeact.wav",   # skel_rattle
    "dskntsit.wav",   # brute_roar (1)
    "dsbrssit.wav",   # brute_roar (2)
    "dssgtsit.wav",   # hound_snarl (1)
    "dsdmact.wav",    # hound_snarl (2)
    "dsbgsit1.wav",   # imp_screech (1)
    "dsbgsit2.wav",   # imp_screech (2)
    "dscybsit.wav",   # boss_roar (1)
    "dsbossit.wav",   # boss_roar (2)
    "dsbgdth1.wav",   # enemy_death (1)
    "dskntdth.wav",   # enemy_death (2)
    "dsslop.wav",     # death_explode
    "dsflame.wav",    # death_burn
    "dsfirxpl.wav",   # death_melt
    # Player, world & UI
    "dsplpain.wav",   # player_hurt
    "dsitemup.wav",   # pickup_chime
    "dsgetpow.wav",   # key_chime
    "dswpnup.wav",    # weapon_unlock
    "dsnoway.wav",    # gate_locked
    "dsstnmov.wav",   # stone_grind
]

KENNEY_FILES = [
    # Footsteps (5 variations)
    "footstep_concrete_000.ogg",
    "footstep_concrete_001.ogg",
    "footstep_concrete_002.ogg",
    "footstep_concrete_003.ogg",
    "footstep_concrete_004.ogg",
    # Heavy mace impacts (3 variations)
    "impact_metal_heavy_000.ogg",
    "impact_metal_heavy_001.ogg",
    "impact_metal_heavy_002.ogg",
    # Enemy hit thuds (3 variations)
    "impact_punch_medium_000.ogg",
    "impact_punch_medium_001.ogg",
    "impact_punch_medium_002.ogg",
    # Headshot crunches (3 variations)
    "impact_mining_000.ogg",
    "impact_mining_001.ogg",
    "impact_mining_002.ogg",
    # Urn shatters (3 variations)
    "impact_glass_heavy_000.ogg",
    "impact_glass_heavy_001.ogg",
    "impact_glass_heavy_002.ogg",
    # Arcane crystal death shatters (3 variations)
    "impact_glass_medium_000.ogg",
    "impact_glass_medium_001.ogg",
    "impact_glass_medium_002.ogg",
    # Metal spike traps (3 variations)
    "impact_metal_medium_000.ogg",
    "impact_metal_medium_001.ogg",
    "impact_metal_medium_002.ogg",
]

TARGET_PEAK = 32767.0 * (10.0 ** (-1.5 / 20.0))  # -1.5 dBFS


def download_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "dungeonfps-audio-fetcher/1.0"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.read()


def normalize_wav_to_16bit(raw: bytes) -> bytes:
    with wave.open(io.BytesIO(raw), "rb") as w_in:
        n_channels = w_in.getnchannels()
        sampwidth = w_in.getsampwidth()
        framerate = w_in.getframerate()
        n_frames = w_in.getnframes()
        frames = w_in.readframes(n_frames)

    if sampwidth == 1:
        # 8-bit WAV is unsigned [0..255], centered at 128
        samples = [(b - 128.0) / 128.0 for b in frames]
    elif sampwidth == 2:
        count = len(frames) // 2
        ints = struct.unpack(f"<{count}h", frames)
        samples = [v / 32768.0 for v in ints]
    else:
        raise ValueError(f"Unsupported WAV sample width: {sampwidth} bytes")

    if not samples:
        return raw

    # Remove DC offset
    mean = sum(samples) / len(samples)
    samples = [s - mean for s in samples]

    # Peak normalize to -1.5 dBFS
    peak = max(abs(s) for s in samples)
    scale = (TARGET_PEAK / 32767.0) / peak if peak > 1e-6 else 1.0

    # Apply tiny 2ms edge fade-in/out to prevent start/end clicks
    fade_samples = min(int(framerate * 0.002) * n_channels, len(samples) // 4)
    out_ints = []
    n_tot = len(samples)
    for i, s in enumerate(samples):
        env = 1.0
        if fade_samples > 0:
            if i < fade_samples:
                env = i / float(fade_samples)
            elif i >= n_tot - fade_samples:
                env = (n_tot - 1 - i) / float(fade_samples)
        val = int(max(-32767.0, min(32767.0, s * scale * env * 32767.0)))
        out_ints.append(val)

    out_buf = io.BytesIO()
    with wave.open(out_buf, "wb") as w_out:
        w_out.setnchannels(n_channels)
        w_out.setsampwidth(2)
        w_out.setframerate(framerate)
        w_out.writeframes(struct.pack(f"<{len(out_ints)}h", *out_ints))
    return out_buf.getvalue()


def write_licenses() -> None:
    content = """# Open-Source Audio Licenses & Attribution

All external sound effects in `godot/assets/audio/sfx/` are sourced from
permissively licensed open-source projects and fetched reproducibly via
`godot/tools/fetch_audio.py`.

---

## 1. Freedoom Sound Effects (`fd_*.wav`)
- **Source:** https://github.com/freedoom/freedoom (`sounds/` directory)
- **License:** 3-Clause BSD License
- **Modifications:** Converted from 8-bit unsigned PCM to 16-bit signed PCM with DC-offset removal and -1.5 dBFS peak normalization.

```text
Copyright © 2001-2026 Contributors to the Freedoom project. All rights reserved.

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

  * Redistributions of source code must retain the above copyright notice, this
    list of conditions and the following disclaimer.
  * Redistributions in binary form must reproduce the above copyright notice,
    this list of conditions and the following disclaimer in the documentation
    and/or other materials provided with the distribution.
  * Neither the name of the Freedoom project nor the names of its contributors
    may be used to endorse or promote products derived from this software
    without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR
ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

---

## 2. Kenney Impact Sounds (`kenney_*.ogg`)
- **Source:** https://kenney.nl/assets/impact-sounds (mirrored in `Boyquotes/kenney-impact-sounds-for-godot`)
- **License:** Creative Commons Zero v1.0 Universal (CC0 1.0 Public Domain)
- **Attribution:** Optional under CC0; credited to Kenney (`kenney.nl`).
"""
    (AUDIO_DIR / "LICENSES.md").write_text(content, encoding="utf-8")


def main() -> int:
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    ok_fd = 0
    ok_kn = 0

    print(f"Fetching {len(FREEDOOM_FILES)} Freedoom WAVs (BSD-3-Clause) -> 16-bit normalized...")
    for fname in FREEDOOM_FILES:
        dest = SFX_DIR / f"fd_{fname}"
        raw = download_bytes(FREEDOOM_BASE + fname)
        norm = normalize_wav_to_16bit(raw)
        dest.write_bytes(norm)
        ok_fd += 1

    print(f"Fetching {len(KENNEY_FILES)} Kenney Impact OGGs (CC0)...")
    for fname in KENNEY_FILES:
        dest = SFX_DIR / f"kenney_{fname}"
        raw = download_bytes(KENNEY_BASE + fname)
        dest.write_bytes(raw)
        ok_kn += 1

    write_licenses()
    print(f"Done! Saved {ok_fd} Freedoom WAVs + {ok_kn} Kenney OGGs to {SFX_DIR}")
    print(f"Wrote license attribution to {AUDIO_DIR / 'LICENSES.md'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
