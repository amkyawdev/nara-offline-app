<p align="center">
  <img src="assets/branding/favicon.png" width="88" alt="Zero Recap logo">
</p>

<h1 align="center">Zero Recap</h1>

<p align="center">
  <strong>Offline Burmese TTS, movie recaps and short-form video editing for Android.</strong>
</p>

<p align="center">
  <a href="https://github.com/amkyawdev/nara-offline-app/actions/workflows/release-apk.yml"><img alt="Release APK" src="https://github.com/amkyawdev/nara-offline-app/actions/workflows/release-apk.yml/badge.svg"></a>
  <a href="https://github.com/amkyawdev/nara-offline-app/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/amkyawdev/nara-offline-app?display_name=tag"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/license-Apache--2.0-blue.svg"></a>
  <img alt="Platform" src="https://img.shields.io/badge/platform-Android%208.0%2B-3ddc84">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.50.2-02569B">
</p>

---

Zero Recap is an offline-first Android studio for Burmese speech and video
recaps. Voice models download once; after that, text-to-speech, subtitle
handling, editing and rendering run on the device. An optional Cloudflare Worker
provides account activation and the Telegram admin bot.

## Table of contents

- [Why Zero Recap](#why-zero-recap)
- [Features](#features)
- [Screens](#screens)
- [Install](#install)
- [Build from source](#build-from-source)
- [Architecture](#architecture)
- [Project structure](#project-structure)
- [Configuration](#configuration)
- [Activation](#activation)
- [Telegram admin bot](#telegram-admin-bot)
- [API reference](#api-reference)
- [Testing](#testing)
- [Release process](#release-process)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Contributing](#contributing)
- [Credits](#credits)
- [License](#license)

## Why Zero Recap

- **Works without internet.** Models live on the device; the editor never needs
  a connection.
- **Built for Burmese.** Four Nara Mini v1 voices, Myanmar script normalisation
  and a Burmese-first interface with full English support.
- **End-to-end recap workflow.** Movie and SRT in, narrated and subtitled clip
  out, with motion, overlays and effects in between.
- **Private by default.** Text and media stay on the phone; only activation and
  optional AI helper calls reach the network.

## Features

| Module | Capabilities |
| --- | --- |
| **TTS** | Four voices, speed control, live quota meter, WAV/MP3 export, fixed action dock. |
| **Recap** | Pinned live preview, subtitle stream, timeline, tool tray, script generation, scene detection and a render system with auto-scene on/off. |
| **Motion** | Text transitions, title/subtitle/watermark layout, keyframes and overlays. |
| **Movie** | Aspect and resolution presets, effects, in/out points and stream-copy export. |
| **Image** | Image and logo overlays with frame, border, shadow, opacity and layers. |
| **Settings** | Grouped preferences, system/light/dark theme, storage and voice storage, quota, updates and account. |
| **About** | Version, engine, licences and credits. |

## Screens

| TTS Studio | Recap Studio |
| :---: | :---: |
| <img src="docs/screenshots/tts.png" width="150" alt="TTS Studio"> | <img src="docs/screenshots/recap.png" width="250" alt="Recap Studio"> |
| Editor, voice cards, quota and playback dock | Live box player, timeline and tool dock |

| Settings | About |
| :---: | :---: |
| <img src="docs/screenshots/settings.png" width="250" alt="Settings"> | <img src="docs/screenshots/about.png" width="250" alt="About"> |
| Preferences, AI and cloud, storage | App info, version and admin contact |

> Captured from version 3.0.5 (build 20045) on a 390 × 844 viewport. See
> [`docs/device-tests`](docs/device-tests) for the manual checklist.

## Install

1. Download the latest APK from [Releases](https://github.com/amkyawdev/nara-offline-app/releases).
2. Allow installation from unknown sources for your browser or file manager.
3. Open the app and download a voice when prompted.

Requirements: Android 8.0 (API 26) or newer.

## Build from source

Prerequisites: Flutter 3.50.2, Android SDK 36, JDK 17. Node 20+ is only needed for
the worker.

```bash
flutter pub get
flutter analyze
flutter test
flutter run                  # device or emulator
flutter build apk --release
```

Worker:

```bash
cd server
npm ci
npm test
npm run test:menus
node --check worker.js
```

## Architecture

```mermaid
flowchart LR
  UI[Flutter UI] --> C[Controllers and providers]
  C --> MC[MethodChannel]
  MC --> K[Kotlin engine]
  K --> ORT[ONNX Runtime]
  K --> FF[ffmpeg export]
  C -. optional .-> W[Cloudflare Worker]
  W --> D1[(D1)]
  W --> KV[(KV)]
  W --> TG[Telegram admin bot]
```

The worker only handles activation, payments and account administration. All
speech, editing and rendering work happens on the device.

## Project structure

```
lib/                    Flutter app
  app/                  theme, palette, shared widgets
  core/                 settings, quota, storage, platform bridge
  features/             tts, recap, image editor, voices, auth, settings, about
android/                Kotlin bridge, Gradle, signing
server/                 Cloudflare Worker, D1/KV schema, Telegram bot, tests
prototype/onboarding/   Offline HTML prototype of the Get Started page
docs/                   design maps, motion notes, checklists, auth states
test/                   widget, unit and golden tests
```

## Configuration

The app reads its activation endpoint from a Dart define; the worker reads every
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

## Activation

1. The app registers an email and device id (`POST /api/register`).
2. The admin approves the request in Telegram.
3. The user receives a 6-digit code; `POST /api/verify` exchanges it for a
   licence bound to that device.
4. Blocking, resetting or revoking is an admin action; the app checks status on
   launch.

## Telegram admin bot

Admin-only. Other chats receive a short refusal and can use `/myid`. Use a
private chat, not a group.

| Command | Behaviour |
| --- | --- |
| `/start`, `/help` | Help and command list |
| `/users [status]`, `/free`, `/paid` | User lists |
| `/pending` | Pending registrations |
| `/approve`, `/reject` | Pick a user, then approve or reject |
| `/code`, `/reset` | Issue a new 30-minute code |
| `/block`, `/unblock` | Revoke or restore access |
| `/stats`, `/logs` | Counts and recent admin actions |
| `/myid`, `/cancel` | Chat id and pending-selection reset |

## API reference

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/api/health` | Health and configured-binding booleans |
| `POST` | `/api/register` | Register email and device |
| `POST` | `/api/verify` | Verify code and return a licence |
| `POST` | `/api/status` | Account status for an email |
| `POST` | `/tg/<secret>` | Telegram webhook |

```json
// POST /api/register
{ "email": "user@example.com", "deviceId": "android-id" }

// 200
{ "ok": true, "status": "pending", "requestId": "a1b2c3d4e5f6", "userId": 7 }
```

```json
// POST /api/verify
{ "email": "user@example.com", "userId": 7, "code": "123456", "deviceId": "android-id" }

// 200
{ "ok": true, "status": "active", "userId": 7, "license": "<token>" }
```

A second device using the same code receives `409 device_mismatch`.

## Testing

```bash
flutter test                                  # widget, unit and golden tests
node --test server/test/menus.test.js         # bot menus and plan validation
node --check server/worker.js                 # worker syntax gate
```

## Release process

1. Merge to `main`; the `Release APK` workflow builds, signs and publishes the
   APK and attaches it to the release.
2. The `Deploy Worker` workflow deploys the worker from CI after the required
   secrets exist.
3. Keep the previous worker version available for rollback, and never deploy
   from a workstation with pasted credentials.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| No voice installed | Settings → Voices, download a voice |
| MP3 sounds different | Use speed 1.00× or export WAV |
| Export missing | Check `Downloads/`; the app shows the saved path |
| Activation pending | Wait for admin approval, then verify the code |
| Device locked | Contact the admin; reinstalling does not unlock a new account |
| APK will not install | Uninstall the old build first, then install the release APK |

## Security

- No secrets in source, logs, tests or issue text.
- The webhook verifies a path secret and the Telegram secret-token header.
- Account email and user identifiers are masked in the UI.
- Rotate any credential that was shared in a chat or committed by mistake.

## Contributing

- One concern per pull request; keep diffs small and reviewable.
- Run `flutter analyze` and `flutter test` before opening a PR.
- Describe the user-visible change and include screenshots for UI work.
- Use conventional commit subjects (`feat:`, `fix:`, `docs:`, `test:`).

## Credits

- Nara Mini v1 voices and model — Apache-2.0
- CMU Pronouncing Dictionary — BSD-2
- Noto Sans/Serif Myanmar and bundled subtitle fonts — OFL
- Flutter, ONNX Runtime and the packages listed in `pubspec.yaml`

Verify each upstream licence before redistributing a build.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
