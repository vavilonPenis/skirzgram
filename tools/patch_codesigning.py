#!/usr/bin/env python3
"""Patch XcodeManagedCodesigningSource to generate fake-but-valid .mobileprovision files.

rules_apple's provisioning_profile_tool decodes each profile via
  security cms -D  (or openssl smime -inform der -verify -noverify)
and reads entitlements from the embedded plist. Empty files fail that step.
Self-signed DER CMS files satisfy the decoder so the build graph proceeds;
actual codesigning uses Xcode automatic mode and ignores the profile content.
"""
import sys
import re

path = sys.argv[1] if len(sys.argv) > 1 else 'build-system/Make/BuildConfiguration.py'
content = open(path).read()

REPLACEMENT = r'''    def copy_profiles_to_destination(self, destination_path):
        import os, subprocess, tempfile, textwrap
        profiles = {
            'Telegram':            ('', 'AAAAAAAAAA.com.skirz.gram'),
            'Widget':              ('.Widget', 'AAAAAAAAAA.com.skirz.gram.Widget'),
            'Intents':             ('.SiriIntents', 'AAAAAAAAAA.com.skirz.gram.Intents'),
            'NotificationContent': ('.NotificationContent', 'AAAAAAAAAA.com.skirz.gram.NotificationContent'),
            'NotificationService': ('.NotificationService', 'AAAAAAAAAA.com.skirz.gram.NotificationService'),
            'Share':               ('.Share', 'AAAAAAAAAA.com.skirz.gram.Share'),
            'BroadcastUpload':     ('.BroadcastUpload', 'AAAAAAAAAA.com.skirz.gram.BroadcastUpload'),
            'WatchApp':            ('.watchkitapp', 'AAAAAAAAAA.com.skirz.gram.watchkitapp'),
            'WatchExtension':      ('.watchkitapp.watchkitextension', 'AAAAAAAAAA.com.skirz.gram.watchkitapp.watchkitextension'),
        }
        tmpdir = tempfile.mkdtemp()
        key = os.path.join(tmpdir, 'key.pem')
        cert = os.path.join(tmpdir, 'cert.pem')
        subprocess.run(
            ['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-keyout', key,
             '-out', cert, '-days', '3650', '-nodes', '-subj', '/CN=FakeSign'],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for idx, (name, (suffix, app_id)) in enumerate(profiles.items()):
            uuid_str = f'00000000-0000-0000-0000-{idx+1:012d}'
            plist = textwrap.dedent(f"""\
                <?xml version="1.0" encoding="UTF-8"?>
                <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                <plist version="1.0"><dict>
                <key>AppIDName</key><string>SkirzGram</string>
                <key>Entitlements</key><dict>
                    <key>application-identifier</key><string>{app_id}</string>
                    <key>aps-environment</key><string>production</string>
                    <key>com.apple.developer.team-identifier</key><string>AAAAAAAAAA</string>
                </dict>
                <key>Name</key><string>SkirzGram {name}</string>
                <key>TeamIdentifier</key><array><string>AAAAAAAAAA</string></array>
                <key>TeamName</key><string>SkirzGram</string>
                <key>UUID</key><string>{uuid_str}</string>
                <key>Version</key><integer>1</integer>
                </dict></plist>""")
            plist_path = os.path.join(tmpdir, f'{name}.plist')
            out_path   = os.path.join(destination_path, f'{name}.mobileprovision')
            with open(plist_path, 'w') as f:
                f.write(plist)
            subprocess.run(
                ['openssl', 'smime', '-sign', '-in', plist_path,
                 '-signer', cert, '-inkey', key,
                 '-nodetach', '-binary', '-outform', 'DER', '-out', out_path],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)'''

patched = re.sub(
    r'(class XcodeManagedCodesigningSource.*?)def copy_profiles_to_destination\(self, destination_path\):\s*pass',
    lambda m: m.group(1) + REPLACEMENT.lstrip(),
    content,
    count=1,
    flags=re.DOTALL,
)

if patched == content:
    print('WARNING: pattern not found, skipping patch', file=sys.stderr)
    sys.exit(0)

open(path, 'w').write(patched)
print('Patched', path)
