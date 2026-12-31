# Window-resolution 3D

The native game still runs its full 68000 rendering path. In HD, read-only hooks capture vertices in camera space immediately before perspective division. The CPU renderer projects them with floating-point precision into the current aspect-fitted SDL drawable. The default Original mode passes the chipset framebuffer directly to SDL.

## Scene capture

- The terrain pass starts at 0x65174. The five projection paths write vertices into a 13-column grid. At 0x654b2 each quad references two adjacent points and the corresponding pair 52 bytes later.
- The model paths store vertices at A5 and ground shadows at A5+4. Faces reference three vertex addresses. The ship can defer faces using 14-byte records at 0xc704. The rotating title model uses the path between 0x65da0 and 0x65da6.
- The projection uses a focal length of 256 with a centre at (160, 70) below the 16-line status area. The renderer uses the original drawing order. It converts the eight dithered colours to the average of their two palette entries. Small point effects retain the guest mask and colours. Beam quads use the game's projected endpoints.
- The game draws ahead of the display. At completion, capture stores the original four-plane indices alongside the geometry. Presentation samples the completed frames against the displayed image to choose between the latest two scenes. The original frame supplies the status bar, radar and later text changes. If no scene matches, presentation uses the original display. The matching step is heuristic and could briefly show an original frame on a transition.
- The drawable is limited to 8192 pixels per axis. A resize invalidates the cached raster even when the guest frame has not changed.

## Verification

Run CTest after building. The scene test runs the missile replay, checks all 801 displayed frames from 500 through 1300, checks subpixel edges and overlay samples at three sizes, and tests the F12 switch including repeat suppression with SDL dummy drivers. A separate Linux package smoke test ran through frame 540 with dummy video and audio.

A headless capture can use the same checkpoint as the original verification tool. From the repository root on Linux, run

```sh
VIRUS_REPLAY=tests/replays/missile.txt VIRUS_CHECKPOINT_FRAME=500 \
VIRUS_RENDER=hd VIRUS_HD_SIZE=1920x1125 VIRUS_DUMP_STATE=work/hd \
VIRUS_AUDIO_CAPTURE=work/hd.wav work/build/virus work/recovered/virus-payload.bin work/hd.ppm 1500000000
```

The HD capture requires a matching scene. The standard verification script clears the renderer override to compare original pixels. Four HD runs matched the saved interpreter reference for RAM, CPU, chipset and audio byte for byte, with no native fallback. See [HD captures](hd-checks.json) for sizes and hashes and [original comparisons](verification.json) for the corresponding state hashes. The wave0 case uses the first 500 frames of the missile replay. Windows builds were cross-compiled only.

## Extended HD landscape

The default HD renderer samples the live 256 by 256 map and draws the visible width of each row out to 76 tiles. The origin at 0x107e tracks the ship. The eye sits 14 tiles behind it. World coordinates use 256 units per tile. Both map indices wrap independently, while camera-space positions remain continuous.

The map pointers at 0x1032 and 0x1036 supply object flags and heights. Height bands, the launch pad and the infection palette follow the rules at 0x6584e and 0x651e4. The renderer interleaves the new rows with the original depth buckets and fills in the near edge after the last bucket. Outside the submitted grid it reads scenery models from the 0x65074 table, including the 22-byte face records. Extra scenery is visual only. Shadows remain limited to the original draw routines. As with other painter-ordered scenes, steep terrain can produce overlap artefacts.

Set `VIRUS_VIEW_DISTANCE=0` for the old 12 by 11 HD patch, or choose a far row from 20 to 120. At frame threshold 500, the original display matched the saved interpreter image and distance zero matched the previous HD image byte for byte. The automated scene test compares horizon coverage and HUD samples between both HD views. The extended Linux package ran for 560 frames under SDL dummy drivers.

## Active ships and presentation timing

At 0x62508 the game supplies a model, a rotation matrix and the updated world position. The original visibility box covers 13 by 12 tiles. The renderer copies active objects outside it before the guest applies its visibility and collision checks. It projects the model into the matching terrain row, keeping the original near models inside the box. Terrain can occlude distant ships. This does not reveal dormant objects, spawn enemies earlier or expand the combat simulation.

Extended HD uses the latest complete geometry and the displayed game's HUD. Camera translation follows the shortest wrapped displacement. Matching object slots, models and vertex indices allow the renderer to interpolate ship movement across the old cutoff. Unmatched vertices and large jumps snap to the new pose. Timing follows the preceding pair of scene completions and advances at PAL refreshes (about 50 per second). This may add up to one scene interval of visual lag. Particle effects and newly visible faces can still change in steps. Set `VIRUS_SMOOTH=0` to disable interpolation.

The Linux encounter test puts a single enemy on a controlled approach starting at 36 tiles in the test executable only. Over 285 sampled refreshes, the ship colour was present in the test area on every refresh. The region changed on 259 refreshes with smoothing and 81 without. This counts image changes in the test, not real monitor frame rate. The separate unmodified replay suite checks game state and audio.
