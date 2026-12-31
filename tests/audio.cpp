#include <algorithm>
#include <cstdio>
#include <stdexcept>
#include <vector>
#include "amiga_recomp/chipset.hpp"

using namespace arecomp;

struct Machine {
    GuestMemory memory;
    Runtime runtime;
    Chipset chipset;
    std::vector<s16> left, right;
    Machine(VideoStandard standard = VideoStandard::Pal)
        : runtime(memory), chipset(memory, runtime, ChipsetConfig{.standard = standard}) {
        memory.add_ram(0, 0x80000, RegionKind::Chip, PERM_RWX);
        chipset.map(memory);
        chipset.set_audio_callback([this](s16 l, s16 r) { left.push_back(l); right.push_back(r); });
    }
    void setup(unsigned channel, u16 period, u16 volume = 64) {
        memory.write16(0x2000, 0x1020);
        memory.write16(0x2002, 0xf0e0);
        const u32 base = 0xdff0a0 + channel * 16;
        memory.write32(base, 0x2000);
        memory.write16(base + 4, 2);
        memory.write16(base + 6, period);
        memory.write16(base + 8, volume);
        memory.write16(0xdff096, static_cast<u16>(0x8200 | (1 << channel)));
    }
};

void require(bool condition, const char* error) {
    if (!condition) throw std::runtime_error(error);
}

int main(int argc, char** argv) {
    for (unsigned channel = 0; channel < 4; ++channel) {
        for (u16 period : {u16(1000), u16(1001)}) {
            Machine m;
            m.setup(channel, period);
            m.chipset.run_until(9600);
            const bool is_left = channel == 0 || channel == 3;
            const auto& active = is_left ? m.left : m.right;
            const auto& silent = is_left ? m.right : m.left;
            require(active.size() > 61, "not enough output samples");
            require(active[20] == 2048 && active[33] == 4096 &&
                    active[47] == -2048 && active[60] == -4096,
                    "DMA did not play both bytes of successive words in order");
            require(std::all_of(silent.begin(), silent.end(), [](s16 x) { return x == 0; }),
                    "channel routed to wrong stereo side");
            m.memory.write16(0xdff096, static_cast<u16>(1 << channel));
            m.chipset.run_until(14000);
            require((is_left ? m.left : m.right).back() == 0, "DMA stop did not silence channel");
        }
    }
    Machine rate;
    rate.chipset.run_until(kCpuClockPal);
    require(rate.left.size() == 48000, "PAL output rate differs from 48 kHz");
    Machine ntsc(VideoStandard::Ntsc);
    ntsc.chipset.run_until(kCpuClockNtsc);
    require(ntsc.left.size() == 48000, "NTSC output rate differs from 48 kHz");
    Machine volume;
    volume.setup(0, 1000, 127);
    volume.chipset.run_until(4000);
    require(volume.left[20] == 2048, "volume above 64 did not saturate");
    Machine interrupt;
    interrupt.setup(0, 1000);
    interrupt.chipset.run_until(2);
    require((interrupt.memory.read16(0xdff01e) & 0x80) != 0, "DMA start interrupt missing");
    interrupt.memory.write16(0xdff09c, 0x80);
    interrupt.chipset.run_until(7998);
    require((interrupt.memory.read16(0xdff01e) & 0x80) == 0, "audio loop interrupt occurred early");
    interrupt.chipset.run_until(8000);
    require((interrupt.memory.read16(0xdff01e) & 0x80) != 0, "audio loop interrupt missing");
    Machine long_buffer;
    long_buffer.setup(0, 1000);
    long_buffer.memory.write16(0xdff0a4, 0);
    long_buffer.chipset.run_until(2);
    long_buffer.memory.write16(0xdff09c, 0x80);
    long_buffer.chipset.run_until(8000);
    require((long_buffer.memory.read16(0xdff01e) & 0x80) == 0,
            "zero audio length did not represent 65536 words");
    if (argc > 1) {
        Machine original;
        original.setup(0, 1001);
        original.chipset.run_until(3500);
        require(original.chipset.save_state(argv[1]), "cannot save audio state");
        Machine restored;
        restored.memory.write16(0x2000, 0x1020);
        restored.memory.write16(0x2002, 0xf0e0);
        require(restored.chipset.load_state(argv[1]), "cannot restore audio state");
        const auto offset = original.left.size();
        original.chipset.run_until(11500);
        restored.chipset.run_until(8000);
        require(std::vector<s16>(original.left.begin() + offset, original.left.end()) == restored.left,
                "restored audio differs mid-word or mid-output interval");
        require(std::vector<s16>(original.right.begin() + offset, original.right.end()) == restored.right,
                "restored stereo side differs");
        std::remove(argv[1]);
    }
    std::puts("Verified stereo routing, even/odd sample periods, volume, DMA stop, interrupts and 48 kHz output");
}
