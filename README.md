# Reel Desk

Record yourself with your MacBook camera. Check the vertical crop while you talk, review the take and add captions on the same Mac.

**[Download for Mac](https://github.com/shayanahmad7/reel-desk/releases/latest/download/Reel-Desk-Mac.zip)**　·　[First launch](#install)　·　[Release notes and checksum](https://github.com/shayanahmad7/reel-desk/releases/latest)　·　[Website](https://reeldesk-mac.vercel.app/)

macOS 14 or later · Apple silicon and Intel · Free to use

[![A speaker at his laptop, centered in the bright 9:16 recording area in Reel Desk](site/viewfinder.webp?v=2)](https://reeldesk-mac.vercel.app/)

## Pick an edition

| Download | Caption options | Mac permissions |
| --- | --- | --- |
| [Reel Desk](https://github.com/shayanahmad7/reel-desk/releases/latest/download/Reel-Desk-Mac.zip) | On-device speech, SRT files, pasted subtitles and optional manual audio handoff | App Sandbox and hardened runtime |
| [Reel Desk AI](https://github.com/shayanahmad7/reel-desk/releases/latest/download/Reel-Desk-AI-Mac.zip) | Everything above plus [ChatGPT audio transcription](#chatgpt-captions) through Codex | Hardened runtime, outside App Sandbox to launch Codex |

Both downloads are free. You can install them side by side. They share your Movies folders and ask for camera and microphone permissions separately.

## Install

1. Download **Reel-Desk-Mac.zip** or **Reel-Desk-AI-Mac.zip** from [Releases](https://github.com/shayanahmad7/reel-desk/releases/latest). The source archives are for developers. To check the ZIP, run `shasum -a 256 ~/Downloads/Reel-Desk-Mac.zip` (substitute the AI filename if applicable) and compare the entire result with the release page.
2. Unzip it, drag the app to Applications and open it.
3. This build is ad-hoc signed. It has **no Apple Developer ID signature or notarization**. macOS may block first launch. Only if you trust the source, follow [Apple’s instructions for opening a verified download](https://support.apple.com/en-us/102445) under System Settings → Privacy & Security. Keep Gatekeeper enabled. Stop if macOS reports malware or damage, or if the checksum differs. You can also [build from source](#build-from-source).

Recording and local captions work without Homebrew, Python, FFmpeg, an account or a subscription.

## Record your first take

Click **Start camera** and allow camera and microphone access. Put your eyes near the upper third of the bright area. Check the sound meter as you speak. Press **Space**, wait for the countdown and press **Space** again to save. Click Play to review.

| Control | What it does |
| --- | --- |
| Wide | Shows the room and dims everything outside the saved frame. |
| Frame | Shows only the 9:16 crop. |
| Closer | Magnifies the preview for a focus check. Double-click toggles back to Frame. |
| Sliders | Choose a camera, mic or countdown. The three-second test records a temporary clip, checks both tracks and attempts to delete it. |
| Grid, mirror, opening line | Change the preview. The saved take stays clean and unmirrored. |
| Control + Command + F | Toggle full screen. |
| Escape | Cancel the countdown. |
| Crossed-out camera | Turn the preview and microphone off. |

Takes are H.264/AAC MOV files at 1080 × 1920. A landscape source is cropped centrally and scaled up, so the result may be softer than a native portrait feed. Frame rate depends on your hardware. Allow at least 850 MB free before recording.

## Caption a take

Select **Caption** after recording or open an existing 1080 × 1920 movie up to ten minutes long. Choose one of the following.

- **Auto captions** asks for speech permission and requires on-device US English recognition. Availability depends on your Mac and installed speech resources. Speech is processed in 45-second sections. Check names, punctuation, and words near those boundaries.
- **Choose SRT** imports a UTF-8 subtitle file. Use short phrases with non-overlapping times. The limit is 256 KiB and 2,000 cues. Shorten lines that cannot fit in two rows.

Each export gets a new folder with **Review.mp4** and **Captions.srt**. The MP4 has white captions in the lower part of the frame. Keep that area clear. To fix wording, edit the SRT, reopen the original take and choose that SRT. Review the full result before sharing.

### ChatGPT captions

1. Open **Reel Desk AI**. Install the current [ChatGPT Mac app](https://openai.com/chatgpt/desktop/) with Codex in Applications if needed. Reel Desk looks for an OpenAI-signed native Codex client. See [compatibility](SECURITY.md#connected-edition) if setup fails.
2. Click **Set up ChatGPT captions** with the camera off. Reel Desk checks the existing Codex sign-in. If needed, choose **Sign in** and finish in your browser. This can replace a shared Codex login. Manage your account in Codex. No API key is required.
3. Record a take or open a 1080 × 1920 movie. Select **Caption → ChatGPT via Codex**. Verify the account, model and number of requests. **Send audio** shares the sound, including background conversations, with OpenAI. Only send material you have permission to share.
4. Review and edit the timed subtitles. Click **Export** to save a separate captioned copy. Cancelling discards the draft. Check speech near two-minute boundaries, proper names and timing.

This uses [Codex with your ChatGPT plan](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan). Your allowance, credits, workspace billing and data policies apply. Each segment of up to two minutes uses one request. Retries can consume additional usage. Cancelling cannot recall a request already sent. Reel Desk never falls back to a [separately billed OpenAI API account](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform).

Availability depends on your account, model and client version. Older clients may lack isolated sessions or audio input. If setup fails, update Codex, check your login or use a different caption method. The camera and local options work independently.

### Gemini or another app

Both editions offer **Caption → Gemini or another app**. Choose **Open Gemini** or **Use another app**. Reel Desk copies a generic subtitle request to the clipboard and shows a temporary **Speech.m4a** in Finder. Attach it yourself in an audio-capable chat and paste the request. Return to Reel Desk, choose **Paste subtitles**, paste the SRT response with Command + V and check it before exporting. You can also choose **Caption → Paste SRT** directly. Check [Gemini attachment limits](https://support.google.com/gemini/answer/14903178) or your provider’s rules. This is a manual transfer. Your provider controls cost and retention.

## Privacy

The camera and mic start off. Neither edition uploads takes automatically. Auto captions requires on-device recognition. Standard Reel Desk has no network entitlement. The sandbox allows camera and audio input with consent, read/write access to Movies, and read access to files you select. Reel Desk AI can launch Codex to check sign-in and model access. It sends an audio-only copy through Codex after you confirm each take. Reel Desk has no analytics, account database or server that receives recordings. The website is a separate static page hosted on Vercel. Its interactive demo plays a silent sample clip and never opens the camera or microphone.

- `~/Movies/Reel Desk/Takes/` holds originals.
- `~/Movies/Reel Desk/Edits/` holds captioned copies and subtitles.
- Temporary test movies and speech segments are removed on normal completion. A crash or file error may leave temporary files. Your own backups or sync tools can copy local files.

Deleting the app leaves your videos in place. See [Security](SECURITY.md) for reporting and verification.

## Build from source

Use a Mac with current Apple Command Line Tools and the macOS SDK. The release was built with Swift 6.2.1 in Swift 5 language mode.

```sh
git clone https://github.com/shayanahmad7/reel-desk.git
cd reel-desk
git checkout v1.1.0
./build.sh
./package.sh
```

The build compiles both architectures, creates the icon, signs the app locally and writes `dist/Reel Desk.app`. Packaging checks both slices, reopens the ZIP, verifies its contents and writes `dist/SHA256SUMS.txt`. Local builds can have different checksums.

To also build and package the connected edition, run `./build.sh --ai` and then `./package.sh --with-ai` after building the standard edition.

**Optional tests** require FFmpeg with VideoToolbox, ffprobe and Python 3. They use generated media and leave the camera off.

```sh
./Tests/record.sh
./Tests/export.sh
./Tests/connect.sh
```

The first test encodes two minutes through the recording path and checks all 3,600 frames and both durations. The second checks subtitle parsing, invalid inputs, rendering, pixel changes and audio/video decoding. The third checks audio extraction, metadata removal, isolation checks, sign-in URLs and captions offline. To send a short synthetic speech sample through your signed-in ChatGPT account and test the render, run `./Tests/connect.sh --live`. This uses account allowance or credits.

## Credits and use

The [Atkinson Hyperlegible Next](site/fonts/Atkinson-OFL.txt) medium instance and [Barlow Condensed](site/fonts/Barlow-OFL.txt) semibold font are distributed under the SIL Open Font License. The [interactive demo](https://reeldesk-mac.vercel.app/) combines Reel Desk’s SwiftUI controls with [stock footage of a speaker at his laptop](https://mixkit.co/free-stock-video/guy-facing-in-the-middle-of-a-video-call-on-10457/) under the [Mixkit Stock Video Free License](https://mixkit.co/license/). The example subtitles illustrate placement. The footage is silent.

Copyright © 2026 shayanahmad7. You may download, build and run Reel Desk for free, including for commercial videos. You retain the rights to your own footage. Other rights in the app and source are reserved. The app is provided as is, without warranty.
