# reVirus
A "bring your own copy" of Virus for PC with enhanced graphics and VR support.

Play David Braben’s Amiga game in its original presentation, in HD, or with an Enhanced 3D renderer. The three modes share the game simulation and sound. Enhanced also supports seated OpenXR with the original controls.

## v1.0 candidate · local build preview

You supply an 880 KiB Amiga disk image (ADF) or a ZIP containing one ADF. Tested layouts include QTX, Defjam/CCS, Shockwave/Axxess and the seven-game compilation. Other disks may fail verification. No Kickstart ROM is needed.

The first setup verifies the recovered image, translates its 68000 code to C++, builds a native extension and saves it locally. No game disk, recovered image, translated source or prebuilt game core is included here. Keep your installed folder private.

### Portable kits for Windows and Linux x86-64 (RC2)

The portable kit includes Godot, arecomp and Zig. First setup works offline without Python, CMake or a system compiler. Extract the **entire** ZIP into a new writable folder. On Windows choose a short local path and open **Play.cmd**. On Linux run **sh Play.sh**. Both scripts are at the top level.

Drop your ADF or single-ADF ZIP into Flight setup. The launcher verifies it and builds the native game core on this computer. Keep the launcher open while it works. The last 5% can take several minutes on the first run. The Play button becomes available when setup finishes. Use the same script next time. Start your OpenXR runtime before choosing VR.

For failures see `godot/setup.log` and `godot/launcher.log`. Share only the original portable ZIP. A used folder contains your own game data and translated code.

### Earlier developer kits (RC1)

If you have an RC1 setup kit, extract it to a writable folder. The kit includes Godot and the recompiler source. **You still need Python 3.10+, CMake 3.20+ and a C++20 build toolchain**. On Windows use Visual Studio 2022 Build Tools with Desktop development with C++ and the Windows SDK. On Linux install a recent GCC or Clang and Make or Ninja.

1. On Windows open `Setup.cmd`. On Linux run `sh Setup.sh` from the extracted folder.
2. Select your disk and wait for compilation to finish. The setup window shows progress. You can also pass the disk path to the setup script.
3. For subsequent launches use `godot/Play.cmd` or `sh godot/Play.sh`. Choose Desktop or VR before Settings. For VR, start your OpenXR runtime first.

If a build runs out of memory, set the environment variable `REVIRUS_JOBS` to `2`. If moving a built folder, start again from a fresh extraction to avoid stale CMake paths.

### Building from this repository

A GitHub source download requires the RC1 developer tools and these extra steps before running Setup. Use a fresh checkout with LF line endings for the framework because patches verify file checksums.

