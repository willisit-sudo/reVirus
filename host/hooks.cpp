// Virus changes these five instructions when selecting a terrain mode.
// Each native hook executes one original instruction using its current
// operand bytes. Known opcode variants are checked before execution.
#include "hooks.hpp"
#include "amiga_recomp/recomp_prelude.hpp"

namespace patch {
using namespace arecomp;
using namespace arecomp::sem;

namespace {
void require_opcode(bool valid, u32 address) {
    if (!valid) throw FatalError{"unexpected Virus terrain instruction", address};
}

u32 terrain_shift(M68kState& cpu, Runtime& rt) {
    constexpr u32 address = 0x6577a;
    const u16 opcode = rt.memory().peek16(address);
    require_opcode(opcode == 0xee81 || opcode == 0xec81 || opcode == 0xea81, address);
    const unsigned count = (opcode >> 9) & 7;
    ARECOMP_INSN(address);
    cpu.d[1] = asr32(cpu, cpu.d[1], count);
    ARECOMP_ADVANCE(8, address + 2);
    return address + 2;
}

u32 terrain_negate(M68kState& cpu, Runtime& rt, u32 address) {
    const u16 opcode = rt.memory().peek16(address);
    require_opcode(opcode == 0x4441 || opcode == 0x4e71, address);
    ARECOMP_INSN(address);
    if (opcode == 0x4441)
        cpu.d[1] = replace_lo16(cpu.d[1], static_cast<u16>(neg16(cpu, cpu.d[1])));
    ARECOMP_ADVANCE(4, address + 2);
    return address + 2;
}

u32 terrain_offset(M68kState& cpu, Runtime& rt) {
    constexpr u32 address = 0x65782;
    require_opcode(rt.memory().peek16(address) == 0x0641, address);
    const u16 offset = rt.memory().peek16(address + 2);
    require_opcode(offset == 0x520 || offset == 0x700 || offset == 0x600, address);
    ARECOMP_INSN(address);
    cpu.d[1] = replace_lo16(cpu.d[1], static_cast<u16>(add16(cpu, cpu.d[1], offset)));
    ARECOMP_ADVANCE(8, address + 4);
    return address + 4;
}

u32 terrain_limit(M68kState& cpu, Runtime& rt) {
    constexpr u32 address = 0x65850;
    require_opcode(rt.memory().peek16(address) == 0xbc7c, address);
    const u16 limit = rt.memory().peek16(address + 2);
    require_opcode(limit == 0x900 || limit == 0xa00, address);
    ARECOMP_INSN(address);
    cmp16(cpu, cpu.d[6], limit);
    ARECOMP_ADVANCE(8, address + 4);
    return address + 4;
}
} // namespace

void install(Runtime& runtime) {
    // Reference runs execute the original instruction bytes independently.
    if (runtime.config().force_interpreter) return;
    runtime.hooks().add(0x6577a, HookMode::Replace, "terrain_shift", terrain_shift);
    runtime.hooks().add(0x6577c, HookMode::Replace, "terrain_negate",
        [](M68kState& cpu, Runtime& rt) { return terrain_negate(cpu, rt, 0x6577c); });
    runtime.hooks().add(0x65780, HookMode::Replace, "terrain_reflect",
        [](M68kState& cpu, Runtime& rt) { return terrain_negate(cpu, rt, 0x65780); });
    runtime.hooks().add(0x65782, HookMode::Replace, "terrain_offset", terrain_offset);
    runtime.hooks().add(0x65850, HookMode::Replace, "terrain_limit", terrain_limit);
}
} // namespace patch
