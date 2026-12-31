# Godot desktop preview

Use Godot 4.5.1 standard single precision on x86-64. The native extension owns one game session. F12 changes presentation while flight, combat, timing and sound continue. F11 toggles fullscreen and Escape releases the mouse and quits. The launcher remembers the selected desktop visuals. Enhanced is the Modern renderer. Wait for the original intro and hold the left mouse button to start.

## Launcher and disk import

Complete [local setup](../README.md) before opening Play.cmd or Play.sh. Drop an 880 KiB ADF or a standard ZIP containing one ADF. For archives with other files or comments, extract the ADF first. The launcher accepts the tested QTX, Defjam/CCS and Shockwave/Axxess releases, plus the seven-game compilation.

The importer verifies known packed executables on OFS disks and reads the known raw snapshot layout on the Shockwave disk. It restores the original author credit on QTX and normalises initial memory values for Shockwave. It never executes trainers or disk loaders. All paths must match the same final SHA-256 before the local cache is replaced. Keep that cache private. For a clean staged test run `godot --headless --script /path/to/tests/disk_variants.gd -- /path/to/one.adf /path/to/two.zip`.

Desktop offers Amiga original, HD or Enhanced. VR always uses Enhanced and launches a fresh OpenXR process. Start the chosen runtime first. Settings and the desktop F10 menu share user://display.cfg. Launcher diagnostics go to launcher.log, desktop output to engine.log and VR output to vr-engine.log. The old direct VR scripts are optional developer shortcuts.

To test in a clean staged folder with a disposable user profile run godot --headless --script /absolute/path/to/tests/disk.gd -- /absolute/path/to/Virus.adf then godot --headless -- --smoke. The first step creates the local cache.

## Display controls

F10 pauses play and releases the pointer. Drag a window edge or choose a size up to 3840 × 2160. F11 selects desktop fullscreen. The game keeps its aspect ratio, so some displays have borders. Modern 3D resolution ranges from 50% to 150% of the fitted view and leaves the HUD at its usual scale. Press F10 or Escape to resume. Preferences are stored in user://display.cfg.

On native Linux Wayland the window manager controls live resizing. The included run-virus-godot.sh reads the saved preset from window-size.txt on the next launch when using Wayland without X11. Keep the game directory writable and put the Godot executable beside the launcher as godot.

## Modern HUD and timing

F10 offers display sync (default), caps of 60, 90, 120 and 144 FPS, or uncapped rendering. Hardware and compositor limits still apply. The game samples controls and advances audio once per PAL period. Original and HD retain the original variable loop timing. Switching out of Modern returns to that timing. HUD scale ranges from 80% to 130%, independently of 3D resolution. There is also an optional FPS counter.

The top panel shows the signed score, best, wave, spare ships and missiles. The round map is centred on the player with increasing world Z upwards. The radar expands the area near the lander using a square-root distance scale. Contacts beyond 91 tiles stay on the rim. Terrain relief, shoreline and infection come from the same 256 by 256 wrapped game map that drives Modern shading. The map texture refreshes every four PAL ticks. Infected ground uses a rust colour, branching veins and an animated border. These visual effects do not alter spread or collisions.

The fuel bar and percentage read the same reserve used for thrust, gunfire and damage. Launch starts with 3,584 of 4,096 units. Land on the pad and release thrust to recover 25 units per game update while there is space for another full increment. The bar turns amber at 682 and red below 341.

## Modern targeting

F9 toggles the gunsight for the session. The mint aiming ring shows the estimated shot location. Gold corners mark a nearby candidate and the matching radar symbol gets a gold outline. A gold sight with a centre dot suggests a shot now. Missiles retain their own targeting. The estimate uses the visible bank, inherited ship speed, thrust, gravity and a constant enemy velocity. Random spread, terrain, force sampling and enemy manoeuvres can invalidate it. The sight does not steer or fire.

The first wave uses red triangles for virus droppers, gold diamonds for pursuing craft and purple squares for the third family. Later types use blue discs, orange rings, pink crosses, hollow triangles and outlined squares. Mint plus signs are your missiles. A craft keeps its shape as it switches between behaviours. Waiting objects are hidden. The native packet after the mesh and eye contains nine counters (fuel last), the RGBA map, seven floats per contact (position, velocity, kind), then screen-space effects. Mode 7 reads the current gun vector without advancing time.