1. Run `git -c core.autocrlf=false clone https://github.com/retro-foundry/amiga-recomp vendor/amiga-recomp` and then `git -C vendor/amiga-recomp -c core.autocrlf=false checkout 0f71e52134ba64fa74975b6bbe75b19830b225c4`. Setup patches this dedicated copy.
2. Save [gdextension_interface.h](https://github.com/godotengine/godot/blob/4.5.1-stable/core/extension/gdextension_interface.h) in `vendor/godot/`.
3. Extract the standard Godot 4.5.1 x86-64 executable into `godot/` as `godot.exe` or `godot`. Then run Setup as described above.

### Playing

Hold the left mouse button to start after the intro. F10 opens desktop settings, F11 toggles fullscreen and F12 switches views. For VR try native resolution with 4× MSAA plus SMAA. See the [display, radar and VR guide](docs/godot.md) for more options.

This is an unofficial project. Original game rights remain with their respective owners. See the [amiga-recomp licence](host/LICENSE.amiga-recomp) for framework attribution.

## Standalone SDL development notes

Press **F12** to switch between Original and HD, including during flight. F11 toggles fullscreen. Original is the default. Set `VIRUS_RENDER=hd` before launch to start in HD. 

HD projects the terrain and models at the fitted drawable resolution. It keeps the original aspect ratio, HUD, radar and 2D art. The rotating ship on the title screen also uses HD. HD now extends the terrain and map scenery from roughly 19 to 76 tiles ahead of the camera. Active ships now use the extended drawing range. Motion smoothing in extended HD interpolates camera and ship positions between game updates. Set `VIRUS_SMOOTH=0` or launch `run-virus-hd-stepped` for comparison. Gameplay, collision checks and weapon range retain the original timing and distances. Set `VIRUS_VIEW_DISTANCE` to 20 through 120 tiles to adjust the HD distance. Zero selects the previous HD patch, also available with the `run-virus-hd-short` launcher. [Renderer notes](docs/rendering.md) describe the scene capture and tests.

## Current status

The Windows and Linux release builds include 48 kHz stereo audio from the original game's samples and are compiled with `ARECOMP_ENABLE_INTERPRETER=OFF`. Five native instruction handlers execute the terrain code variants that the game patches while running. Generation also registers every discovered instruction as a native dispatcher entry so interrupts can resume within an original basic block. Unrecognized code targets or variants produce a diagnostic and stop.

The Linux build reaches the title, automatic demo and gameplay. Demo, scripted flight/mouse input, repeated missile launches and keyboard redefinition runs match a development interpreter at common main-loop checkpoints, including RAM, CPU registers and cycles, serialized chipset state, final frame and every captured PCM sample. Each native run uses zero interpreter fallbacks. The earlier audio build completed a 5,000,000,000-cycle automatic demo with zero fallbacks over 35,298 rendered frames. A subsequent Windows report exposed a missing interrupt-resume entry at 0x66794, which now has a focused regression test.

SDL dummy-device tests exercise window presentation and queued audio. The 13 upstream tests, 12,000 terrain instruction comparisons and focused audio tests pass. Windows x86-64 cross-compiles with SDL2 audio and video; a Windows runtime test is still required. Broader gameplay and independent FS-UAE audiovisual/timing comparisons remain part of playtesting. See [validation notes](docs/validation.md) and [recorded verification hashes](docs/verification.json).

## Building the standalone SDL version

Use Python 3, a C++20 compiler, CMake 3.20+, Git and the SDL build dependencies for your platform. The supplied recovery tool uses Unicorn 2.1.4 for bounded execution of the original decompression routines.

```
python -m pip install -r requirements.txt
git clone https://github.com/retro-foundry/amiga-recomp work/amiga-recomp
git -C work/amiga-recomp checkout 0f71e52134ba64fa74975b6bbe75b19830b225c4
cmake -S work/amiga-recomp -B work/framework-build
cmake --build work/framework-build --config Release
```

Generate the SDL port with your seven-game compilation ADF. Rerun preparation after source updates to refresh the generated code and dispatcher entries. On Windows, the arecomp executable may be under `work/framework-build/bin/Release/arecomp.exe`, depending on the generator.

```
python tools/prepare.py /path/to/Virus.adf --framework work/amiga-recomp --arecomp work/framework-build/bin/arecomp
cmake -S work/generated -B work/build -DARECOMP_WITH_SDL=ON -DARECOMP_ENABLE_INTERPRETER=OFF
cmake --build work/build --config Release
```

Run the resulting `virus` executable (or `virus.exe`) with the recovered image as its first argument.

```
work/build/virus work/recovered/virus-payload.bin
```

For a bounded headless run, supply an output PPM and guest cycle budget. A nonzero budget selects headless execution even in an SDL build.

```
work/build/virus work/recovered/virus-payload.bin work/frame.ppm 500000000
```

The original title screen uses Space or the left mouse button to start. Press M to launch a missile with the default controls. The existing SDL backend delivers mouse motion, mouse buttons and Amiga raw keyboard codes. F11 toggles fullscreen. Escape exits the host application. The window can be resized and keeps the original pixel aspect ratio.

## Development checks

Create a separate reference build with the development interpreter enabled.

```
cmake -S work/generated -B work/reference -DARECOMP_WITH_SDL=OFF -DARECOMP_ENABLE_INTERPRETER=ON
cmake --build work/reference --config Release
ctest --test-dir work/reference -C Release --output-on-failure
python tools/verify.py --native work/build/virus --reference work/reference/virus
```

The default verification includes a 2,400-frame late-wave replay. Add `--all-waves` to compare the first 500 frames for each of the 16 wave indices as well. Use `--case wave5` to isolate one index. The headless `VIRUS_TEST_WAVE` setting takes effect only with a cycle budget and a checkpoint. It changes the initial wave index when the original spawn routine runs. Interactive play always uses the original progression.

Adjust executable paths for the Windows generator's `Release` subdirectory. The verification tool runs each engine to the same original main-loop instruction after the requested frame threshold. It compares RAM, CPU registers/cycles, serialized chipset state, frame pixels and WAV output, and requires zero fallback in the native build. Each invocation writes its logs and captures to a unique directory under `work/checks`.

`ARECOMP_INTERPRET=1` selects the interpreter in a reference build. `ARECOMP_DIGEST=10000` records CPU-state digests at common translated-block boundaries. `VIRUS_REPLAY=path` feeds ordered frame-indexed `key` and `mouse` events; examples are in `tests/replays`. `VIRUS_TEST_START=1` injects a Space press at frame 100 and release at frame 102. `VIRUS_STOP_FRAME=N` bounds a windowed smoke run. `VIRUS_CHECKPOINT_FRAME=N` stops at the first main-loop entry at or after that frame. `VIRUS_DUMP_STATE=prefix` writes RAM, CPU and chipset snapshots at exit. `VIRUS_AUDIO_CAPTURE=path.wav` records the game's stereo output.

The manifest seeds code discovery with observed instruction addresses from the demo and input replays. Preparation also reads wave, drawing and callback addresses from the recovered game. It checks 175 distinct indirect destinations against the final dispatcher. Full-game coverage is still being extended. Five handlers at 0x6577a, 0x6577c, 0x65780, 0x65782 and 0x65850 validate and execute the game's known terrain instruction variants. The reference interpreter executes their original bytes independently.

`tools/prepare.py` applies checksum-checked patches to the pinned framework, repairs a missing `Chipset` forward declaration in its generated header, clears obsolete generated block sources before regeneration, and performs a second generation pass with every discovered instruction address promoted to an entry point. It verifies that all 13,455 current instruction boundaries are dispatchable. Framework patches correct Paula byte sequencing, volume/length handling and stereo resampling, serialize audio state, and add the SDL queue. Host window pacing follows the guest cycles executed in each update.

`host/main.cpp` derives from the framework's MIT-licensed generated host entry point. The framework license is in `host/LICENSE.amiga-recomp` and also applies to the modified framework code represented by `framework/*.patch`.

## Inputs and recovered data

The [Godot launcher](docs/godot.md) accepts QTX, Defjam/CCS and Shockwave/Axxess disks as well as the compilation. The original Python build preparation tool still expects the compilation. Its ADF SHA-256 is `cd622fbcdde54f51f4132d7dae360cf08628df545f4c24bbfb89b9e294808d9a`.

The recovered payload covers 0x1000 through 0x687ff, is 423,936 bytes, and has SHA-256 `e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4`. Its first instruction jumps to 0x63ec8. A Kickstart ROM is not needed for recovery or this port's startup.

The ADF, ROM, recovered game bytes, generated translations and build products live locally under ignored paths. Supply the matching game image when building.


## Creating a portable kit

Run a successful developer setup first to generate the verified instruction address table. The packager copies address metadata into the portable manifest. The player’s own disk supplies the instructions on first launch. Use the patched framework and matching Godot notices under vendor. Supply a clean Zig 0.17.1 distribution, Godot 4.5.1 and a generic arecomp executable for the target platform. For example, from the repository root on Linux run

```sh
python3 tools/portable.py Linux --godot godot/godot --arecomp work/compiler/bin/arecomp --zig /path/to/zig-folder --output reVirus-Linux.zip
```

For Windows use `Windows` and the corresponding x86-64 executables. The packager expects `vendor/godot/LICENSE.txt` and `vendor/godot/COPYRIGHT.txt` from the matching Godot source tree. Check the output in a fresh folder before distribution.

To check a freshly extracted kit, open its godot directory in a terminal and run the bundled executable with `--headless --path . --script /absolute/path/to/tests/portable.gd -- /absolute/path/to/game.adf`. Follow with `--headless --path . -- --smoke` in a new process to test the resulting core.
