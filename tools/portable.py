"""Package an offline kit from a tested source build and platform tools."""
import argparse
from hashlib import sha256
from pathlib import Path
import re
from zipfile import ZipFile, ZIP_DEFLATED, ZipInfo

ROOT = Path(__file__).resolve().parents[1]


def manifest():
    # Export address metadata only. Never copy the generated port or local paths.
    table = (ROOT / 'work/generated/generated/block_table.cpp').read_text()
    addresses = sorted(set(re.findall(r'&block_([0-9a-f]{8})', table)))
    if len(addresses) != 13455:
        raise ValueError('Run local setup for the supported version first')
    rows = ['    ' + ', '.join('0x' + a for a in addresses[i:i + 8]) + ','
            for i in range(0, len(addresses), 8)]
    original = (ROOT / 'ports/virus.toml').read_text()
    result, count = re.subn(r'(?ms)^entry_points = \[.*?\]',
                            'entry_points = [\n' + '\n'.join(rows) + '\n]', original)
    if count != 1 or original.count('../work/recovered/virus-payload.bin') != 1:
        raise ValueError('Unexpected port manifest')
    return result.replace('../work/recovered/virus-payload.bin', '../godot/virus-payload.bin')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('platform', choices=['Windows', 'Linux'])
    for option in ['godot', 'arecomp', 'zig', 'output']:
        parser.add_argument('--' + option, type=Path, required=True)
    args = parser.parse_args()
    windows = args.platform == 'Windows'
    suffix = '.exe' if windows else ''
    play = 'Play.cmd' if windows else 'Play.sh'
    data = {}
    binaries = {'godot/godot'+suffix: args.godot, 'kit/arecomp'+suffix: args.arecomp,
                'kit/zig/zig'+suffix: args.zig / ('zig'+suffix)}
    for name, file in binaries.items():
        with file.open('rb') as f:
            if f.read(2) != (b'MZ' if windows else b'\x7fE'):
                raise ValueError('Unexpected executable format for ' + name)
    data.update(binaries)
    for p in (ROOT/'godot').iterdir():
        if p.suffix in {'.tscn','.gd','.gdshader','.godot','.gdextension'} or p.name == play:
            data['godot/'+p.name] = p
    for p in (ROOT/'godot/native').glob('*'):
        if p.suffix in {'.cpp','.hpp'}:
            data['kit/godot/native/'+p.name] = p
    for name in ['hooks.cpp','scene.hpp']:
        data['kit/'+name] = ROOT/'host'/name
    for name in ['amiga-recomp/LICENSE','godot/LICENSE.txt','godot/COPYRIGHT.txt','godot/gdextension_interface.h']:
        data['kit/vendor/'+name] = ROOT/'vendor'/name
    for sub in ['include','runtime']:
        for p in (ROOT/'vendor/amiga-recomp'/sub).rglob('*'):
            if p.suffix in {'.cpp','.hpp','.h'} and p.name != 'interpreter.cpp':
                data['kit/'+p.relative_to(ROOT).as_posix()] = p
    data['kit/zig/LICENSE'] = args.zig/'LICENSE'
    for p in (args.zig/'lib').rglob('*'):
        if p.is_file():
            data['kit/zig/'+p.relative_to(args.zig).as_posix()] = p
    data['kit/game.toml'] = manifest().encode()
    data[play] = (('@echo off\r\ncd /d "%~dp0"\r\ncall godot\\Play.cmd\r\n') if windows else
                  '#!/bin/sh\nset -eu\ncd -- "$(dirname -- "$0")"\nchmod +x kit/arecomp kit/zig/zig godot/godot\nexec sh godot/Play.sh\n').encode()
    data['Start here.txt'] = (f"""reVirus  /  Portable test build for {args.platform} x86-64

Extract the whole archive to a new writable folder on a local drive.
Run {play} from this folder{'' if windows else ' with sh Play.sh'}.
Choose your 880 KiB Amiga ADF or a ZIP containing one ADF.
Leave the launcher open while it builds the game. This can take several minutes.
Then select Desktop or VR and press Play. Start your OpenXR runtime before VR.
Run the same script next time. The installed game stays on your computer.

If setup fails, check godot/setup.log and godot/launcher.log.
Keep your installed folder private. Only share the original unmodified ZIP.

Godot 4.5.1 and notices are under kit/vendor/godot.
amiga-recomp licence is under kit/vendor/amiga-recomp.
Zig 0.17.1 and its library notices are under kit/zig.
""").encode()
    with ZipFile(args.output, 'w', ZIP_DEFLATED) as archive:
        for name, source in sorted(data.items()):
            if name.lower().endswith(('.bin','.adf','.rom','.so','.dll','.pdb','.zip')) or name.startswith('godot/build/'):
                raise ValueError(name)
            item = ZipInfo('reVirus/'+name)
            item.create_system = 3
            item.external_attr = (0o100755 if name in binaries or name.endswith('.sh') else 0o100644) << 16
            content = source.read_bytes() if isinstance(source, Path) else source
            if name.endswith('.cmd'):
                content = content.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
            archive.writestr(item, content, compress_type=ZIP_DEFLATED, compresslevel=4)
    with ZipFile(args.output) as archive:
        if archive.testzip() is not None:
            raise ValueError('Archive verification failed')
    print(args.output, len(data), sha256(args.output.read_bytes()).hexdigest(), flush=True)


if __name__ == '__main__':
    main()
