"""Indirect entry points from the verified disk's 68000 tables."""
from struct import unpack_from


def dispatch_targets(payload):
    def read(address, fmt='I'):
        return unpack_from('>' + fmt, payload, address - 0x1000)

    # 0x61e38 masks the wave index to four bits. Each list ends with
    # count zero. MOVEM at 0x61e42 loads the fifth longword into A4.
    waves = set()
    for cursor in read(0x61de4, '16I'):
        while read(cursor)[0]:
            if not 0x619b0 <= cursor <= 0x61de4 - 20:
                raise ValueError('Wave record outside table')
            waves.add(read(cursor + 16)[0])
            cursor += 20
    # LEA / MOVE.L operands for state transitions, child objects,
    # the queued drawing command and the player missile.
    callbacks = {read(site)[0] for site in
                 (0x633b8, 0x634de, 0x635ba, 0x6363c, 0x664ba)}
    fonts = set(read(0x58c5a, '16I')) - {0}
    pixels = set(read(0x64a8c, '16I'))
    # Indexed JSRs use signed word displacements for widths 0..320.
    spans = set()
    for table in (*read(0x60120, '24I'), 0x60228):
        spans.update(table + delta for delta in read(table, '321h'))
    targets = waves | callbacks | fonts | pixels | spans
    if any(addr & 1 or not 0x5788a <= addr < 0x68800 for addr in targets):
        raise ValueError('Invalid indirect target for the supported payload')
    return targets
