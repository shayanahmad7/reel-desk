#!/bin/bash
# Optional maintainer workflow. Never embeds credentials or publishes a release.
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:---check}
case "$mode" in
  --check|--submit) ;;
  *) echo "Usage: ./notarize.sh [--check|--submit]" >&2; exit 2 ;;
esac
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null
identities=$(security find-identity -v -p codesigning | awk '/"Developer ID Application: / {print $2}')
if [[ -z "$identities" ]]; then
  echo "No valid Developer ID Application identity in Keychain. Nothing submitted." >&2
  exit 3
fi
identity=${DEVELOPER_ID_HASH:-$identities}
if ! [[ "$identity" =~ ^[A-Fa-f0-9]{40}$ ]] || ! grep -Fixq "$identity" <<< "$identities"; then
  echo "Select one valid Developer ID Application certificate with DEVELOPER_ID_HASH." >&2
  exit 4
fi
profile=${NOTARY_PROFILE:-ReelDesk-Notary}
if [[ "$mode" == "--check" ]]; then
  echo "Developer ID Application and local tools found. No upload or credential validation performed."
  exit 0
fi
./build.sh
work=$(mktemp -d .build/notary.XXXXXX)
trap 'rm -rf "$work"' EXIT
app="$work/Reel Desk.app"
ditto --noextattr --noacl "dist/Reel Desk.app" "$app"
codesign --force --sign "$identity" --timestamp --options runtime --entitlements Support/Sandbox.plist "$app"
codesign --verify --strict --all-architectures "$app"
xcrun lipo "$app/Contents/MacOS/ReelDesk" -verify_arch arm64 x86_64
ditto -c -k --keepParent "$app" "$work/submit.zip"
xcrun notarytool submit "$work/submit.zip" --keychain-profile "$profile" --wait --no-progress --output-format json > "$work/result.json"
plutil -extract id raw "$work/result.json"
if [[ "$(plutil -extract status raw "$work/result.json")" != Accepted ]]; then
  echo "Apple did not accept the submission. Review the notary log for the ID above." >&2
  exit 5
fi
xcrun stapler staple "$app"
xcrun stapler validate "$app"
ditto -c -k --keepParent "$app" "$work/Reel-Desk-Mac.zip"
ditto -x -k "$work/Reel-Desk-Mac.zip" "$work/check"
final="$work/check/Reel Desk.app"
codesign --verify --strict --all-architectures "$final"
xcrun stapler validate "$final"
spctl --assess --type execute --verbose=2 "$final"
out=$(mktemp -d dist/notarized.XXXXXX)
mv "$work/Reel-Desk-Mac.zip" "$out/"
(cd "$out" && shasum -a 256 Reel-Desk-Mac.zip > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)
echo "Checked archive ready in $out. Publish separately after review."
