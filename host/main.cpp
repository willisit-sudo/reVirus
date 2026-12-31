// Entry point for this port. Written once by arecomp; edit freely.

#include <cstdio>
#include <cstdlib>
#include <chrono>
#include <thread>
#include "amiga_recomp/memdump.hpp"
#include <string>

#include "amiga_recomp/platform.hpp"
#include "amiga_recomp/ppm.hpp"
#include "amiga_recomp/runtime.hpp"
#include "blocks.hpp"
#include "port.hpp"
#include "audio_output.hpp"
#include "replay.hpp"
#include "scene.hpp"

#if ARECOMP_ENABLE_INTERPRETER
#include "amiga_recomp/interpreter.hpp"
#endif

struct ValidationCheckpoint {};

int main(int argc, char** argv) try {
    using namespace arecomp;

    const std::string image = argc > 1 ? argv[1] : "virus-payload.bin";

    M68kState cpu;
    GuestMemory memory(0x00ffffff);
    port::configure_memory(memory);
    port::configure_harness(memory, cpu);
    if (!port::load_image(memory, image)) {
        std::fprintf(stderr,
                     "%s: cannot load game image '%s'.\n"
                     "This port ships no game data; supply your own.\n",
                     port::kName, image.c_str());
        return 1;
    }

    RuntimeConfig config;
    config.log_unknown_targets = ARECOMP_ENABLE_INTERPRETER != 0;
    // ARECOMP_INTERPRET=1 runs the guest through the reference
    // interpreter instead of the compiled blocks. The two must
    // produce identical state; comparing them is how a translation
    // bug is caught on real game code.
    config.force_interpreter = std::getenv("ARECOMP_INTERPRET") != nullptr;
    // ARECOMP_DIGEST=N prints a running digest of guest state
    // every N blocks. Diffing the digests of a compiled run
    // against an interpreted one gives the first block where
    // the two part company.
    if (const char* digest = std::getenv("ARECOMP_DIGEST"))
        config.digest_interval = std::strtoull(digest, nullptr, 0);
#if ARECOMP_ENABLE_INTERPRETER
    config.unknown_target = UnknownTargetPolicy::Interpret;
#else
    config.unknown_target = UnknownTargetPolicy::Fatal;
#endif

    Runtime runtime(memory, config);
#if ARECOMP_ENABLE_INTERPRETER
    runtime.set_interpreter(&interpret_block);
#endif

    // The custom chips, if this port has them.
    Chipset* chipset = port::configure_chipset(memory, runtime);
    // A disk-booting port also puts the image in the drive, so the
    // game's own loader can read it exactly as it would a real one.
    // The disk comes from the manifest, not from argv[1]: a
    // snapshot port boots from a memory image but still needs the
    // real disk in the drive.
    if (chipset && port::insert_disk(*chipset, port::kDiskImage))
        std::printf("%s: disk inserted\n", port::kName);

    generated::install_blocks(runtime.blocks());
    // Watch the pages those blocks were translated from. If the
    // game writes over its own code the blocks are dropped and the
    // interpreter takes over there, reading memory as it now is.
    runtime.watch_translated_code();
    port::install_hooks(runtime);

    port::configure_cpu(cpu);

    // An optional cycle budget, so a port that hangs during
    // bring-up stops instead of spinning forever.
    const unsigned long long budget =
        argc > 3 ? std::strtoull(argv[3], nullptr, 0) : 0ull;
    // Presentation. With SDL compiled in this opens a window; without
    // it the backend is headless and the loop below still terminates
    // on the cycle budget, so the same source works either way.
    SceneRenderer scene;
    if (const char* option = std::getenv("VIRUS_SMOOTH")) scene.smooth = std::string(option)!="0";
    if (const char* distance = std::getenv("VIRUS_VIEW_DISTANCE")) {
        char* end = nullptr;
        const long tiles = std::strtol(distance,&end,10);
        if (end==distance || *end || (tiles!=0 && (tiles<20 || tiles>120))) {
            std::fprintf(stderr,"VIRUS_VIEW_DISTANCE expects 0 or 20 through 120 tiles\n");
            return 2;
        }
        scene.distance = int(tiles);
    }
    const char* mode = std::getenv("VIRUS_RENDER");
    scene.enabled = mode && std::string(mode) == "hd";
    if (chipset && (!budget || scene.enabled)) scene.install(runtime);
    PlatformConfig platform_config;
    platform_config.toggle_render = [&scene] {
        scene.enabled = !scene.enabled;
        std::fprintf(stderr, "[video] %s\n", scene.enabled ? "Window-resolution 3D" : "Original");
    };
    platform_config.render = [&](const Framebuffer& source, int w, int h) -> const Framebuffer& {
        return scene.render(source, *chipset, w, h);
    };
    platform_config.title = std::string(port::kName) + "   |   F12  Original / HD     F11  Fullscreen";
    std::unique_ptr<Platform> platform;
    if (budget == 0) {
        platform = create_platform(platform_config);
        if (!platform->is_visible()) {
            std::fprintf(stderr, "[platform] cannot open a window; use a cycle budget for headless runs\n");
            return 1;
        }
    }
    Replay replay(std::getenv("VIRUS_REPLAY"));
    AudioOutput audio(platform.get(), std::getenv("VIRUS_AUDIO_CAPTURE"));
    if (chipset) {
        chipset->set_audio_callback([&audio](s16 left, s16 right) { audio.sample(left, right); });
        Platform* view = platform.get();
        chipset->set_frame_callback(
            [view, chipset, &cpu, &replay](const Framebuffer& frame) {
                if (view) view->present(frame);
                replay.apply(chipset->frames_completed(), *chipset);
                if (const char* stop = std::getenv("VIRUS_STOP_FRAME")) {
                    if (chipset->frames_completed() >= std::strtoull(stop, nullptr, 0))
                        cpu.halted = true;
                }
                if (std::getenv("VIRUS_TEST_START")) {
                    const auto number = chipset->frames_completed();
                    if (number == 100) chipset->set_key(0x40, true);
                    if (number == 102) chipset->set_key(0x40, false);
                }
            });
    }

    const char* checkpoint = std::getenv("VIRUS_CHECKPOINT_FRAME");
    // Validation only. Select a wave when the original initializer runs.
    const char* wave = std::getenv("VIRUS_TEST_WAVE");
    if (budget && checkpoint && wave) {
        char* end = nullptr;
        const auto index = std::strtoul(wave, &end, 10);
        if (end == wave || *end || index > 15) return 2;
        runtime.hooks().add(0x61e24, HookMode::Before, "validation_wave",
            [index](M68kState& state, Runtime& rt) -> u32 {
                if ((state.d[0] & 0xffff) == 0) {
                    state.d[0] = static_cast<u32>(index);
                    rt.write16(0xca00, static_cast<u16>(index));
                }
                return state.pc;
            });
    }
    bool checkpoint_reached = false;
    if (checkpoint && chipset) {
        const auto after_frame = std::strtoull(checkpoint, nullptr, 0);
        // Stop before the same original main-loop instruction in both engines.
        runtime.hooks().add(0x64204, HookMode::Before, "validation_checkpoint",
            [chipset, after_frame](M68kState& state, Runtime&) -> u32 {
                if (chipset->frames_completed() >= after_frame) throw ValidationCheckpoint{};
                return state.pc;
            });
    }

    try {
        if (chipset && platform && platform->is_visible()) {
            // Interactive: advance one frame of guest time, then pump
            // host events, so input latency is one frame rather than
            // however long the whole run takes.
            const uint64_t frame_cycles = kCpuClockPal / 50;
            auto deadline = std::chrono::steady_clock::now();
            while (!cpu.halted && !platform->should_quit()) {
                const auto start_cycles = cpu.cycles;
                runtime.run(cpu, frame_cycles);
                if (!platform->poll(*chipset)) break;
                deadline += std::chrono::nanoseconds(
                    (cpu.cycles - start_cycles) * 1000000000ull / kCpuClockPal);
                std::this_thread::sleep_until(deadline);
            }
        } else {
            runtime.run(cpu, budget);
        }
    
    } catch (const ValidationCheckpoint&) {
        checkpoint_reached = true;
        cpu.halted = true;
    }
    audio.finish();
    if (scene.enabled && platform) std::printf("  interpolated frames  : %u\n", scene.intermediateFrames);
    std::printf("  audio frames         : %llu\n", (unsigned long long)audio.frames());
    if (const char* prefix = std::getenv("VIRUS_DUMP_STATE")) {
        dump_memory(memory, 0, 0x80000, std::string(prefix) + ".ram");
        dump_cpu_state(cpu, std::string(prefix) + ".cpu");
        if (chipset) chipset->save_state(std::string(prefix) + ".chipset");
    }
    std::printf("%s: stopped at $%08x after %llu cycles\n", port::kName,
                cpu.pc, (unsigned long long)cpu.cycles);
    std::printf("  blocks executed      : %llu\n",
                (unsigned long long)runtime.stats().blocks_executed);
    std::printf("  interpreter fallbacks: %llu\n",
                (unsigned long long)runtime.stats().interpreter_fallbacks);
    if (chipset) {
        std::printf("  frames rendered      : %llu\n",
                    (unsigned long long)chipset->frames_completed());
        std::printf("  display              : %ux%u\n",
                    chipset->framebuffer().width,
                    chipset->framebuffer().height);
        // A screenshot of the last frame, so a port can be checked
        // without a windowing backend.
        if (argc > 2 && scene.enabled) {
            int w = 1365, h = 800;
            if (const char* size = std::getenv("VIRUS_HD_SIZE")) {
                if (std::sscanf(size, "%dx%d", &w, &h) != 2 || w < 1 || h < 1 || w > 8192 || h > 8192)
                    return 2;
            }
            const auto& output = scene.render(chipset->framebuffer(), *chipset, w, h);
            if (&output == &chipset->framebuffer()) {
                std::fprintf(stderr, "[video] no matching gameplay scene\n");
                return 2;
            }
            std::printf("  distant craft faces  : %u\n", scene.distantFaces);
            if (!write_ppm(output, argv[2])) return 2;
            std::printf("  HD scene             : %ux%u\n", output.width, output.height);
        } else if (argc > 2 && write_ppm_scaled(chipset->framebuffer(), argv[2], 1, 2))
            std::printf("  wrote %s\n", argv[2]);
    }
    return checkpoint && !checkpoint_reached ? 2 : 0;
} catch (const arecomp::FatalError& error) {
    std::fprintf(stderr, "[fatal] %s at $%08x\n", error.reason, error.address);
    return 2;
} catch (const std::exception& error) {
    std::fprintf(stderr, "[fatal] %s\n", error.what());
    return 2;
}