Run `godot --headless --script ../tests/targeting.gd` for a moving intercept, missile and waiting-object exclusions, an empty reserve, takeoff and landing.

## Modern flight pacing

The high display rate and the guest game loop are separate. Near the ground, recorded updates often took six PAL periods. In the sky they took just two or three. Modern targets the ground cadence of six PAL periods (about 120 ms, 8.35 game updates per second). A faster guest CPU budget during play lets busy scenes finish before the next scheduled update. Hardware time, interrupts and audio retain the PAL clock. Flight and crash loops have distinct entry points. Loading, initialization and respawn transitions can take longer. A missed deadline does not trigger a catch-up burst.

Modern replaces the lander's position and velocity update at $66936 during live flight. The game still computes the force vector, consumes fuel, samples thrust and runs enemies, weapons and scoring on the six-period schedule. The lander integrates that force on a 60 Hz time grid driven by elapsed PAL time. Steps split at force boundaries. A half-step correction preserves the game's order of operations for thrust, signed drag and gravity. The bridge writes the resulting coordinates and velocity back into the game after each PAL period. Original and HD still use the compiled update.

Terrain height is checked during movement. At contact the lander stops and the game decides landing or crash at the next control update. A crash can therefore start one game update later. Buildings and other actors retain the original collision cadence. The 60 Hz clock covers the lander during sustained play. Loading and transitions can interrupt it.

The renderer asks for a read-only position at display time (bridge mode 6), including a fractional PAL period. It uses that position for the camera, the hull above the launch pad and the radar background. The steering preview evaluates the original bank and rate-limit instructions against private scratch memory. It shows the new bank before the next force sample. Short mouse presses are retained until sampled.

Run `godot --headless --script ../tests/lander.gd` from the staged project to check the climb against previous altitude checkpoints, count physics steps and check for stalls at 120 simulated display samples per second.

## Build from a local disk

