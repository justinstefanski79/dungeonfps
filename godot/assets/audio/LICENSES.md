# Open-Source Audio Licenses & Attribution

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

---

## 3. Sonniss GDC 2026 Game Audio Bundle (`studio_*.wav` — Melee, Creatures, Magic, Explosions, Braams, Storm, Ambiences)
- **Source:** https://gdc.sonniss.com/ (Sonniss.com GDC 2026 Game Audio Bundle, Volumes 1–5)
- **License:** Sonniss Royalty-Free Commercial & Non-Commercial License (no attribution required; credited appreciatively to Sonniss and contributing sound designers: *344 Audio, Alexander Kopeikin, Cinematic Sound Design, David Dumais Audio, Epic Stock Media, Federico Soler, Ivo Vicic, Jake Fielding, SoundBits*).
- **Modifications:** Resampled to 44.1 kHz 16-bit PCM, onset-trimmed, peak-normalized (-1.0 dBFS for SFX, -6.0 dBFS for stereo seamless ambient loops).

---

## 4. Curated Weapon Recordings (`studio_revolver_*`, `studio_shotgun_*`, `studio_mg_*`, `studio_crossbow_*`, `studio_mortar_launch_*`, `studio_reload_*`)
- **Source:** User-supplied Freesound Community & QuickSounds weapon audio recordings (`freesound_community`, `fascinatedsound`, `QuickSounds.com`).
- **Modifications:** Decoded to 44.1 kHz 16-bit mono PCM, multi-shot bursts sliced into individual zero-latency variations, peak-normalized to -1.0 dBFS with cosine anti-click fades.
