# Zero Recap Offline App

Offline-first Android studio for Burmese speech, movie recaps and short-form
video editing. Models download once; after that, speech, subtitle handling and
rendering run entirely on the device. An optional Cloudflare Worker provides
account activation and the Telegram admin bot.

`Flutter 3.50.2` · `Dart 3.14` · `Android 8.0+ (minSdk 26)` · `Apache-2.0`

## Contents

- [Features](#features)
- [Tech stack](#tech-stack)
- [Architecture](#architecture)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [Backend and activation](#backend-and-activation)
- [Telegram admin bot](#telegram-admin-bot)
- [API reference](#api-reference)
- [Testing](#testing)
- [Build and release](#build-and-release)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Credits](#credits)
- [License](#license)

## Features

| Area | What it does |
| --- | --- |
| Offline TTS | Four Nara Mini v1 voices (two female, two male), Burmese normalisation, English letter-to-sound fallback, WAV/MP3 export. |
| Recap Studio | Import a movie and an SRT, write or generate a script, edit cues, titles, watermarks and overlays, then render a narrated clip. |
| Motion editor | Text transitions, keyframes and overlays with a live preview pinned as the main screen. |
| Movie editor | Aspect and resolution presets, effects, in/out points and stream-copy export. |
| Image editor | Image and logo overlays with frames, shadows, opacity and layers. |
| Privacy | Text and media stay on the device; only activation and optional AI helper calls use the network. |
| Activation | Email registration, admin approval, 6-digit verification, device locking and trial limits. |
| Localisation | Burmese (default) and English for every screen. |

## Tech stack

| Layer | Technology |
| --- | --- |
| UI | Flutter 3.50.2 / Dart 3.14.2, Material UI |
| State | `ChangeNotifier` controllers, inherited settings scope |
| Native engine | Kotlin, `MethodChannel`, `EventChannel` |
| Inference | ONNX Runtime Android |
| Audio | `AudioTrack` streaming, Media3 playback |
| MP3 | LAME encoder |
| Backend | Cloudflare Workers (ES modules) |
| Storage | Cloudflare D1 (SQLite), KV cache |
| Bot | Telegram Bot API (webhook and inline keyboards) |
| CI/CD | GitHub Actions, release-signed APK |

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

Project layout:

```
lib/                  Flutter app (features, controllers, services)
android/              Native bridge, signing and Gradle config
server/               Cloudflare Worker, D1/KV, Telegram bot and tests
prototype/onboarding/ Offline HTML prototype of the Get Started page
docs/                 Design maps, motion notes, checklists and auth states
test/                 Flutter tests and golden images
```

## Getting started

Requirements: Flutter 3.50.2, Android SDK 36, JDK 17. Node 20+ only for the
worker.

```bash
flutter pub get
flutter analyze
flutter test
flutter run                 # device or emulator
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

## Configuration

The app reads its activation endpoint from a Dart define; the worker reads every
credential from its environment. Names only — never commit values.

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

Set production secrets with `wrangler secret put` or the CI secret store.

## Backend and activation

1. The app registers an email and device id (`POST /api/register`).
2. The admin approves the request in Telegram.
3. The user receives a 6-digit code; `POST /api/verify` exchanges it for a
   licence bound to that device.
4. Blocking, resetting or revoking is an admin action; the app checks the status
   on launch.

Payment review and password reset are handled in the same bot and are limited to
the configured admin chat.

## Telegram admin bot

The bot is admin-only. Other chats receive a short refusal and can use `/myid`
to read their chat id. Use a private chat, not a group.

| Command | Behaviour |
| --- | --- |
| `/start`, `/help` | Bot help and command list |
| `/users [status]` | Recent users with `USER_ID` |
| `/free`, `/paid` | Trial and paid user lists |
| `/pending` | Pending registrations |
| `/approve`, `/reject` | Pick a user, then approve or reject |
| `/code` | Issue a new 30-minute code |
| `/block`, `/unblock` | Revoke or restore access |
| `/reset` | Clear the code, licence and device binding, then issue a new code |
| `/stats`, `/logs` | Counts and recent admin actions |
| `/myid` | Show the sender's chat id |
| `/cancel` | Clear a pending selection |

Action commands open a user list; select with `user 1`, `#1` or `1`. A pending
selection expires after 10 minutes.

## API reference

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/api/health` | Health and configured-binding booleans |
| `POST` | `/api/register` | Register email and device, returns `userId` |
| `POST` | `/api/verify` | Verify email, user, code and device, returns a licence |
| `POST` | `/api/status` | Status for an email, optionally with the stored licence |
| `POST` | `/tg/<secret>` | Telegram webhook |

Register request and response:

```json
{ "email": "user@example.com", "deviceId": "android-id" }
```

```json
{ "ok": true, "status": "pending", "requestId": "a1b2c3d4e5f6", "userId": 7 }
```

Verify request and response:

```json
{ "email": "user@example.com", "userId": 7, "code": "123456", "deviceId": "android-id" }
```

```json
{ "ok": true, "status": "active", "userId": 7, "license": "<token>" }
```

A second device using the same code receives `409 device_mismatch`.

## Testing

- `flutter test` — widget and unit tests across recap, TTS, settings, auth,
  onboarding and goldens.
- `node --test server/test/menus.test.js` — bot menu and plan validation.
- `node --check server/worker.js` — worker syntax gate used by CI.

## Build and release

- The `Release APK` workflow builds and publishes the APK on every push to
  `main` and can be dispatched manually.
- The `Deploy Worker` workflow deploys the worker after the required secrets
  exist in the repository.
- Deploy from CI only, and keep the previous worker version available for
  rollback.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| No voice installed | Open Settings → Voices and download a voice |
| MP3 sounds different | Set speed to 1.00×; use WAV for exact model output |
| Cannot find an export | Check `Downloads/` — the app shows the saved path |
| Activation pending | Wait for admin approval, then verify the 6-digit code |
| Device locked | Contact the admin; reinstalling does not unlock a new account |

## Security

- No secrets in source, logs, tests or issue text.
- The webhook verifies a path secret and the Telegram secret-token header.
- Account email and user identifiers are masked in the UI.
- Rotate any credential that was shared in a chat or committed by mistake.

## Credits

- Nara Mini v1 voices and model (Apache-2.0)
- CMU Pronouncing Dictionary (BSD-2)
- Noto Sans/Serif Myanmar and bundled subtitle fonts (OFL)
- Flutter, ONNX Runtime and the packages listed in `pubspec.yaml`

Verify each upstream licence before redistributing a build.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
