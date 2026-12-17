# Zero Recap Offline App

An offline-first Android studio for Burmese speech, movie recaps and short-form
video editing. Text-to-speech, subtitle handling and rendering run on the device
after a one-time model download; the optional activation service and admin bot
run on Cloudflare Workers.

**Version 3.0.1 (20041)** · Apache-2.0 · Flutter 3.50.2 / Dart 3.14

## Highlights

- **Offline TTS** — four Nara Mini v1 voices (two female, two male), Burmese
  text normalisation, English letter-to-sound fallback and WAV/MP3 export.
- **Recap Studio** — import a movie and an SRT, write or generate a script,
  edit subtitles, titles, watermarks and overlays, then render a narrated clip.
- **Motion and Movie editors** — keyframes, transitions, effects, aspect and
  resolution presets, timeline scrubbing and a full-screen player.
- **On-device privacy** — text and media never leave the phone; only the
  optional activation and AI helper calls reach the network.
- **Activation** — email registration, admin approval, 6-digit verification and
  device locking, handled by the Telegram bot in `server/`.

## Architecture

```
Flutter UI  ->  controllers/providers  ->  MethodChannel  ->  Kotlin engine
                                                              |-- ONNX Runtime
                                                              |-- Nara voices
                                                              `-- ffmpeg export
Cloudflare Worker (server/)  ->  D1 (registrations, licences) + KV (cache)
                             `->  Telegram admin bot (approval, payments)
```

| Layer | Location |
| --- | --- |
| App UI, controllers, services | `lib/` |
| Native engine bridge | `android/` |
| Activation API and Telegram bot | `server/` |
| Design tokens and shared widgets | `lib/app/` |
| Strings (Burmese and English) | `lib/core/settings/app_strings.dart` |
| Tests | `test/`, `server/test/` |

## Requirements

- Flutter 3.50.2 (Dart 3.14), Android SDK 36, JDK 17
- Node.js 20+ for the worker and its tests
- A Cloudflare account only if you deploy your own activation service

## Build and test

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The worker:

```bash
cd server
npm ci
npm test              # existing worker tests
npm run test:menus    # menu and plan unit tests
node --check worker.js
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
| `CLOUDFLARE_API_TOKEN` | CI secret | Worker deploy |
| `CLOUDFLARE_ACCOUNT_ID` | CI secret | Cloudflare account |
| `CHATANYWHERE_API_KEY` | Worker secret | Optional cloud AI helper |

Local development uses placeholder values; production secrets are set through
`wrangler secret put` or the CI secret store. See `.env.example`-style guidance
in `server/README.md` and never paste real values into issues or chat.

## Activation flow

1. The app registers an email and device id (`POST /api/register`).
2. The bot notifies the admin, who approves or rejects the request.
3. The user receives a 6-digit code; `POST /api/verify` exchanges it for a
   licence bound to that device.
4. Revoking, blocking or resetting a licence is an admin action; the app checks
   the status on launch.

Payment and password-reset handling live in the worker and are documented for
maintainers in `server/README.md`. No credentials, activation codes or licence
tokens are ever shown in the app UI or logs.

## Deployment

- The app APK is built and published by the `Release APK` GitHub Actions
  workflow on pushes to `main`.
- The worker is deployed by the `Deploy Worker` workflow (`workflow_dispatch`)
  after the required secrets exist in the repository.
- Deploy from CI only. Do not deploy from a workstation with pasted keys, and
  keep the previous worker version available for rollback.

## Security

- Secrets are stored only in Worker secrets and the CI secret store.
- The webhook verifies a path secret and the Telegram secret-token header.
- Account email and user identifiers are masked in the UI.
- Rotate any credential that was ever shared in a chat or committed by mistake.

## Credits

- Nara Mini v1 voices and model (Apache-2.0)
- CMU Pronouncing Dictionary (BSD-2)
- Noto Sans/Serif Myanmar and bundled subtitle fonts (OFL)
- Flutter, ONNX Runtime and the packages listed in `pubspec.yaml`

Licence texts are included with the models and fonts they cover; verify each
upstream licence before redistributing a build.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
