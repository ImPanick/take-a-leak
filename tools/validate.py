#!/usr/bin/env python3
"""Run all offline checks and save concise, inspectable evidence. No downloads."""
import datetime
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'validation'


def run(label, command, expected=0):
    environment = dict(os.environ, PYTHONDONTWRITEBYTECODE='1', NO_COLOR='1')
    result = subprocess.run(command, cwd=ROOT, env=environment, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60, check=False)
    (OUTPUT / f'{label}.log').write_text(result.stdout, encoding='utf-8')
    print(f'{label}: {"PASS" if result.returncode == expected else "FAIL"} (exit {result.returncode})')
    return {'name': label, 'command': command, 'exitCode': result.returncode,
            'expectedExitCode': expected, 'passed': result.returncode == expected,
            'log': f'validation/{label}.log'}, result.stdout


def count(pattern, output):
    match = re.search(pattern, output)
    if match is None:
        raise RuntimeError(f'Missing expected test count: {pattern}')
    return int(match.group(1))


def main():
    node = shutil.which('node')
    if node is None:
        raise RuntimeError('Node.js 22+ is required; no software will be downloaded')
    OUTPUT.mkdir(exist_ok=True)
    checks = []
    core, core_log = run('core-tests', [node, '--test', '--test-reporter=tap'])
    checks.append(core)
    install, install_log = run('installer-tests', [sys.executable, '-m', 'unittest', 'discover',
                                                  '-s', 'test', '-p', '*_test.py', '-v'])
    checks.append(install)
    demo, demo_log = run('mock-demo', [node, 'examples/mock-demo.mjs'])
    demo['passed'] = demo['passed'] and 'resources remaining: 0' in demo_log and 'Mock wanted level: 1' in demo_log
    checks.append(demo)
    input_demo, input_log = run('input-mapping-demo', [node, 'examples/input-mapping-demo.mjs'])
    input_demo['passed'] = input_demo['passed'] and input_log.count('{"activate":true,"cancel":false}') == 2
    checks.append(input_demo)
    with tempfile.TemporaryDirectory(prefix='take-a-leak-unsupported-') as folder:
        before = list(Path(folder).iterdir())
        refusal, refusal_log = run('unsupported-runtime', [sys.executable, 'tools/installer.py', 'plan',
                                                          '--runtime-dir', folder], expected=2)
        refusal['passed'] = refusal['passed'] and 'no verified production adapter' in refusal_log and list(Path(folder).iterdir()) == before
        checks.append(refusal)
    core_counts = {key: count(fr'# {word} (\d+)', core_log)
                   for key, word in [('total', 'tests'), ('passed', 'pass'), ('failed', 'fail'), ('skipped', 'skipped')]}
    installer_total = count(r'Ran (\d+) tests?', install_log)
    skipped_match = re.search(r'skipped=(\d+)', install_log)
    installer_skipped = int(skipped_match.group(1)) if skipped_match else 0
    installer_counts = {'total': installer_total, 'passed': installer_total - installer_skipped if install['passed'] else None,
                        'failed': 0 if install['passed'] else None, 'skipped': installer_skipped}
    node_version = subprocess.check_output([node, '--version'], text=True).strip()
    report = {
        'project': 'Take a Leak', 'version': json.loads((ROOT / 'package.json').read_text())['version'],
        'checkedAtUtc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'environment': {'os': platform.system(), 'architecture': platform.machine(),
                        'node': node_version, 'python': platform.python_version()},
        'runtimeTested': False, 'productionAdapters': 0,
        'tests': {'core': core_counts, 'installer': installer_counts,
                  'total': core_counts['total'] + installer_total},
        'checks': checks,
        'passed': all(check['passed'] for check in checks),
    }
    destination = OUTPUT / 'results.json'
    destination.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'Evidence: {destination}')
    print(f'Tests: {report["tests"]["total"]}; runtime tested: no')
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
