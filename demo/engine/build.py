"""Build the offline demonstration from the repository snapshot and a local MoonBit SDK."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
REV = '804301cd000e12af7c41790851017266ed11e434'
OUT = HERE / 'matchscope.js'


def assemble():
    env = dict(os.environ)
    sdk = env.get('MOON_TOOLCHAIN_ROOT')
    binary = shutil.which('moon')
    if not sdk and not binary:
        raise SystemExit('Install the MoonBit SDK or set MOON_TOOLCHAIN_ROOT.')
    KIT = Path(sdk).expanduser().resolve() if sdk else Path(binary).resolve().parents[1]
    env['MOON_TOOLCHAIN_ROOT'] = str(KIT)
    env['PATH'] = str(KIT / 'bin') + os.pathsep + env.get('PATH', '')
    moon = KIT / 'bin' / ('moon.exe' if os.name == 'nt' else 'moon')
    core = KIT / 'lib/core'
    if not moon.is_file() or not all((core / f).is_file() for f in ('LICENSE', 'NOTICE')):
        raise SystemExit('Set MOON_TOOLCHAIN_ROOT to the SDK containing bin/moon and lib/core.')
    with tempfile.TemporaryDirectory() as staging:
        root = Path(staging)
        for name in ('moon.pkg', 'moon.mod'):
            (root / name).write_bytes((REPO / name).read_bytes())
        for path in sorted(REPO.glob('*.mbt')):
            if not path.name.endswith('_test.mbt'):
                (root / path.name).write_bytes(path.read_bytes())
        mit = (REPO / 'LICENSE').read_text(encoding='utf-8')
        package = root / 'cmd' / 'preview'
        package.mkdir(parents=True)
        for name in ('moon.pkg', 'main.mbt'):
            (package / name).write_bytes((HERE / (name + '.in')).read_bytes())
        subprocess.run([moon, 'build', '--target', 'js', '--release'], cwd=root, env=env, check=True)
        js = (root / '_build/js/release/build/cmd/preview/preview.js').read_text(encoding='utf-8')
    js = re.sub(r'^//# sourceMappingURL=.*$', '', js, flags=re.MULTILINE).rstrip()
    notices = ['MatchScope ' + REV + ' and local preview bridge (MIT)', mit,
               'MoonBit core library (Apache-2.0)',
               (core / 'LICENSE').read_text(encoding='utf-8'),
               (core / 'NOTICE').read_text(encoding='utf-8')]
    header = '/*!\n' + '\n'.join(notices).replace('*/', '* /') + '\n*/\n'
    payload = header + '(function () {\n"use strict";\n' + js + '\n})();\n'
    unsafe = r'</script|<!--|^\s*(?:import|export)\s|sourceMappingURL=|\b[A-Z]:[\\/]'
    if match := re.search(unsafe, payload, re.I | re.M):
        raise ValueError('Unexpected output pattern: ' + repr(match.group(0)))
    return payload.encode('utf-8')


if __name__ == '__main__':
    artifact = assemble()
    OUT.write_bytes(artifact)
    print(f'{OUT.name} written ({len(artifact)} bytes)')
