"""Resolve the process SDK and enforce the repository's Flutter/Dart pair."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent


class FlutterSdkError(RuntimeError):
    pass


def resolve_flutter(env=None):
    env = os.environ if env is None else env
    if env.get('FLUTTER'):
        executable = env['FLUTTER']
    elif env.get('FLUTTER_ROOT'):
        executable = str(Path(env['FLUTTER_ROOT']) / 'bin' / ('flutter.bat' if os.name == 'nt' else 'flutter'))
    else:
        executable = shutil.which('flutter', path=env.get('PATH', ''))
    if not executable or not Path(executable).is_file():
        raise FlutterSdkError('Flutter SDK not found; set FLUTTER, FLUTTER_ROOT, or PATH explicitly.')
    return Path(executable).resolve()


def expected_versions(repo=ROOT):
    try:
        versions = [(Path(repo) / name).read_text(encoding='utf-8').strip()
                    for name in ('.flutter-version', '.dart-version')]
    except OSError as error:
        raise FlutterSdkError('Repository Flutter/Dart version files are missing.') from error
    if any(not re.fullmatch(r'\d+\.\d+\.\d+', value) for value in versions):
        raise FlutterSdkError('Repository Flutter/Dart versions must be exact stable versions.')
    return tuple(versions)


def check_flutter(executable, repo=ROOT, env=None):
    expected_flutter, expected_dart = expected_versions(repo)
    try:
        result = subprocess.run([str(executable), '--version', '--machine'], cwd=repo, env=env,
                                capture_output=True, text=True, check=True)
        version = json.loads(result.stdout)
        actual_flutter = version['frameworkVersion']
        dart_version = version['dartSdkVersion']
        if not isinstance(actual_flutter, str) or not isinstance(dart_version, str):
            raise TypeError('Invalid SDK version fields')
        actual_dart = dart_version.split()[0]
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError, IndexError, TypeError) as error:
        raise FlutterSdkError('Cannot read the selected Flutter/Dart SDK versions.') from error
    if (actual_flutter, actual_dart) != (expected_flutter, expected_dart):
        raise FlutterSdkError(f'Required Flutter {expected_flutter} / Dart {expected_dart}; '
                              f'found Flutter {actual_flutter} / Dart {actual_dart}.')
    return version


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Verify both pinned versions before printing the executable.')
    args = parser.parse_args()
    executable = resolve_flutter()
    if args.check:
        check_flutter(executable)
    print(executable)


if __name__ == '__main__':
    try:
        main()
    except FlutterSdkError as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
