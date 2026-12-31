"""Run against a local staged Godot build with a verified disk import."""
import hashlib
from pathlib import Path
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

stage = Path(sys.argv[1]).resolve()
engine = stage / ('godot.exe' if sys.platform == 'win32' else 'godot')
test = Path(__file__).resolve().with_suffix('.gd')
image = bytearray((stage / 'virus-payload.bin').read_bytes())
if hashlib.sha256(image).hexdigest() != 'e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4':
    raise ValueError('Expected the verified local game image')

# Use disposable copies only. The original game performs spawning and motion.
with TemporaryDirectory() as folder:
    root = Path(folder)
    (root / '.godot').mkdir()
    shutil.copy2(stage / '.godot/extension_list.cfg', root / '.godot')
    for pattern in ('*.gd', '*.tscn', '*.gdshader', '*.gdextension', '*.godot', 'virus_core.*'):
        for path in stage.glob(pattern):
            shutil.copy2(path, root)
    row = struct.unpack_from('>I', image, 0x61de4 - 0x1000)[0] - 0x1000
    for kind, callback in enumerate((0x62694,0x62a00,0x62b60,0x62f2a,0x631fa,0x633a4,0x635a6,0x636b8)):
        struct.pack_into('>6I', image, row, 108, 6, 0, 10, callback, 0)
        # Keep this wave alive while the pursuers approach.
        if kind == 1:
            struct.pack_into('>6I', image, row+20, 3, 50, 5, 10, 0x62694, 0)
        (root / 'virus-payload.bin').write_bytes(image)
        for mode in ('desktop','vr'):
            print(kind, mode, flush=True)
            subprocess.run([engine, '--headless', '--script', test, '--', mode, str(kind)],
                           cwd=root, check=True, timeout=120)
