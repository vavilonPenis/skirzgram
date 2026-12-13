#!/usr/bin/env python3
"""Patch XcodeManagedCodesigningSource to create placeholder .mobileprovision files.

Without this, Make.py with --xcodeManagedCodesigning produces an empty
provisioning/BUILD, but Telegram's Bazel targets reference specific profiles.
Empty placeholder files satisfy the BUILD graph; actual signing uses Xcode automatic mode.
"""
import sys
import re

path = sys.argv[1] if len(sys.argv) > 1 else 'build-system/Make/BuildConfiguration.py'
content = open(path).read()

PLACEHOLDER = '''    def copy_profiles_to_destination(self, destination_path):
        import os
        for name in [
            'Telegram', 'Widget', 'Intents', 'NotificationContent',
            'NotificationService', 'Share', 'BroadcastUpload',
            'WatchApp', 'WatchExtension',
        ]:
            open(os.path.join(destination_path, name + '.mobileprovision'), 'w').close()'''

# Replace the pass-body version inside XcodeManagedCodesigningSource
patched = re.sub(
    r'(class XcodeManagedCodesigningSource.*?)def copy_profiles_to_destination\(self, destination_path\):\s*pass',
    lambda m: m.group(1) + PLACEHOLDER.lstrip(),
    content,
    count=1,
    flags=re.DOTALL,
)

if patched == content:
    print('WARNING: pattern not found, skipping patch', file=sys.stderr)
    sys.exit(0)

open(path, 'w').write(patched)
print('Patched', path)