Follow the repository README through the preparation step. Put the Godot 4.5.1 source header [gdextension_interface.h](https://github.com/godotengine/godot/blob/4.5.1-stable/core/extension/gdextension_interface.h) in work/godot-headers. The tested header SHA256 is a40ac4fca0f526910bd0e6afc6da6c169f50801c84d4e29c4ce2891cadc7b550.

Run from the repository root in a POSIX shell with Godot on PATH.

```
cmake -S work/generated -B work/godot-build -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DGODOT_HEADERS="$PWD/work/godot-headers" -DARECOMP_ENABLE_INTERPRETER=OFF -DARECOMP_WITH_SDL=OFF -DBUILD_TESTING=OFF
cmake --build work/godot-build --config Release --target virus_core
cp work/godot-build/godot/virus_core.so godot/
cp work/recovered/virus-payload.bin godot/
cd godot
mkdir -p .godot
printf '%s\n' res://virus.gdextension > .godot/extension_list.cfg
godot --path . --rendering-method gl_compatibility
```

On Windows copy virus_core.dll instead, from the Release subfolder for multi-configuration builds. Launch the engine with the godot folder as the working directory so the native code can find the payload. Keep the extension list when packaging without an editor import. Keep the payload, translated binaries and local packages private.

## Validation

Run `godot --path . --audio-driver Dummy -- --smoke` from the game directory. The test advances into gameplay, cycles all views, checks consecutive PAL frames, sample counts and mesh presence, then exits. Set VIRUS_CAPTURE_DIR to an existing absolute directory to save screenshots. Add --headless before the double dash to skip drawing. Linux OpenGL tests on frames 521 through 524 produced 39,228 vertices in each Modern frame and 958 or 959 stereo samples per tick. Windows was cross-built only.

From the godot directory run the following two checks separately. Compare audio and frame checksums. The second adds two render-only requests per tick for the last 110 ticks.

```
godot --headless --script ../tests/render_clock.gd -- 0
godot --headless --script ../tests/render_clock.gd -- 2
```

Both Linux runs reached tick 630 with 603828 stereo sample pairs and identical audio and final packet hashes. Repeated presentations with no change of mouse or game state reuse the current pose.

Run the timing scenarios from the godot directory with a Linux shell.

```
for replay in climb fire crash turn boundary
do
  VIRUS_PROFILE=1 godot --headless --script ../tests/flight_pacing.gd -- "$replay" || exit 1
done
```

The trace lists the loop, PAL tick, cycle offset and particle count. The turn tests submit the same steering change between updates and at the control boundary. Both require a changed hull on the first render and the same orientation at the next completed update, after removing translation. Linux tests held a six-tick interval after initialisation across climb, continuous fire and crash replays. An extended 1850-tick replay also covered respawn. These checks measure guest timing and visual response, not physical input-to-display latency.

## Modern models

The scene capture carries the source face record alongside each triangle. In Modern gameplay the native bridge uses this to identify live model instances. The geometry in godot/native/models.hpp is generated locally and cached in two detail levels. Trees and buildings use their game anchors. Ruins and infected variants without replacements retain the game mesh. The green lander uses the original transformed hull directly. A flush windscreen subdivides its forward triangle and the belly nozzle has a stepped metal rim and illuminated core. The rotating radar reflector follows its interpolated game triangles. Nearby enemy craft use inset panels on the existing moving hulls. Collisions, AI and motion remain under game control.

The five native tests passed. The additional geometry increases the cost of mesh uploads, particularly around densely populated terrain. The Windows build awaits playtesting.

## Seated OpenXR preview

Use the regular launcher for the desktop game. For PC VR start the headset and make the desired runtime active before opening `run-virus-vr.cmd` on Windows or `./run-virus-vr.sh` on Linux. The launcher uses Godot 4.5.1 with Vulkan, the Mobile renderer and `--xr-mode on`. It does not change the system runtime. SteamVR and Pimax are intended Windows test targets. The game needs a working desktop OpenXR runtime and Vulkan driver. Check `vr.log` and `vr-engine.log` if the headset stays dark. A failed OpenXR initialization can fall back to a desktop window.

Face the intended forward direction and press Home to recenter after tracking starts. Keep the window focused for mouse and keyboard input. F10 pauses or resumes. F9 toggles the gun sight. Escape exits. Display settings and F12 mode switching remain in the desktop launcher. Menus and radar sit on a forward-facing panel. The gun marker and target brackets are in the world. VR uses the original mouse and keyboard controls, with no controller bindings or head steering.

The world is camera-relative. The seated origin is ten tiles behind the lander and 2.6 tiles above the original eye. The simulation has no input for head pose. Mode 11 enables an approximately 52-tile surrounding terrain radius, with wrapping and radial fog. Original object timing and the forward aiming window remain intact. Original geometry, shadows and effects that were never submitted by the game can still be missing away from the forward view.

For an editor checkout, supply the native library and local payload as described above. Launch the Godot binary in the project directory with `--xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr`. To test without hardware, run `godot --rendering-method mobile --script ../tests/vr_view.gd -- --look-test` and compare `godot --headless --script ../tests/combat.gd -- surround` with the regular replay. The simulated view tests camera turns, pausing and re-centering. Actual headset tracking, stereo alignment and refresh rate still require hardware testing.

## Modern combat and menus

The Modern renderer moves enemies, missiles, gun rounds, particle effects and their shadows at the display rate. At 60 FPS there are about seven display frames per original game update. A new visit to an object slot captures a fresh start position even after a removal. The shape, radar and sight follow the same recorded movement. The scene stamp stays constant during steering redraws. Decisions, collision checks, spawning, firing and damage still use the original clock. This is presentation interpolation and can trail a simulation update by up to one interval.

After the contacts, the mesh packet includes a scene timestamp, one travel vector per contact, one per vertex and three vectors per visible effect pixel (screen location and colour, camera-relative endpoint, travel). Static vertices have zero displacement. Run `godot --headless --script ../tests/combat.gd` in the staged project and compare with the preceding targeting build using the same script with `-- baseline`.

Mode 8 reports menu state, completed wave, infected and uninfected area, bonus, continue flag and running score. Mode 9 reads the lander model for the title. Modern replaces the loading splash, start prompt and wave results. The original keyboard remapping and credits screens remain accessible. Run `godot --headless --script ../tests/panels.gd` to check the title sequence.

## Missile input and particle depth

During Modern flight the bridge records press edges for the current missile binding (M by default). It delivers at most one per original combat update. The game still checks ammunition, chooses a target and guides the missile. Switching out of Modern, pausing the guest or crashing clears queued presses.

The sparks renderer places additive quads at each tracked particle's camera-space depth and keeps depth testing enabled. Black shadow marks retain the original 2D path. Effects without tracking data use the lander depth.

From a staged game folder, run `godot --headless --script ../tests/missiles.gd` for brief taps, a held key and an empty magazine. Run `godot --audio-driver Dummy --script ../tests/exhaust.gd` with a graphical display to check occlusion against the hull.

## Radar coverage and end of game

The alpha channel of the map texture holds the original chart's coverage. Destruction at $64cea clears 8 by 8 cells of the 64 by 64 chart. Each cell spans four tiles per axis. The Modern radar reads the chart before contact plotting, so missing sectors stay dark while the separate contact layer remains available. The landing pad at (4,4) appears as a mint H, a pointer at the edge beyond range, or a ring around the ship within one tile.

Modern screen state 5 shows the last wave and score before the game resets its wave counter. Space advances at the original prompt. State 6 shows the high-score table, including the existing keyboard entry and competition numbers when applicable. Mode 10 reads the ten original score and name records. Run `godot --headless --script ../tests/game_over.gd` to check three launches, Game Over and the transition into scores.

## reVirus headset and patrol update

The launcher reads existing display preferences from the former Godot profile on first launch. The native data filename and extension symbols remain compatible. The original disk, bitplanes and saved cache are untouched. Amiga original and HD add a small prefix at presentation time.

The VR lander draws all nine faces from the same orientation used for aiming. Lift particles tracked through the gravity callback use their captured position and the rotating nozzle plane. The sprite radius is included in the clearance. The renderer suppresses repeated pixels belonging to the same tracked glow.

The purple square contacts can patrol without submitting a mesh at $62508. In Enhanced, $62c04 captures the same craft type used for the attack pass. In the contact packet bit 4 distinguishes an active patrol at the waiting altitude from an unspawned slot. The game continues to handle motion and hits. The pink cross represents another type starting in wave four.

## Combat presentation checks

Each scene carries its own contact positions, movement and callback types. This keeps the radar and sight aligned with the mesh during intermediate steering updates. Interpolation begins at the first completed PAL boundary after capture. VR uses closed craft meshes on both sides of the original near box. Enemy decisions, missile guidance and hit checks remain on the game clock.

From a staged game run `godot --headless --script /path/to/tests/missile_frames.gd -- 90 --look-test` for simulated headset timing. Omit --look-test for desktop. Repeat at 60, 120 and 144. From the repository run `python3 tests/distance.py /path/to/staged-game` to check eight moving contact types against the mesh in controlled waves. This compares positions and motion inside the view range. It does not measure hardware frame rate or visibility through scenery.

## Relative altitude on the Enhanced radar

In desktop and seated VR, a chevron points up when an alien is above the lander and down when below. The marker keeps its type, colour and bearing. At the rim or near the centre the chevron can move to the side to stay visible. Contacts within half a terrain tile of the lander's height and friendly missiles have no chevron. The comparison uses the displayed lander and interpolated enemy coordinates, independent of the headset pose.

Run `godot --script /path/to/tests/radar_altitude.gd` from a staged game. Append `-- --look-test` for a simulated headset. Set VIRUS_CAPTURE_DIR to an existing directory to capture a radar sample with controlled contacts.

## Enhanced anti-aliasing and scaling

Choose Desktop or VR before opening Settings. The launcher stores each view’s anti-aliasing and 3D resolution separately. Native resolution with 4× MSAA is the default. For distant detail try 4× MSAA plus SMAA at 100%, then 125% supersampling if GPU time allows. The 150% option draws 2.25 times as many pixels. Grass, water, shoreline and infection detail now fade or soften as they become smaller than a pixel.

FSR 1 presets use 85%, 75% or 67% of each output dimension and select Vulkan Forward+. SMAA without FSR uses Vulkan Mobile. Regular MSAA retains OpenGL desktop and Vulkan Mobile in VR. F10 on desktop only offers settings supported by the running renderer. Use the launcher to change renderer. Lower render scales may soften headset instruments.

Run tests/aa.gd from a staged game with a disposable user profile. To check native resolution with MSAA and SMAA in simulated VR, use `godot --rendering-method mobile --script /absolute/path/to/tests/aa.gd -- mobile 0 4 --look-test`.
