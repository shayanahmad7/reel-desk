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
