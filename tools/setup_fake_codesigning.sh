#!/usr/bin/env bash
# Generate a self-signed codesigning identity + fake provisioning profiles so
# Make.py can run with --codesigningInformationPath without real Apple creds.
# rules_apple's codesigningtool resolves the identity with
#   security find-identity -v -p codesigning
# and matches the SHA-1 of the cert embedded in each profile. For that lookup
# to return our cert it must be (a) imported with its private key and (b)
# trusted for code signing, otherwise it is filtered out as invalid.
# Sideloadly re-signs the final IPA with the user's Apple ID anyway.
set -uo pipefail

SIGN_DIR="${1:-/tmp/fake-sign}"
mkdir -p "$SIGN_DIR/certs" "$SIGN_DIR/profiles"

KEY="$SIGN_DIR/certs/fake_key.pem"
CERT="$SIGN_DIR/certs/fake_cert.pem"
P12="$SIGN_DIR/certs/fake.p12"
KEYCHAIN="build.keychain"
KEYCHAIN_PASS=""
P12_PASS="skirz"

# ---- certificate --------------------------------------------------------
# Apple-style CN + Code Signing EKU. The Apple "iPhone Developer" OID
# (1.2.840.113635.100.6.1.2) marks it as a development cert so codesign and
# find-identity treat it the way they treat a real one.
cat > "$SIGN_DIR/openssl.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = iPhone Developer: SkirzGram (AAAAAAAAAA)
O = AAAAAAAAAA
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
1.2.840.113635.100.6.1.2 = DER:0500
CNF

openssl req -x509 -newkey rsa:2048 -keyout "$KEY" -out "$CERT" \
  -days 3650 -nodes -config "$SIGN_DIR/openssl.cnf"
echo ">> cert generated: $?"

# -legacy: OpenSSL 3.x defaults to AES-256 PKCS12 which macOS `security` cannot
# read ("MAC verification failed"). Legacy RC2/3DES/SHA1 is what it understands.
openssl pkcs12 -export -out "$P12" -inkey "$KEY" -in "$CERT" -passout pass:"$P12_PASS" -legacy
echo ">> p12 exported: $?"

CERT_B64=$(openssl x509 -in "$CERT" -outform DER | base64 | tr -d '\n')

# ---- keychain -----------------------------------------------------------
security create-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN" 2>/dev/null || true
security default-keychain -s "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"
# Keep login keychain in the search list so system roots still resolve.
security list-keychains -d user -s "$KEYCHAIN" login.keychain

# -A grants every app access to the private key (no interactive prompt);
# -T whitelists the signing tools explicitly as well.
echo ">> importing p12..."
security import "$P12" -k "$KEYCHAIN" -P "$P12_PASS" -A -T /usr/bin/codesign -T /usr/bin/security
echo ">> import exit: $?"

security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASS" "$KEYCHAIN" || true

# ---- trust --------------------------------------------------------------
# Trust the self-signed cert as a root so the chain validates and the identity
# counts as "valid" for find-identity -v. Needs admin; Codemagic has sudo.
echo ">> trusting cert (system)..."
sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain "$CERT"
echo ">> system trust exit: $?"
security add-trusted-cert -r trustAsRoot -p codeSign -k "$KEYCHAIN" "$CERT" 2>/dev/null || true

# ---- diagnostics --------------------------------------------------------
echo "=== certificates in $KEYCHAIN ==="
security find-certificate -a -c "iPhone Developer" "$KEYCHAIN" | grep -c "keychain" || true
echo "=== ALL identities (valid or not) ==="
security find-identity -p codesigning
echo "=== VALID identities (what rules_apple uses) ==="
security find-identity -v -p codesigning

# ---- provisioning profiles ---------------------------------------------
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
