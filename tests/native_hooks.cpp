#include <cstdio>
#include <random>
#include <stdexcept>
#include "amiga_recomp/interpreter.hpp"
#include "hooks.hpp"

using namespace arecomp;

int main() {
    GuestMemory memory;
    memory.add_ram(0, 0x80000, RegionKind::Chip, PERM_RWX);
    Runtime native(memory), reference(memory);
    patch::install(native);
    std::mt19937 random(0x56495255);
    struct Variant { u32 address; u16 opcode; u16 operand; };
    const Variant variants[] = {
        {0x6577a, 0xee81, 0}, {0x6577a, 0xec81, 0}, {0x6577a, 0xea81, 0},
        {0x6577c, 0x4441, 0}, {0x6577c, 0x4e71, 0},
        {0x65780, 0x4441, 0}, {0x65780, 0x4e71, 0},
        {0x65782, 0x0641, 0x520}, {0x65782, 0x0641, 0x700}, {0x65782, 0x0641, 0x600},
        {0x65850, 0xbc7c, 0x900}, {0x65850, 0xbc7c, 0xa00},
    };
    unsigned checked = 0;
    for (const auto& variant : variants) {
        memory.write16(variant.address, variant.opcode);
        memory.write16(variant.address + 2, variant.operand);
        const auto* hooks = native.hooks().at(variant.address);
        if (!hooks || hooks->size() != 1) throw std::runtime_error("native hook missing");
        for (unsigned i = 0; i < 1000; ++i) {
            M68kState expected;
            expected.pc = variant.address;
            for (auto& value : expected.d) value = random();
            for (auto& value : expected.a) value = random();
            expected.set_ccr(static_cast<u8>(random()));
            M68kState actual = expected;
            const u32 next_native = hooks->front()->fn(actual, native);
            const u32 next_reference = interpret_block(expected, reference);
            if (next_native != next_reference || actual.sr() != expected.sr() ||
                actual.cycles != expected.cycles) throw std::runtime_error("hook state mismatch");
            for (unsigned reg = 0; reg < 8; ++reg) {
                if (actual.d[reg] != expected.d[reg] || actual.a[reg] != expected.a[reg])
                    throw std::runtime_error("hook register mismatch");
            }
            ++checked;
        }
    }
    memory.write16(0x6577a, 0x4e71);
    bool rejected = false;
    try {
        M68kState cpu;
        native.hooks().at(0x6577a)->front()->fn(cpu, native);
    } catch (const FatalError&) { rejected = true; }
    if (!rejected) throw std::runtime_error("unexpected variant was accepted");
    std::printf("Verified %u native terrain instruction cases against the interpreter\n", checked);
}
