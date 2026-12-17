# Zero Recap Offline App

Offline-first Android studio for Burmese speech, movie recaps and short-form
video editing. Models download once; after that, speech, subtitle handling and
rendering run entirely on the device. An optional Cloudflare Worker provides
account activation and the Telegram admin bot.

`Flutter 3.50.2` · `Dart 3.14` · `Android 8.0+ (minSdk 26)` · `Apache-2.0`

---

## Contents

- [Features](#features)
- [Screens](#screens)
- [Install](#install)
- [Build from source](#build-from-source)
- [Configuration](#configuration)
- [Testing](#testing)
- [Project structure](#project-structure)
- [Architecture](#architecture)
- [Security](#security)
- [Contributing](#contributing)
- [Credits](#credits)
- [License](#license)

---

## Features

| Area | What it does |
| --- | --- |
| **Offline TTS** | Four Nara Mini v1 voices (two female, two male), Burmese normalisation, English letter-to-sound fallback, WAV/MP3 export. |
| **Recap Studio** | Import a movie and an SRT, write or generate a script, edit cues, titles, watermarks and overlays, then render a narrated clip. |
| **Motion editor** | Text transitions, keyframes, overlays and a live preview pinned as the main screen. |
| **Movie editor** | Aspect and resolution presets, effects, in/out points and stream-copy export. |
| **Privacy** | Text and media stay on the device; only activation and optional AI helper calls use the network. |
| **Activation** | Email registration, admin approval, 6-digit verification, device locking and trial limits. |
| **Localisation** | Burmese (default) and English for every screen. |

## Screens

The app ships these top-level areas:

- **TTS** — text editor, voice cards, quota meter and a fixed action dock.
- **Recap** — pinned live preview, subtitle stream, timeline, tool tray and
  render system.
- **Settings** — preferences, AI and cloud, app and about groups.
- **About** — version, engine, licences and credits.

## Install

1. Download the latest APK from the [Releases](https://github.com/amkyawdev/nara-offline-app/releases) page.
2. Allow installation from unknown sources for your browser or file manager.
3. Install and open the app, then download a voice when prompted.

The release workflow publishes the APK for every push to `main`.

## Build from source

Requirements: Flutter 3.50.2, Android SDK 36, JDK 17.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The worker (optional, for your own activation service):

```bash
cd server
npm ci
npm test
npm run test:menus
node --check worker.js
```

## Configuration

The app reads its activation endpoint from a Dart define. The worker reads every
credential from its environment. **Names only — never commit values.**

| Name | Where it lives | Purpose |
| --- | --- | --- |
| `NARA_API_BASE` | `--dart-define` / CI variable | Activation API base URL |
| `NARA_DB` | Worker D1 binding | Registrations, licences, payments |
| `NARA_KV` | Worker KV binding | MX and update caches |
| `TELEGRAM_BOT_TOKEN` | Worker secret | Bot authentication |
| `ADMIN_CHAT_ID` | Worker secret | Chat allowed to run admin commands |
| `TG_WEBHOOK_SECRET` | Worker secret | Webhook path and header secret |
| `CLOUDFLARE_API_TOKEN` | CI secret | Worker deployment |
| `CLOUDFLARE_ACCOUNT_ID` | CI secret | Cloudflare account |
| `CHATANYWHERE_API_KEY` | Worker secret | Optional cloud AI helper |

Production secrets belong in `wrangler secret put` or the CI secret store, never
in the repository, issues or chat.

## Testing

- `flutter test` — 130+ widget and unit tests (recap, TTS, settings, auth,
  onboarding, goldens).
- `node --test server/test/menus.test.js` — bot menu and plan validation.
- `node --check server/worker.js` — worker syntax gate used by CI.

## Project structure

```
lib/                  Flutter app (features, controllers, services)
android/              Native bridge, signing and Gradle config
server/               Cloudflare Worker, D1/KV, Telegram bot and tests
prototype/onboarding/ Offline HTML prototype of the Get Started page
docs/                 Design maps, motion notes, checklists and auth states
test/                 Flutter tests and golden images
```

## Architecture

```
Flutter UI
  └─ controllers / providers
       └─ MethodChannel
            └─ Kotlin engine ── ONNX Runtime ── Nara voices ── ffmpeg export

Cloudflare Worker (server/)
  ├─ D1: registrations, licences, payments
  ├─ KV: caches
  └─ Telegram admin bot: approval, payments, password reset
```

## Security

- No secrets in source, logs, tests or issue text.
- The webhook verifies a path secret and the Telegram secret-token header.
- Account email and user identifiers are masked in the UI.
- Rotate any credential that was shared in a chat or committed by mistake.
- Deploy the worker from CI only; keep the previous version available for
  rollback.

## Contributing

1. Create a branch from `main`.
2. Keep changes small and reviewable; one concern per commit.
3. Run `flutter analyze` and `flutter test` before opening a pull request.
4. Describe the user-visible change and include screenshots for UI work.

## Credits

- Nara Mini v1 voices and model (Apache-2.0)
- CMU Pronouncing Dictionary (BSD-2)
- Noto Sans/Serif Myanmar and bundled subtitle fonts (OFL)
- Flutter, ONNX Runtime and the packages listed in `pubspec.yaml`

Verify each upstream licence before redistributing a build.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
