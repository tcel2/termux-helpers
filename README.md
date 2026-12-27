# termux-helpers
Scripts that help mobile users without a PC keyboard and mouse.


*AI Disclosure: This codebase and documentation were generated with AI assistance and tested in a Termux on Android environment.*


## Included Scripts

### `cdb` (Bin Sync & Path Setup)
Copies `.sh` and `.py` scripts from shared storage (`DriveSyncFiles/bin/`) into `~/bin`, makes them executable, and adds `~/bin` to your active `PATH`.
* **Usage:** `. cdb` (must be sourced so `PATH` changes persist in your current shell)

### `cdc.sh` (Quick Single-Key Path Chooser)
An interactive directory bookmark manager designed for touch keyboards. Save frequently used directories and jump to them using a single keystroke (`0–9` or `b–z`), with automatic cleanup of deleted folders.
* **Usage:** `. cdc.sh` (interactive menu) or `. cdc.sh <key>` (direct jump or `a` to add current directory)

### `vidcomp.sh` (Interactive Video Compressor)
A guided FFmpeg wrapper for compressing videos on Android without typing complex flags. It probes video resolution/duration, checks hardware encoder availability, estimates encoding time, and walks you through selecting a format (`HEVC`, `VP9`, or `AV1`), video preset, and audio profile (including looping a background audio file). Also triggers Termux media scanning and TTS notifications upon completion.
* **Usage:** `./vidcomp.sh [video_file]` (prompts for the file path if omitted)

