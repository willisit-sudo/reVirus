"""Build a private native game core from the player's disk, offline."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'work'
GAME = ROOT / 'godot'
WIN = os.name == 'nt'
EXE = '.exe' if WIN else ''
CORE = 'virus_core.dll' if WIN else 'virus_core.so'


def run(*args):
    subprocess.run(list(map(str, args)), cwd=ROOT, check=True)


def build(source, directory, target, *options):
    run('cmake', '-S', source, '-B', directory, '-DCMAKE_BUILD_TYPE=Release',
        '-DARECOMP_WITH_SDL=OFF', '-DARECOMP_ENABLE_INTERPRETER=OFF', *options)
    run('cmake', '--build', directory, '--config', 'Release', '--target', target,
        '--parallel', os.environ.get('REVIRUS_JOBS', '4'))


def artifact(folder, name):
    for path in (folder / 'Release' / name, folder / name):
        if path.is_file():
            return path
    raise FileNotFoundError(f'Build did not produce {name} in {folder}')


def install(source, destination):
    temp = destination.with_suffix(destination.suffix + '.new')
    shutil.copyfile(source, temp)
    temp.replace(destination)


def setup():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('disk', type=Path, nargs='?')
    parser.add_argument('--godot', type=Path, default=GAME / ('godot' + EXE))
    parser.add_argument('--framework', type=Path, default=ROOT / 'vendor/amiga-recomp')
    parser.add_argument('--headers', type=Path, default=ROOT / 'vendor/godot')
    parser.add_argument('--arecomp', type=Path, help='Existing host recompiler')
    args = parser.parse_args()
    framework, headers = args.framework.resolve(), args.headers.resolve()
    header = headers / 'gdextension_interface.h'
    if hashlib.sha256(header.read_bytes()).hexdigest() != 'a40ac4fca0f526910bd0e6afc6da6c169f50801c84d4e29c4ce2891cadc7b550':
        parser.error('Expected the Godot 4.5.1 extension header')
    with tempfile.TemporaryDirectory(dir=WORK) as folder:
        stage = Path(folder)
        (stage / 'project.godot').write_text('config_version=5\n')
        shutil.copyfile(GAME / 'disk.gd', stage / 'disk.gd')
        shutil.copyfile(ROOT / 'tools/import_disk.gd', stage / 'import_disk.gd')
        print('Checking your disk locally...', flush=True)
        options = ['--headless'] if args.disk else ['--rendering-method', 'gl_compatibility']
        if not args.disk and os.environ.get('WAYLAND_DISPLAY') and not os.environ.get('DISPLAY'):
            options.extend(['--display-driver', 'wayland'])
        run(args.godot.resolve(), *options, '--path', stage, '--script',
            'res://import_disk.gd', '--', *([args.disk.resolve()] if args.disk else []))
        if not (stage / 'virus-payload.bin').is_file():
            sys.exit('No game disk selected.')
        compiler = args.arecomp
        if not compiler:
            compiler_dir = WORK / 'compiler'
            build(framework, compiler_dir, 'arecomp', '-DARECOMP_BUILD_TESTS=OFF')
            compiler = artifact(compiler_dir / 'bin', 'arecomp' + EXE)
        image = stage / 'virus-payload.bin'
        run(sys.executable, ROOT / 'tools/prepare.py', image, '--verified-image',
            '--framework', framework, '--arecomp', compiler.resolve())
        directory = WORK / 'native'
        build(WORK / 'generated', directory, 'virus_core',
              '-DCMAKE_POSITION_INDEPENDENT_CODE=ON', '-DBUILD_TESTING=OFF',
              '-DGODOT_HEADERS=' + headers.as_posix())
        install(artifact(directory / 'godot', CORE), GAME / CORE)
        install(image, GAME / image.name)
        config = GAME / '.godot/extension_list.cfg'
        config.parent.mkdir(exist_ok=True)
        config.write_text('res://virus.gdextension\n')
    print('Ready. Run godot/Play.cmd on Windows or sh godot/Play.sh on Linux.')


if __name__ == '__main__':
    try:
        WORK.mkdir(exist_ok=True)
        lock = WORK / 'setup.lock'
        try:
            lock.mkdir()
        except FileExistsError:
            sys.exit('Setup already running. If interrupted, close all setup processes and remove work/setup.lock.')
        try:
            setup()
        finally:
            lock.rmdir()
    except (OSError, subprocess.CalledProcessError) as error:
        sys.exit(f'Setup failed. {error}')
