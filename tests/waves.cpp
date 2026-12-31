#include <cstdio>
#include <fstream>
#include <iterator>
#include <stdexcept>
#include <vector>
#include "amiga_recomp/runtime.hpp"
#include "blocks.hpp"

using namespace arecomp;

int main(int argc, char** argv) try {
    if (argc != 2) throw std::runtime_error("pass the recovered Virus payload");
    std::ifstream file(argv[1], std::ios::binary);
    const std::vector<u8> payload((std::istreambuf_iterator<char>(file)), {});
    GuestMemory memory;
    memory.add_ram(0, 0x80000, RegionKind::Chip, PERM_RWX);
    if (payload.size() != 0x67800 || !memory.load(0x1000, payload.data(), payload.size()))
        throw std::runtime_error("cannot load Virus payload");
    RuntimeConfig config;
    config.unknown_target = UnknownTargetPolicy::Fatal;
    Runtime runtime(memory, config);
    generated::install_blocks(runtime.blocks());
    for (u32 wave = 0; wave < 16; ++wave) {
        // Stop just after spawning, before terrain generation or rendering.
        M68kState cpu{};
        cpu.pc = 0x61e24;
        cpu.a[7] = 0x7fe00;
        cpu.set_sr(0x2000);
        cpu.d[0] = wave;
        for (int step = 0; step < 10000 && cpu.pc != 0x61ed4; ++step)
            runtime.step_block(cpu);
        if (cpu.pc != 0x61ed4 || runtime.stats().interpreter_fallbacks)
            throw std::runtime_error("wave setup did not complete natively");
        u32 object = 0xbd04;
        u32 row = memory.read32(0x61de4 + wave * 4);
        for (; memory.read32(row); row += 20) {
            const u32 callback = memory.read32(row + 16);
            if (!runtime.blocks().find(callback))
                throw FatalError{"missing wave callback", callback};
            const u32 count = memory.read32(row);
            if (count > 128) throw std::runtime_error("invalid spawn count");
            for (u32 n = 0; n < count; ++n, object += 20)
                if (memory.read32(object + 16) != callback)
                    throw std::runtime_error("unexpected object callback");
        }
        if (memory.read32(0x102e) != object || memory.read16(0xc9ee) != (object - 0xbd04) / 20)
            throw std::runtime_error("wrong wave population");
    }
    std::puts("All 16 wave indices spawn the expected objects with native callbacks");
} catch (const FatalError& error) {
    std::fprintf(stderr, "%s at $%08x\n", error.reason, error.address);
    return 1;
} catch (const std::exception& error) {
    std::fprintf(stderr, "%s\n", error.what());
    return 1;
}
