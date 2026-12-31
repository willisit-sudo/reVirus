#include <cstdio>
#include <fstream>
#include <iterator>
#include <limits>
#include <stdexcept>
#include <vector>
#include "amiga_recomp/runtime.hpp"
#include "blocks.hpp"

using namespace arecomp;

class InterruptAfterCompare final : public HardwareModel {
public:
    void run_until(MasterTick time) override { now_ = time; }
    u8 pending_interrupt_level() const override { return now_ >= 8 && !acknowledged_ ? 3 : 0; }
    u32 acknowledge_interrupt(u8 level) override {
        acknowledged_ = true;
        return 24 + level;
    }
    MasterTick next_event_time() const override {
        return acknowledged_ ? std::numeric_limits<MasterTick>::max() : 8;
    }
private:
    MasterTick now_ = 0;
    bool acknowledged_ = false;
};

int main(int argc, char** argv) try {
    if (argc != 2) throw std::runtime_error("pass the recovered Virus payload");
    std::ifstream file(argv[1], std::ios::binary);
    const std::vector<u8> payload((std::istreambuf_iterator<char>(file)), {});
    if (payload.empty()) throw std::runtime_error("cannot read Virus payload");
    for (u32 value : {0u, 0x27ffu, 0x2800u, 0x2801u, 0xd800u, 0xffffu}) {
        GuestMemory memory;
        memory.add_ram(0, 0x80000, RegionKind::Chip, PERM_RWX);
        if (!memory.load(0x1000, payload.data(), payload.size()))
            throw std::runtime_error("payload does not fit");
        memory.write32(0x6c, 0x6073e);  // level-3 vector to the game's RTE
        RuntimeConfig config;
        config.unknown_target = UnknownTargetPolicy::Fatal;
        Runtime runtime(memory, config);
        generated::install_blocks(runtime.blocks());
        if (!runtime.blocks().find(0x66794))
            throw FatalError{"missing native interrupt resume entry", 0x66794};
        InterruptAfterCompare interrupt;
        runtime.set_hardware(&interrupt);
        M68kState cpu;
        cpu.pc = 0x66790;
        cpu.a[7] = 0x7fe00;
        cpu.set_sr(0x2000);
        cpu.d[5] = value;
        runtime.step_block(cpu);
        if (cpu.pc != 0x6073e || memory.read32(cpu.a[7] + 2) != 0x66794)
            throw std::runtime_error("interrupt did not save the reported resume address");
        runtime.step_block(cpu);
        if (cpu.pc != 0x66794 || cpu.a[7] != 0x7fe00 || cpu.int_mask != 0 ||
            runtime.stats().interrupts_taken != 1)
            throw std::runtime_error("RTE did not restore the interrupted PC and stack");
        runtime.step_block(cpu);
        const u32 expected = value >= 0x2800 ? 0x6679a : 0x66796;
        if (cpu.pc != expected || runtime.stats().interpreter_fallbacks != 0)
            throw std::runtime_error("native branch after interrupt resumed incorrectly");
    }
    std::puts("Verified interrupt and RTE resumption at 0x66794 for both branch outcomes");
} catch (const FatalError& error) {
    std::fprintf(stderr, "%s at $%08x\n", error.reason, error.address);
    return 1;
} catch (const std::exception& error) {
    std::fprintf(stderr, "%s\n", error.what());
    return 1;
}
