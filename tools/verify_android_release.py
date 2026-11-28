"""Verify the APK is a data-preserving update for the maintained fork."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import zipfile

PACKAGE = 'com.neubetterpro.neu_better_pro.bookingtest'
CERT = '7e37d90feac9b5bfb2c1da2a47661a3ee5c15c13bced11c41f3e6e4de6c419a6'

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('apk', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    version = re.search(r'^version:\s*(\S+)', (root / 'pubspec.yaml').read_text(encoding='utf-8'), re.M).group(1)
    name, code = version.split('+')
    sdk = Path(os.environ.get('ANDROID_HOME') or os.environ['ANDROID_SDK_ROOT'])
    tools = sdk / 'build-tools' / '36.0.0'
    badging = subprocess.check_output([str(tools / ('aapt.exe' if os.name == 'nt' else 'aapt')), 'dump', 'badging', str(args.apk)], text=True, encoding='utf-8')
    package = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging)
    assert package and package.groups() == (PACKAGE, code, name), 'Package or version mismatch'
    signer = tools / ('apksigner.bat' if os.name == 'nt' else 'apksigner')
    cert = subprocess.check_output([str(signer), 'verify', '--print-certs', str(args.apk)], text=True)
    fingerprints = re.findall(r'certificate SHA-256 digest: ([0-9a-f]+)', cert)
    assert fingerprints == [CERT], 'Signing certificate does not match installed maintained app'
    with zipfile.ZipFile(args.apk) as archive:
        app = archive.read('lib/arm64-v8a/libapp.so')
        assert app[:4] == b'\x7fELF' and len(app) > 1000000, 'Missing compiled Flutter program'
        for asset in ['booking_assistant.js', 'service_account_guard.js']:
            assert 'assets/flutter_assets/assets/' + asset in archive.namelist()
    metadata = {'version': version, 'package': PACKAGE, 'certificateSha256': CERT,
                'sha256': hashlib.sha256(args.apk.read_bytes()).hexdigest(), 'bytes': args.apk.stat().st_size}
    if args.output:
        args.output.write_text(json.dumps(metadata, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(metadata))

if __name__ == '__main__':
    main()
