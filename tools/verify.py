"""Compare interpreter-free Virus runs with a development reference build."""
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import tempfile
import wave
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--native', required=True, type=Path)
    parser.add_argument('--reference', required=True, type=Path)
    parser.add_argument('--payload', type=Path)
    cases = {'late': (2400, 'missile.txt'), 'missile': (1300, 'missile.txt'),
             'demo': (6000, None), 'flight': (3000, 'flight.txt'),
             'redefine': (1500, 'redefine.txt')}
    waves = {'late': 10, **{f'wave{i}': i for i in range(16)}}
    cases.update({name: (500, 'missile.txt') for name in waves if name != 'late'})
    parser.add_argument('--case', choices=list(cases))
    parser.add_argument('--all-waves', action='store_true', help='Also compare each of the 16 wave indices')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    payload = (args.payload or root / 'work/recovered/virus-payload.bin').resolve()
    native, reference = args.native.resolve(), args.reference.resolve()
    for path in [payload, native, reference]:
        if not path.is_file():
            parser.error('Missing input ' + str(path))
    checks = root / "work/checks"
    checks.mkdir(parents=True, exist_ok=True)
    run_directory = Path(tempfile.mkdtemp(prefix="run-", dir=checks))
    report = {}
    for name, (frame, replay) in cases.items():
        if args.case and name != args.case:
            continue
        if not args.case and not args.all_waves and name.startswith('wave'):
            continue
        directory = run_directory / name
        directory.mkdir(parents=True, exist_ok=True)

        def run(engine):
            prefix = directory / engine
            environment = os.environ.copy()
            for key in ['VIRUS_RENDER', 'VIRUS_TEST_WAVE', 'VIRUS_TEST_START', 'VIRUS_REPLAY', 'VIRUS_STOP_FRAME',
                        'ARECOMP_INTERPRET', 'ARECOMP_DIGEST']:
                environment.pop(key, None)
            environment['VIRUS_CHECKPOINT_FRAME'] = str(frame)
            environment['VIRUS_DUMP_STATE'] = str(prefix)
            environment['VIRUS_AUDIO_CAPTURE'] = str(prefix) + '.wav'
            if name in waves:
                environment['VIRUS_TEST_WAVE'] = str(waves[name])
            if replay:
                environment['VIRUS_REPLAY'] = str(root / 'tests/replays' / replay)
            if engine == 'reference':
                environment['ARECOMP_INTERPRET'] = '1'
            executable = reference if engine == 'reference' else native
            with prefix.with_suffix('.log').open('w') as log:
                subprocess.run([str(executable), str(payload), str(prefix) + '.ppm', '1500000000'],
                               env=environment, stdout=log, stderr=log, timeout=300, check=True)

        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as workers:
            list(workers.map(run, ['native', 'reference']))
        digests = {}
        for suffix in ['ram', 'cpu', 'chipset', 'ppm', 'wav']:
            hashes = [hashlib.sha256((directory / (engine + '.' + suffix)).read_bytes()).hexdigest()
                      for engine in ['native', 'reference']]
            if hashes[0] != hashes[1]:
                raise RuntimeError(name + ' differs for ' + suffix + '; see ' + str(directory))
            digests[suffix] = hashes[0]
        if name in waves:
            ram = (directory / 'native.ram').read_bytes()
            if int.from_bytes(ram[0xca00:0xca02], 'big') != waves[name]:
                raise RuntimeError(name + ' did not reach the requested wave')
            if name == 'late':
                # The two late enemy types must have advanced past their initial states.
                end = int.from_bytes(ram[0x102e:0x1032], 'big')
                if not 0xbd04 <= end <= 0xbd04 + 128 * 20 or (end - 0xbd04) % 20:
                    raise RuntimeError('Invalid end of object list')
                callbacks = {int.from_bytes(ram[i+16:i+20], 'big') for i in range(0xbd04, end, 20)}
                if not {0x633c4, 0x635ca} <= callbacks:
                    raise RuntimeError('Late enemy transitions were not exercised')
        if name == 'missile':
            # The game starts with three missiles. Ensure the replay actually fires them.
            ram = (directory / 'native.ram').read_bytes()
            if ram[0xc9f0:0xc9f2] != bytes(2):
                raise RuntimeError('Missile replay did not exhaust the starting ammunition')
        logs = [(directory / (engine + '.log')).read_text() for engine in ['native', 'reference']]
        native_fallbacks = re.search(r'interpreter fallbacks:\s*(\d+)', logs[0])
        if not native_fallbacks or int(native_fallbacks.group(1)) != 0:
            raise RuntimeError(name + ' used interpreter fallback')
        cycles = [int(re.search(r'after (\d+) cycles', log).group(1)) for log in logs]
        if cycles[0] != cycles[1]:
            raise RuntimeError(name + ' guest cycle counts differ')
        with wave.open(str(directory / 'native.wav'), 'rb') as audio:
            frames = audio.getnframes()
            if audio.getframerate() != 48000 or audio.getnchannels() != 2:
                raise RuntimeError(name + ' has an unexpected audio format')
        report[name] = {'checkpoint_after_frame': frame, 'cycles': cycles[0],
                        'frames_rendered': int(re.search(r'frames rendered\s*:\s*(\d+)', logs[0]).group(1)),
                        'audio_frames': frames, 'native_fallbacks': 0, 'sha256': digests}
        print(name + ' passed: RAM, CPU, chipset, frame and audio match; zero fallback', flush=True)
    destination = run_directory / 'report.json'
    destination.write_text(json.dumps(report, indent=2) + '\n')
    print('Report written to ' + str(destination), flush=True)


if __name__ == '__main__':
    main()
