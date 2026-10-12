"""Generate reference JSON by compiling unchanged original Swift math with minimal type stubs.
Run: python3 packages/core/scripts/ball-conformance/generate.py
Requires the Swift compiler. The generated synthetic flight is test-only, never app data.
"""
from pathlib import Path
import subprocess
import tempfile
import shutil

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SOURCE = ROOT / 'ios/Packages/CRCore/Sources/CREngines'
DEST = ROOT / 'packages/core/tests/fixtures/swift-ball-conformance.json'
with tempfile.TemporaryDirectory(prefix='cr-ball-conformance-') as temporary:
    work = Path(temporary)
    for name in ['BallMath', 'PitchCalibration', 'BallSpeed', 'BallThresholds', 'BallTypes']:
        # Keep the numerical implementations unchanged; these two imported modules only
        # provide the lightweight enums/contract containers declared in Stubs.swift.
        code = (SOURCE / f'{name}.swift').read_text().replace('import CRDomain\n', '').replace('import CRContract\n', '')
        (work / f'{name}.swift').write_text(code)
    for name in ['main.swift', 'Stubs.swift']:
        shutil.copyfile(HERE / name, work / name)
    subprocess.run(['swiftc', '-O', '-module-cache-path', str(work / 'cache'), *map(str, work.glob('*.swift')), '-o', str(work / 'generate')], check=True)
    DEST.write_bytes(subprocess.check_output([str(work / 'generate')]))
    print(f'Generated {DEST}')
