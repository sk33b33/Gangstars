# Recorded sounds

Supplied by the project owner as MP3 files and converted to 16-bit mono WAV (trimmed, faded and level-matched with ffmpeg).

| File | Used for | Source file name |
|---|---|---|
| `gunshot.wav` | every gunshot (the shotgun plays it lower) | `freesound_community-9mm-pistol-shoot-short-reverb-7152.mp3` |
| `bark_1.wav` | dog bark | `dragon-studio-free-dog-bark-419014.mp3` |
| `bark_2.wav`, `bark_3.wav`, `bark_4.wav` | dog barks cut from one recording | `dragon-studio-dog-bark-sound-450454.mp3` (0-0.85 s, 2.15-3.05 s, 3.3-4.0 s) |
| `bark_5.wav` | dog bark | `u_5wgfa0ekjt-dog-bark-179915.mp3` |

The synthesized versions in `scripts/audio/audio_bank.gd` stay as the fallback if a file is missing.
