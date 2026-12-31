"""Recover Virus and generate a native project with an already-built arecomp."""
import argparse
import hashlib
import importlib.util
import json
import re
import shutil
import subprocess
from pathlib import Path
from apply_framework import apply_framework
from dispatch import dispatch_targets


def generate(recompiler, manifest, generated, framework):
    # Remove disposable units that upstream retains after a smaller generation.
    for old in (generated / 'generated').glob('blocks_*.cpp'):
        old.unlink()
    subprocess.run([str(recompiler), 'recompile', str(manifest), '-o', str(generated)],
                   cwd=framework, check=True)


def discovered_entries(generated):
    instructions = set()
    for source in (generated / 'generated').glob('blocks_*.cpp'):
        instructions.update(int(value, 16) for value in re.findall(
            r'^\s*// ([0-9a-f]{8})  ', source.read_text(), re.MULTILINE))
    table = (generated / 'generated/block_table.cpp').read_text()
    entries = {int(value, 16) for value in re.findall(r'&block_([0-9a-f]{8})', table)}
    if not instructions:
        raise ValueError('Instruction comments are required to check interrupt resume entries')
    return instructions, entries


def generate_resume_entries(root, recompiler, generated, framework, payload):
    manifest = root / 'ports/virus.toml'
    targets = dispatch_targets(payload.read_bytes())
    def generate_pass(addresses, name):
        text = manifest.read_text()
        rows = []
        addresses = sorted(addresses)
        for index in range(0, len(addresses), 8):
            rows.append('    ' + ', '.join(f'0x{value:08x}'
                                          for value in addresses[index:index + 8]) + ',')
        text, count = re.subn(r'^entry_points = \[.*?\]',
                             'entry_points = [\n' + '\n'.join(rows) + '\n]',
                             text, count=1, flags=re.MULTILINE | re.DOTALL)
        if count != 1:
            raise ValueError('Missing code entry point array in Virus manifest')
        text, count = re.subn(r'^path = ".*?"$',
                             lambda match: 'path = ' + json.dumps(payload.as_posix(), ensure_ascii=False),
                             text, count=1, flags=re.MULTILINE)
        if count != 1:
            raise ValueError('Missing payload path in Virus manifest')
        resume_manifest = root / 'work' / name
        resume_manifest.write_text(text)
        generate(recompiler, resume_manifest, generated, framework)
        return discovered_entries(generated)

    source = manifest.read_text().split('entry_points = [', 1)[1].split(']', 1)[0]
    seeds = {int(v, 16) for v in re.findall(r'0x[0-9a-fA-F]+', re.sub(r'#.*', '', source))}
    instructions, entries = generate_pass(seeds | targets, 'virus-dispatch.toml')
    if instructions - entries:
        # An interrupt can resume at any decoded instruction.
        instructions, entries = generate_pass(instructions, 'virus-resume.toml')
    if targets - entries:
        raise ValueError('Missing indirect dispatcher entries')
    print(f'Checked {len(targets)} indirect targets')
    if instructions - entries:
        raise ValueError('Generated code has instructions without native resume entries')
    print(f'Checked {len(instructions)} instruction boundaries with native dispatcher entries')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('adf', type=Path)
    parser.add_argument('--verified-image', action='store_true', help='Use an already imported image after checking its SHA-256')
    parser.add_argument('--framework', required=True, type=Path)
    parser.add_argument('--arecomp', required=True, type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    framework = args.framework.resolve()
    recompiler = args.arecomp.resolve()
    if not (framework / 'runtime' / 'CMakeLists.txt').is_file():
        parser.error('--framework must point to the amiga-recomp source directory')
    if args.verified_image:
        payload = args.adf.read_bytes()
    else:
        spec = importlib.util.spec_from_file_location('recover_virus', root / 'tools/recover-virus.py')
        recovery = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(recovery)
        payload = recovery.recover(args.adf.read_bytes())
    if hashlib.sha256(payload).hexdigest() != 'e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4':
        parser.error('The imported game image failed verification')
    apply_framework(framework, root / 'framework')
    destination = root / 'work/recovered/virus-payload.bin'
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and destination.read_bytes() != payload:
        raise ValueError('Existing payload differs from recovered bytes')
    destination.write_bytes(payload)
    generated = root / 'work/generated'
    generate_resume_entries(root, recompiler, generated, framework, destination)
    # The pinned upstream generator declares Chipset pointers without declaring
    # the class. Keep this repair local to the generated header.
    header = generated / 'port.hpp'
    source = header.read_text()
    if 'namespace arecomp { class Chipset; }' not in source:
        source = source.replace('namespace port {',
                                'namespace arecomp { class Chipset; }\n\nnamespace port {', 1)
        header.write_text(source)
    shutil.copyfile(root / 'host/scene.hpp', generated / 'scene.hpp')
    shutil.copyfile(root / 'host/main.cpp', generated / 'main.cpp')
    shutil.copyfile(root / 'host/audio_output.hpp', generated / 'audio_output.hpp')
    shutil.copyfile(root / 'host/replay.hpp', generated / 'replay.hpp')
    shutil.copyfile(root / 'host/hooks.cpp', generated / 'patch/hooks.cpp')
    cmake = generated / 'CMakeLists.txt'
    text = cmake.read_text().replace(
        'add_subdirectory(${AMIGA_RECOMP_ROOT}/runtime',
        'option(ARECOMP_ENABLE_INTERPRETER "Development reference interpreter" OFF)\n\n'
        'add_subdirectory(${AMIGA_RECOMP_ROOT}/runtime', 1)
    text = text.replace('add_executable(virus\n',
        'add_library(virus_generated OBJECT ${ARECOMP_GENERATED})\n'
        'target_link_libraries(virus_generated PRIVATE amiga_runtime arecomp_warnings)\n'
        'target_include_directories(virus_generated PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/generated)\n\n'
        'add_executable(virus\n', 1)
    text = text.replace('  ${ARECOMP_GENERATED}\n', '', 1)
    text = text.replace('target_link_libraries(virus PRIVATE amiga_runtime arecomp_warnings)',
                        'target_link_libraries(virus PRIVATE virus_generated amiga_runtime arecomp_warnings)', 1)
    text += '\ninclude(CTest)\nif(BUILD_TESTING)\n'
    text += '  set(VIRUS_PAYLOAD "' + destination.as_posix() + '")\n'
    text += '  set(VIRUS_GENERATED_DIR "' + generated.as_posix() + '")\n'
    text += '  add_subdirectory("' + (root / 'tests').as_posix() + '" "${CMAKE_BINARY_DIR}/virus_tests")\n'
    text += 'endif()\n'
    text += 'if(GODOT_HEADERS)\n  set(VIRUS_CORE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")\n  add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../../godot/native" "${CMAKE_BINARY_DIR}/godot-native")\nendif()\n'
    cmake.write_text(text)
    print('Generated native project in', generated)
    print('Configure with cmake -S', generated, '-B', root / 'work/build', '-DARECOMP_WITH_SDL=ON')
    print('The extracted payload is', destination)


if __name__ == '__main__':
    main()
