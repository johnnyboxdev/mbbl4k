MBBL4K Pinoy Streetball Commentary Audio Folder
==============================================

Drop .wav, .ogg, or .mp3 clips here (or inside mods/commentary/ to override
without touching game assets). Supported filename stems (case-insensitive):

  Makes:
    make_bang        -> "Bang!"
    make_pusa        -> "Pusa!"
    make_ilista      -> "I lista muna!"

  Bricks / Misses:
    brick_patay      -> "Patay ka jan"
    brick_putragis   -> "Putragis"
    brick_sakit      -> "Sakit sa Mata"

Multiple Takes (Random Non-Repeating):
  Add numeric suffixes like:
    make_bang_01.mp3
    make_bang_02.wav
    brick_putragis_01.ogg

Extra Wildcard Pools:
  Any other audio file inside makes/ (or starting with make_) plays on makes.
  Any other audio file inside bricks/ (or starting with brick_ or miss_) plays on misses.

1-Click Filipino Neural Voice Generator (Windows):
  Double-click: tools\audio\generate_pinoy_commentary.bat
  (Or run: python tools/audio/generate_pinoy_commentary.py)

Mod Override Folders:
  <project>/mods/commentary/
  <exported_exe>/mods/commentary/
  user://mods/commentary/

After dropping or generating clips, open Godot -> Settings (F2) -> Rescan.
Without custom clips, Godot falls back to built-in OS Text-to-Speech automatically.
