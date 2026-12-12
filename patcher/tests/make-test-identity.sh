#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Throw-away signing identity for tests, written to the current directory:
# test-ca (stands in for Apple WWDR) -> leaf "Apple Development: MeowTok Test (TESTTEAM01)",
# test.p12 (password testpass, chain included), test.mobileprovision (CMS-signed plist, wildcard app id).
set -eu
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=MeowTok Test CA/O=MeowTok Tests" \
  -keyout ca.key -out ca.pem
openssl req -newkey rsa:2048 -nodes -subj "/UID=TESTTEAM01/CN=Apple Development: MeowTok Test (TESTTEAM01)/OU=TESTTEAM01/O=MeowTok Tests/C=US" \
  -keyout leaf.key -out leaf.csr
printf 'keyUsage=critical,digitalSignature\nextendedKeyUsage=codeSigning\n' > leaf.ext
openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 30 -extfile leaf.ext -out leaf.pem
openssl pkcs12 -export -inkey leaf.key -in leaf.pem -certfile ca.pem -passout pass:testpass -out test.p12
CERT_B64="$(openssl x509 -in leaf.pem -outform DER | base64 -w0)"
EXP="$(date -u -d '+30 days' +%Y-%m-%dT%H:%M:%SZ)"
cat > profile.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Name</key><string>MeowTok Test Profile</string>
<key>TeamIdentifier</key><array><string>TESTTEAM01</string></array>
<key>TeamName</key><string>MeowTok Tests</string>
<key>ExpirationDate</key><date>$EXP</date>
<key>ProvisionedDevices</key><array><string>00008030-000000000000002E</string></array>
<key>DeveloperCertificates</key><array><data>$CERT_B64</data></array>
<key>Entitlements</key><dict>
  <key>application-identifier</key><string>TESTTEAM01.com.zhiliaoapp.musically</string>
  <key>com.apple.developer.team-identifier</key><string>TESTTEAM01</string>
  <key>get-task-allow</key><true/>
  <key>keychain-access-groups</key><array><string>TESTTEAM01.*</string></array>
</dict>
</dict></plist>
EOF
openssl cms -sign -nodetach -binary -outform DER -in profile.plist -signer leaf.pem -inkey leaf.key \
  -out test.mobileprovision
