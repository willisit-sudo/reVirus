# Audio and native execution validation

The release configurations for Linux and Windows use `ARECOMP_ENABLE_INTERPRETER=OFF`. The runtime archive omits interpreter.cpp, and neither release executable contains the interpret_block symbol. Unexpected addresses stop with an explicit diagnostic. Initial discovery finds 9,196 blocks and 13,455 instructions covering 43,974 bytes, with 37 computed transfer sites still reported by static discovery. A second pass promotes every decoded instruction to an entry point, producing 13,455 native blocks. Runtime code targets observed in the tests below are explicitly seeded.

## Native terrain code

Virus patches the arithmetic at 0x6577a, 0x6577c, 0x65780, 0x65782 and 0x65850 when selecting terrain modes. Native handlers check the known opcode and operand variants, execute the existing 68000 semantic helpers and account the same instruction time as the framework reference. Reference runs disable these handlers and execute the original instructions.

The focused regression test checks 12 variants across 1,000 seeded CPU states each. Registers, flags, next PC and guest cycles match the interpreter in all 12,000 cases. An unsupported opcode is rejected.

## Original sample playback

Paula output is signed 8-bit sample data read from the supplied game's memory, with per-channel volume and period, mixed to signed 16-bit stereo at 48 kHz. Channels 0 and 3 feed the left side; 1 and 2 feed the right. SDL queues that PCM stream to the host audio device. Optional WAV capture records the same stream before device presentation.

The original framework used period parity to decide when another word should be fetched. An explicit high/low byte phase now advances through successive words for both even and odd periods. Volume above 64 saturates at 64, and a zero DMA length represents 65,536 words. Audio channel state and the resampling interval are included in version 2 snapshots; version 1 input remains accepted.

Focused tests cover all four stereo routes, successive high/low bytes with even and odd periods, volume saturation, stopping DMA, buffer interrupts, zero length, PAL and NTSC output rates, and restoring midway through a word and output interval. All pass. The 13 upstream tests also pass with these framework patches.

## Gameplay comparisons

The native and reference builds stop before the same instruction at 0x64204 after the chosen frame threshold. Tests compare complete 512 KiB RAM images, saved CPU register state and exact guest cycle count, serialized chipset state including audio, final frames and complete WAV data. Verification hashes are recorded in verification.json.

| Case | Rendered frames | Audio duration | Native fallbacks | Comparison |
| --- | ---: | ---: | ---: | --- |
| Late-wave missile replay, index 10 | 2,400 | 47.93 s | 0 | All state, frame and audio files match |
| Automatic demo | 6,774 | 135.27 s | 0 | All state, frame and audio files match |
| Scripted flight, mouse and fire | 3,001 | 59.94 s | 0 | All state, frame and audio files match |
| Repeated missile launches | 1,300 | 25.96 s | 0 | All state, frame and audio files match |
| Keyboard redefinition and start | 1,503 | 30.01 s | 0 | All state, frame and audio files match |

The earlier audio preview completed a separate automatic demo run of 5,000,000,004 guest cycles and 35,298 frames with zero fallback. Its final RAM, CPU and serialized chipset state and frame are compared with the earlier development run over the same budget.

The initial 141-second audio comparison also produced byte-identical WAV data and final RAM, CPU, chipset and frame output against the reference. Audio was non-silent, with peaks within the signed 16-bit range.

## SDL and platform checks

The final Linux windowed smoke test uses SDL's dummy video and audio drivers, runs through 180 frames and queues 48 kHz stereo samples without audio-device or queue errors. It also reports zero fallback. This test caught and corrected an audio-device lifetime error during the first video texture creation.

Linux requirements include x86-64, glibc 2.34+ and SDL2. The Windows executable cross-compiles with official SDL2 2.30.11, and its imports are checked for the packaged SDL2 DLL and Windows runtime DLLs. There is no Windows execution environment in this session, so a Windows runtime test remains outstanding.

These comparisons share the same Amiga chipset model. They establish native-versus-interpreter agreement for the exercised paths. Independent FS-UAE sound, analog filtering, display timing and input-latency comparisons, real audio-device listening and broader gameplay coverage remain to be checked during playtesting.

## Interrupt-resume crash at 0x66794

The Windows preview stopped at 0x66794 because the CMP at 0x66790 and the following branch at 0x66794 shared one native block. The branch was already translated, but the dispatcher had no entry for it. An interrupt after CMP saved 0x66794 as its return address; RTE then returned to an unregistered entry. Passing deterministic gameplay runs had not exercised this particular interrupt phase.

Preparation now reads the discovered instruction addresses from the first translation, creates a local derived manifest with all of them as entry points, and regenerates. It checks that every decoded instruction has a native dispatcher entry. This covers instruction-boundary resumes throughout the discovered code.

The new regression fails against the previous generated block table at 0x66794. In the corrected build it asserts a level-3 interrupt after the actual CMP, returns through the original RTE at 0x6073e, restores the stack and interrupt mask, and executes the branch at 0x66794. Six register values exercise both branch outcomes with zero fallback.

## Missile crash at 0x637fc

The launch routine at 0x6645c stores the missile update address in A4 at 0x664b8 before calling the object creation routine. Static discovery missed this indirect target. The manifest now seeds 0x637fc explicitly, bringing 200 additional instructions into the native build.

The default mapping at 0x6064e points to 0x60999, corresponding to raw key 0x37 (M) relative to the keyboard table at 0x60962. The missile replay starts a game and presses M four times. It reproduces the exact fatal address in the previous Linux preview. The new comparison checks that the initial three missiles are spent by inspecting the word at 0xc9f0, in addition to checking reference agreement.

## Wave and drawing coverage

The game masks its wave index to four bits at 0x61e38. The 16 pointers at 0x61de4 select nine distinct lists. For each 20-byte record the fifth longword is the initial update routine, which the game later calls through 0x62506. The previous build lacked 0x633a4 and 0x635a6, first referenced at indices 3 and 5. The new preparation step follows all lists and includes subsequent state changes, a spawned object, a drawing callback and the player missile. It also reads the tables at 0x58c5a and 0x64a8c and signed offsets for widths 0 through 320 in 25 drawing tables.

Of 175 distinct destinations, 51 were absent from the missile preview. Recompiling with those addresses added 2,270 decoded instructions and retained every previously translated address. This is a check of dispatcher availability. It does not mean every instruction ran.

The quick CTest runs the original spawn loop for each index. It checks object counts, end pointers and the native callbacks attached to the objects before terrain generation. The longer verification uses a headless hook at 0x61e24 to select the starting index and records the result at 0xca00. It compares the same input and checkpoint in both engines. Starting at a later wave skips earlier progression, so it cannot validate every inter-wave transition or carry-over state.

All 16 starting indices passed at the first main-loop checkpoint at or after frame 500. The index 10 run also passed at frame 2,400 with both subsequent callbacks 0x633c4 and 0x635ca present in the active object list. All 21 comparisons matched the interpreter with zero native fallbacks.
