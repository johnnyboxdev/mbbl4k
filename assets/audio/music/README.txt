MBBL4K Ambient Court Music Folder
================================

Drop looping background music tracks (.mp3, .ogg, or .wav) here or into:
  <project>/mods/music/
  <exported_exe>/mods/music/
  user://mods/music/

Per-Court Auto-Matching:
  Name a file after a court ID to automatically play it on that court:
    manila_night_lights.mp3      -> Manila — Bario Pogi SK Court
    __builtin_barangay_4k.ogg    -> Barangay 4K Covered Court (Default)

Inside a Custom Court Mod (court_manifest.json, folder or .zip/.mbblcourt):
  "music_preset": "barangay_sunset"   (or "manila_night", "arena_hype", "none")
  "music_track": "audio/court_bgm.mp3"

When no custom file is set, MBBL4K plays its built-in real-time streetball
lo-fi synth grooves and automatically crossfades when switching courts (F1)
and ducks the music whenever Pinoy commentary speaks.

After adding new files, open Godot -> Settings (F2) -> Rescan.
