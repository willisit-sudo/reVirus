#include <cstdio>
#include <stdexcept>
#include "amiga_recomp/platform.hpp"
#include "blocks.hpp"
#include "port.hpp"
#include "replay.hpp"
#include "scene.hpp"

#if ARECOMP_WITH_SDL
#define SDL_MAIN_HANDLED
#include <SDL.h>
#endif

using namespace arecomp;

int main(int argc, char** argv) try {
    if (argc != 3 && argc != 4) throw std::runtime_error("expected payload and replay");
    GuestMemory memory;
    port::configure_memory(memory);
    if (!port::load_image(memory, argv[1])) return 1;
    RuntimeConfig config;
    config.unknown_target = UnknownTargetPolicy::Fatal;
    config.log_unknown_targets = false;
    Runtime runtime(memory, config);
    auto* chip = port::configure_chipset(memory, runtime);
    generated::install_blocks(runtime.blocks());
    runtime.watch_translated_code();
    port::install_hooks(runtime);
    M68kState cpu{};
    port::configure_cpu(cpu);
    // In this test only, keep a single active enemy on a controlled
    // approach through the original 20-tile boundary.
    const bool encounter = argc == 4;
    unsigned step=0;
    if (encounter) runtime.hooks().add(0x6249a,HookMode::Before,"test_encounter",
        [&](M68kState& state,Runtime& rt)->u32 {
            if (chip->frames_completed()>=510 && step<88) {
                const u32 slot=0xbd04;
                rt.write16(slot,rt.read16(0x107e)-768);
                rt.write16(slot+2,rt.read16(0x1080)-768);
                rt.write16(slot+4,rt.read16(0x1082)+22*256-int(step)*64);
                for (int offset=6;offset<=14;offset+=2) rt.write16(slot+offset,0);
                rt.write32(slot+16,0x626b0);
                ++step;
            }
            return state.pc;
        });
    SceneRenderer scene;
    scene.install(runtime);
    SceneRenderer shortView;
    shortView.enabled = true;
    shortView.distance = 0;
    shortView.install(runtime);
    SceneRenderer discrete;
    if (encounter) {
        discrete.enabled=true;
        discrete.smooth=false;
        discrete.install(runtime);
    }
    Replay replay(argv[2]);
    unsigned matched = 0, total = 0;
    std::vector<u32> last, lastDiscrete;
    unsigned discreteUpdates=0;
    unsigned distinct=0, repeats=0, visible=0, visibleNear=0, misses=0;
    scene.enabled = true;
    chip->set_frame_callback([&](const Framebuffer& frame) {
        const auto number = chip->frames_completed();
        replay.apply(number, *chip);
        const auto& hd = scene.render(frame, *chip, 768, 450);
        if (encounter && step>5 && step<86 && number<940) {
            const auto& plain = discrete.render(frame,*chip,768,450);
            if (&hd==&frame || &plain==&frame) throw std::runtime_error("missing encounter scene");
            // Compare the patch of sky containing the approaching cyan craft.
            auto crop = [](const Framebuffer& image) {
                std::vector<u32> pixels;
                for (int j=67;j<188;++j)
                    pixels.insert(pixels.end(),image.pixels.begin()+j*768+185,image.pixels.begin()+j*768+360);
                return pixels;
            };
            auto patch=crop(hd);
            auto baseline=crop(plain);
            if (baseline!=lastDiscrete) ++discreteUpdates;
            lastDiscrete=std::move(baseline);
            if (patch!=last) ++distinct;
            else ++repeats;
            unsigned cyan=0;
            for (auto c:patch) if ((c&0xffffff)==0x00ffff || (c&0xffffff)==0x009999) ++cyan;
            last=std::move(patch);
            if (!cyan) ++misses;
            else if (step<63 && scene.distantFaces) ++visible;
            else if (step>70) ++visibleNear;
        }
        if (number == 500) {
            const auto& old = shortView.render(frame,*chip,768,450);
            if (&old==&frame || &hd==&frame) throw std::runtime_error("missing comparison scene");
            int extra = 0;
            for (int y=0; y<450; ++y) for (int x=0; x<768; ++x) {
                const auto a=old.pixels[y*768+x], b=hd.pixels[y*768+x];
                if ((y<44 || (x<153 && y<144)) && a!=b)
                    throw std::runtime_error("view distance changed HUD");
                if (a==0xff000000u && b!=a && y>=200 && y<250) ++extra;
            }
            if (extra<12000) throw std::runtime_error("no extra landscape at the horizon");
            shortView.enabled = false;
        }
        if (number >= 500) {
            ++total;
            if (&hd != &frame) ++matched;
        }
        if (number == (encounter ? 900 : 1300)) cpu.halted = true;
    });
    runtime.run(cpu, 220000000);
    std::printf("Window-resolution gameplay frames: %u/%u\n", matched,total);
    if (!cpu.halted || total!=(encounter ? 401u : 801u) || matched!=total || runtime.stats().interpreter_fallbacks) return 1;
    if (encounter) {
        std::printf("Ship region changed on %u/%u refreshes, compared with %u without smoothing. "
                    "Far %u, near %u, missing %u.\n",
                    distinct,distinct+repeats,discreteUpdates,visible,visibleNear,misses);
        if (visible<100 || visibleNear<20 || misses || distinct<=discreteUpdates*2 ||
            scene.intermediateFrames<100) throw std::runtime_error("enemy range or motion regression");
        return 0;
    }
    const auto& src = chip->framebuffer();
    for (int width : {960, 1920, 1365}) {
        const int height = width*200/320;
        const auto& hd = scene.render(src,*chip,width,height);
        if (int(hd.width)!=width || int(hd.height)!=height)
            throw std::runtime_error("scene did not resize");
        unsigned detail = 0;
        for (int y=0; y<height; ++y) {
            for (int x=0; x<width; ++x) {
                int i = (2*x+1)*160/width, j = (2*y+1)*100/height;
                auto colour = hd.pixels[y*width+x];
                if ((j<16 || (i<64 && j<64)) && colour!=src.pixels[j*640+2*i])
                    throw std::runtime_error("HUD changed");
                if (j>64 && x && (2*x-1)*160/width==i && colour!=hd.pixels[y*width+x-1])
                    ++detail;
            }
        }
        if (detail<100) throw std::runtime_error("no subpixel detail in 3D view");
    }
    scene.enabled = false;
    if (&scene.render(src,*chip,1280,750)!=&src)
        throw std::runtime_error("original frame not preserved");
#if ARECOMP_WITH_SDL
    SDL_SetMainReady();
    PlatformConfig options;
    options.toggle_render = [&] { scene.enabled = !scene.enabled; };
    bool hd_shown = false;
    options.render = [&](const Framebuffer& frame,int w,int h) -> const Framebuffer& {
        const auto& image = scene.render(frame,*chip,w,h);
        hd_shown = &image != &frame;
        return image;
    };
    auto platform = create_platform(options);
    if (!platform->is_visible()) throw std::runtime_error("SDL dummy window failed");
    platform->present(src);
    for (bool expected : {true,false}) {
        SDL_Event e{};
        e.type = SDL_KEYDOWN;
        e.key.keysym.scancode = SDL_SCANCODE_F12;
        SDL_PushEvent(&e);
        e.key.repeat = 1;
        SDL_PushEvent(&e);
        e.type = SDL_KEYUP;
        e.key.repeat = 0;
        SDL_PushEvent(&e);
        platform->poll(*chip);
        platform->present(src);
        if (hd_shown!=expected) throw std::runtime_error("F12 toggle failed");
    }
#endif
    return 0;
} catch (const FatalError& e) {
    std::fprintf(stderr,"%s at $%08x\n",e.reason,e.address);
    return 1;
} catch (const std::exception& e) {
    std::fprintf(stderr,"%s\n",e.what());
    return 1;
}
