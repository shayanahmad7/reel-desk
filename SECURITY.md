# Security

Use the [latest release](https://github.com/shayanahmad7/reel-desk/releases/latest). Report sensitive issues privately through [GitHub security advisories](https://github.com/shayanahmad7/reel-desk/security/advisories/new). Include the app and macOS versions, the affected feature and a minimal reproduction using synthetic media. Keep private videos, transcripts, credentials and identifying logs out of public issues.

## Check a download

Compare the ZIP with the SHA-256 digest in the release notes. This detects a mismatched file. An attacker controlling the release could also replace its checksum. The ad-hoc signature protects bundle integrity without authenticating a publisher. This build has no Apple notarization. Follow [Apple’s guidance](https://support.apple.com/en-us/102445) and keep system protections enabled.

After extraction you can inspect the bundle in Terminal.

```sh
codesign --verify --strict --all-architectures "/Applications/Reel Desk.app"
codesign --display --entitlements - "/Applications/Reel Desk.app"
```

Compare the entitlements with [Sandbox.plist](Support/Sandbox.plist). Standard Reel Desk has no updater or external script runner. It uses Apple media frameworks to decode local files. Keep macOS updated and import media only from sources you trust. Back up important originals before editing.

## Connected edition

Reel Desk AI is a separate, unsandboxed build. Review [Connected.plist](Support/Connected.plist) and [Codex.swift](Sources/Codex.swift) before use. Use the standard sandboxed download if you do not want a local agent client. Both editions use hardened runtime and are ad-hoc signed.

- The AI build looks for the native CLI in ChatGPT.app or Codex.app in Applications or ~/Applications, then /opt/homebrew/bin/codex and /usr/local/bin/codex. It requires an Apple-anchored OpenAI signature, team 2DC432GLL2 and identifier codex. Shell wrappers, scripts and unverified binaries are rejected. A compatible client must support audio input, ChatGPT-only authentication and isolated ephemeral threads. Integration was tested with Codex CLI 0.180.0-alpha.5.1 on Apple silicon. Earlier clients and other accounts may differ.
- Codex manages login. Reel Desk reads account status for display and comparison during the request, never reads credential files and never accepts API keys. It starts a private stdio process with a minimal environment and a temporary working directory. Browser login opens only HTTPS on auth.openai.com. Codex can use its own settings, managed policies, sign-in storage and network services. Use a trusted installation and configuration.
- The app checks for an audio-capable model and requests an ephemeral, read-only thread with no tools. It requires explicit isolation confirmation, the OpenAI provider, the selected model, no inherited instruction sources, no tool network access and no approvals. An incompatible response stops the transfer. Reel Desk rejects requests for tools and treats returned captions as data.
- Audio is extracted to a private temporary directory. Closing the flow normally removes this copy. Crashes can leave temporary files. Codex and providers may retain data under their own policies. For manual handoff, the user controls uploads and the system clipboard may sync across devices.
- The standard app never runs Codex. Neither edition needs an AI account for recording, local captions or subtitle import.

## Preparing a notarized version

The optional maintainer script does not change the published releases. Run `./notarize.sh --check` to look for local tools and a valid signing identity without contacting Apple.

1. The enrolled account holder [creates a Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) using [a Keychain certificate signing request](https://developer.apple.com/help/account/certificates/create-a-certificate-signing-request/). Install the certificate on the Mac where the key was generated. Keep private keys out of the repository.
2. Use `xcrun notarytool store-credentials ReelDesk-Notary` and follow the secure prompts. If multiple signing identities are available, select the certificate fingerprint in `DEVELOPER_ID_HASH`. No passwords belong in the source tree or in shell arguments.
3. After reviewing the source and version, run `./notarize.sh --submit` to build, sign and [submit the app to Apple for notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The script checks acceptance, staples the ticket and verifies a fresh extraction before producing a separate archive and checksum under `dist/notarized.*`.
4. Test an actual browser download on another Mac. Update the installation copy and publish a new tagged release only after checking the notarized artifact. Keep original release checksums intact.
