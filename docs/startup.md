# Amiga Virus startup

The supplied OFS disk contains S/startup-sequence (which invokes Virus) and a single-hunk VIRUS executable. Start any trace by booting the disk itself. The disk has executable boot-block bytes, so launching VIRUS from a separate Workbench session is a second test.

| Code offset | Instruction or effect |
| --- | --- |
| 0x0000 | BSR.W to offset 0x0182 |
| 0x0004 | Writes 0x7fff to INTENA at 0xdff09a |
| 0x000c | Writes 0x7fff to DMACON at 0xdff096 |
| 0x0014 | Loads ExecBase from address 4 and calls its vector at -150 |
| 0x001e | Sets SP to 0x7fe00 |
| 0x0024 | Forms a PC-relative source pointer and sets A1 to 0x0200 |
| 0x002e | Copies words while looking for marker 0x5052 |
| 0x003c | Jumps to absolute address 0x0200 |

Use a 68000 A500 configuration as the initial test. Confirm the actual boot and launch paths. Break at 0x0200 and log registers, memory writes, and the next transfer of control. Check whether that code prepares another executable region. Capture the final game entry, target memory range, and necessary startup state before authoring an amiga-recomp manifest. These offsets come from the static executable and the path has not been traced live.

## Second-stage loader

The copy source is code offset 0x04ae. The word 0x5052 at 0x050a is the first matching marker on a word boundary and is part of the ASCII bytes PROG. At 0x0200, the copied routine calls 0x020a and then jumps to 0x1000. The routine at 0x020a decodes a byte stream from 0x573d8 into 0x1000. Ordinary bytes copy directly. Escape 0xb2 followed by 0 emits a literal 0xb2, followed by 1 ends the stream, and other counts repeat the next byte. The preceding loader references the bytes immediately after PROG at code offset 0x050e and the address 0x573d8. Set a second breakpoint at 0x1000 and record the bytes written there and the CPU state before execution. These targets are decoded from the supplied executable and remain to be verified live.

## FS-UAE boot confirmation

The supplied ADF boots into Virus on the A500 configuration, as verified by the user. The seven-game menu text is present in the first 1,024 bytes of this same ADF, labelled DEFJAM and CCS Compact Disk No 10. The seven names in the menu do not appear in the filesystem directory. The startup sequence invokes VIRUS. This is consistent with a reused menu boot block on a disk containing Virus. Trace the loaded VIRUS executable rather than the menu when locating the game payload.

## Recovered payload

The original first decompressor ran under Unicorn's M68000 CPU model from synthetic address 0x100042 until its return at 0x100144. It produced 164,907 bytes at 0x573d8. The original second routine then ran at 0x0200 until its jump to 0x1000, producing 423,936 bytes covering [0x1000, 0x68800). A separate Python RLE decoder produces identical output.

Payload SHA-256 is `e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4`. The instruction at 0x1000 is `jmp 0x63ec8`. Recovery does not require a Kickstart ROM. The CPU emulation used for bounded decompression does not model the full Amiga.

At 0x63ec8 the game sets display buffer addresses to 0x70000 and 0x78000. It patches two Copper lists at 0x3ca1e and 0x3ca42 with bitplane pointers spaced by 0x1f40 bytes. It sets SP to 0x4b546, calls 0x5821e and 0x606b8, then writes display and DMA registers. `BPLCON0=0x4200` selects four bitplanes. These are useful presentation landmarks, with no conclusion yet about the palette used throughout the game.

The startup code contains a write to address 0xaaaaaaaa at 0x64050. This may deliberately be an ignored bus write on the original machine, and needs checking against the runtime's unmapped-memory behavior.

The branch to 0x65ce4 at 0x64120 and loop at 0x64204 are candidates for title/gameplay flow analysis. Their behavior has not yet been validated against a live Amiga trace.
