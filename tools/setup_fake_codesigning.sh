#!/usr/bin/env bash
# Generate a self-signed certificate + fake provisioning profiles so Make.py
# can run with --codesigningInformationPath without real Apple credentials.
# codesign accepts any keychain cert; Sideloadly will re-sign the final IPA.
set -euo pipefail

SIGN_DIR="${1:-/tmp/fake-sign}"
mkdir -p "$SIGN_DIR/certs" "$SIGN_DIR/profiles"

KEY="$SIGN_DIR/certs/fake_key.pem"
CERT="$SIGN_DIR/certs/fake_cert.pem"
P12="$SIGN_DIR/certs/fake.p12"

# Self-signed certificate with Code Signing EKU so security find-identity -p codesigning finds it
openssl req -x509 -newkey rsa:2048 \
  -keyout "$KEY" -out "$CERT" \
  -days 3650 -nodes \
  -subj "/O=AAAAAAAAAA/CN=iPhone Developer: SkirzGram (AAAAAAAAAA)" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=codeSigning"

openssl pkcs12 -export -out "$P12" -inkey "$KEY" -in "$CERT" -passout pass:""

# Export cert as base64 DER for embedding in provisioning profiles
CERT_B64=$(openssl x509 -in "$CERT" -outform DER | base64 | tr -d '\n')

# Import into a dedicated keychain so codesign can find it
security create-keychain -p "" build.keychain 2>/dev/null || true
security list-keychains -d user -s build.keychain "$(security list-keychains -d user | tr -d '"')"
security default-keychain -s build.keychain
security set-keychain-settings -t 3600 -u build.keychain
security unlock-keychain -p "" build.keychain
security import "$P12" -k build.keychain -T /usr/bin/codesign -T /usr/bin/security -P "" 2>/dev/null || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "" build.keychain 2>/dev/null || true
# Verify identity is found
echo "=== Code signing identities ==="
security find-identity -v -p codesigning build.keychain || true

# Generate DER-encoded fake .mobileprovision for each extension
# application-identifier suffix determines how Make.py names the file
PROFILES=(
  "AAAAAAAAAA.com.skirz.gram"
  "AAAAAAAAAA.com.skirz.gram.Widget"
  "AAAAAAAAAA.com.skirz.gram.SiriIntents"
  "AAAAAAAAAA.com.skirz.gram.NotificationContent"
  "AAAAAAAAAA.com.skirz.gram.NotificationService"
  "AAAAAAAAAA.com.skirz.gram.Share"
  "AAAAAAAAAA.com.skirz.gram.BroadcastUpload"
  "AAAAAAAAAA.com.skirz.gram.watchkitapp"
  "AAAAAAAAAA.com.skirz.gram.watchkitapp.watchkitextension"
)

IDX=0
for APP_ID in "${PROFILES[@]}"; do
  IDX=$((IDX + 1))
  PLIST_FILE="$(mktemp /tmp/profile_XXXXXX.plist)"
  OUT_FILE="$SIGN_DIR/profiles/${APP_ID}.mobileprovision"

  cat > "$PLIST_FILE" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>AppIDName</key><string>SkirzGram</string>
<key>ApplicationIdentifierPrefix</key><array><string>AAAAAAAAAA</string></array>
<key>CreationDate</key><date>2024-01-01T00:00:00Z</date>
<key>DeveloperCertificates</key><array><data>${CERT_B64}</data></array>
<key>Entitlements</key><dict>
  <key>application-identifier</key><string>${APP_ID}</string>
  <key>aps-environment</key><string>production</string>
  <key>com.apple.developer.team-identifier</key><string>AAAAAAAAAA</string>
  <key>keychain-access-groups</key><array><string>AAAAAAAAAA.*</string></array>
  <key>com.apple.security.application-groups</key><array><string>group.com.skirz.gram</string></array>
</dict>
<key>ExpirationDate</key><date>2099-01-01T00:00:00Z</date>
<key>Name</key><string>SkirzGram Profile ${IDX}</string>
<key>Platform</key><array><string>iOS</string></array>
<key>TeamIdentifier</key><array><string>AAAAAAAAAA</string></array>
<key>TeamName</key><string>SkirzGram</string>
<key>TimeToLive</key><integer>365</integer>
<key>UUID</key><string>00000000-0000-0000-0000-00000000000${IDX}</string>
<key>Version</key><integer>1</integer>
</dict></plist>
PLIST

  openssl smime -sign -in "$PLIST_FILE" \
    -signer "$CERT" -inkey "$KEY" \
    -nodetach -binary -outform DER \
    -out "$OUT_FILE"
  rm "$PLIST_FILE"
done

echo "Fake codesigning set up at $SIGN_DIR"
ls -la "$SIGN_DIR/profiles/"
