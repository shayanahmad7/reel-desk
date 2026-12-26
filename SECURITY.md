# Security

Use the [latest release](https://github.com/shayanahmad7/reel-desk/releases/latest). Report sensitive issues privately through [GitHub security advisories](https://github.com/shayanahmad7/reel-desk/security/advisories/new). Include the app and macOS versions, the affected feature and a minimal reproduction using synthetic media. Keep private videos, transcripts, credentials and identifying logs out of public issues.

## Check a download

Compare the ZIP with the SHA-256 digest in the release notes. This detects a mismatched file. An attacker controlling the release could also replace its checksum. The ad-hoc signature protects bundle integrity without authenticating a publisher. This build has no Apple notarization. Follow [Apple’s guidance](https://support.apple.com/en-us/102445) and keep system protections enabled.

After extraction you can inspect the bundle in Terminal.

```sh
codesign --verify --strict --all-architectures "/Applications/Reel Desk.app"
codesign --display --entitlements - "/Applications/Reel Desk.app"
```

Compare the entitlements with [Sandbox.plist](Support/Sandbox.plist). The app has no updater or external script runner. It uses Apple media frameworks to decode local files. Keep macOS updated and import media only from sources you trust. Back up important originals before editing.

## Preparing a notarized version

The optional maintainer script does not change the existing 1.0.0 release. Run `./notarize.sh --check` to look for local tools and a valid signing identity without contacting Apple.

1. The enrolled account holder [creates a Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) using [a Keychain certificate signing request](https://developer.apple.com/help/account/certificates/create-a-certificate-signing-request/). Install the certificate on the Mac where the key was generated. Keep private keys out of the repository.
2. Use `xcrun notarytool store-credentials ReelDesk-Notary` and follow the secure prompts. If multiple signing identities are available, select the certificate fingerprint in `DEVELOPER_ID_HASH`. No passwords belong in the source tree or in shell arguments.
3. After reviewing the source and version, run `./notarize.sh --submit` to build, sign and [submit the app to Apple for notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The script checks acceptance, staples the ticket and verifies a fresh extraction before producing a separate archive and checksum under `dist/notarized.*`.
4. Test an actual browser download on another Mac. Update the installation copy and publish a new tagged release only after checking the notarized artifact. Keep original release checksums intact.
