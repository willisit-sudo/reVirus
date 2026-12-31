"""Recover the supplied Virus disk's payload using its original 68000 loaders.

Requires Python 3 and unicorn==2.1.4. Outputs contain locally supplied game data.
Usage: python recover-virus.py Virus.adf OUTPUT_DIRECTORY
"""
import argparse
import hashlib
import json
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_M68K, UC_MODE_BIG_ENDIAN
from unicorn.m68k_const import (
    UC_CPU_M68K_M68000, UC_M68K_REG_A2, UC_M68K_REG_A3,
    UC_M68K_REG_A7, UC_M68K_REG_PC,
)

DISK_HASH = 'cd622fbcdde54f51f4132d7dae360cf08628df545f4c24bbfb89b9e294808d9a'
EXE_HASH = '5b59ce1167986250c130a17473c925d1c557fbd48c4fb0b263239fdb29be5d79'
PAYLOAD_HASH = 'e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def machine():
    cpu = Uc(UC_ARCH_M68K, UC_MODE_BIG_ENDIAN)
    cpu.ctl_set_cpu_model(UC_CPU_M68K_M68000)
    cpu.mem_map(0, 0x200000)
    cpu.mem_map(0xdff000, 0x1000)
    cpu.reg_write(UC_M68K_REG_A7, 0x7fe00)
    return cpu


def run_to(cpu, start, end):
    cpu.emu_start(start, end, timeout=10_000_000, count=15_000_000)
    if cpu.reg_read(UC_M68K_REG_PC) != end:
        raise ValueError('Loader did not reach the expected endpoint within its budget')


def decode_rle(stream):
    output = bytearray()
    position = 0
    while position < len(stream):
        value = stream[position]
        position += 1
        if value != 0xb2:
            output.append(value)
            continue
        count = stream[position]
        position += 1
        if count == 1:
            if position != len(stream):
                raise ValueError('Unexpected trailing bytes in RLE stream')
            return bytes(output)
        if count == 0:
            output.append(0xb2)
        else:
            output.extend([stream[position]] * count)
            position += 1
    raise ValueError('RLE stream has no terminator')


def recover(disk):
    if digest(disk) != DISK_HASH:
        raise ValueError('Unsupported disk revision')
    read_long = lambda offset: struct.unpack_from('>I', disk, offset)[0]
    sector = read_long(885 * 512 + 16)
    pieces = []
    visited = set()
    while sector:
        if sector in visited or not 2 <= sector < 1760:
            raise ValueError('Invalid OFS sector chain')
        visited.add(sector)
        offset = sector * 512
        size = read_long(offset + 12)
        if size > 488:
            raise ValueError('Invalid OFS data size')
        pieces.append(disk[offset + 24:offset + 24 + size])
        sector = read_long(offset + 16)
    executable = b''.join(pieces)
    if digest(executable) != EXE_HASH:
        raise ValueError('Executable checksum mismatch')
    code = executable[32:-4]
    cpu = machine()
    # A synthetic address holds the position-independent loader. The actual
    # AmigaDOS load address is not required for this bounded recovery step.
    cpu.mem_write(0x100000, code)
    run_to(cpu, 0x100042, 0x100144)
    if cpu.reg_read(UC_M68K_REG_A2) != 0x573d8:
        raise ValueError('First-stage output pointer mismatch')
    stream = bytes(cpu.mem_read(0x573d8, 0x2842b))
    cpu = machine()
    cpu.mem_write(0x200, code[0x4ae:0x50a])
    cpu.mem_write(0x573d8, stream)
    run_to(cpu, 0x200, 0x1000)
    if cpu.reg_read(UC_M68K_REG_A3) != 0x68800:
        raise ValueError('Second-stage output pointer mismatch')
    payload = bytes(cpu.mem_read(0x1000, 0x67800))
    if payload != decode_rle(stream):
        raise ValueError('Independent RLE decoder differs from original 68000 routine')
    if digest(payload) != PAYLOAD_HASH:
        raise ValueError('Payload checksum mismatch')
    if payload[:6] != bytes.fromhex('4ef900063ec8'):
        raise ValueError('Unexpected payload entry instruction')
    return payload


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('disk', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    payload = recover(args.disk.read_bytes())
    args.output.mkdir(parents=True, exist_ok=True)
    destination = args.output / 'virus-payload.bin'
    with destination.open('xb') as file:
        file.write(payload)
    report = {
        'disk_sha256': DISK_HASH, 'payload_sha256': digest(payload),
        'payload_bytes': len(payload), 'load_address': '0x1000',
        'end_address_exclusive': '0x68800', 'entry_jump_target': '0x63ec8',
        'validation': 'Original loader CPU execution and independent RLE decoder agree',
        'game_boot_verified': False,
    }
    (args.output / 'recovery.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
