# Zero Recap Offline App

**Motion · Movie · TTS · Recap · Render** — a fully offline Burmese speech and recap studio for Android, powered by the Nara Mini v1 ONNX model.

[![Flutter](https://img.shields.io/badge/Flutter-3.50.2-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14.2-0175C2?logo=dart)](https://dart.dev)
[![Android](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android)](https://developer.android.com)
[![Cloudflare Workers](https://img.shields.io/badge/Backend-Cloudflare_Workers-F38020?logo=cloudflare)](https://workers.cloudflare.com)
[![ONNX Runtime](https://img.shields.io/badge/Inference-ONNX_Runtime-005CED)](https://onnxruntime.ai)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue)](LICENSE)

<p align="center">
  <img src="assets/branding/favicon.png" alt="Zero Recap Offline App" width="112" />
</p>

<p align="center">
  <b>Motion · Movie · TTS · Recap · Render · Zero ONNX branding · Admin-gated activation</b>
</p>

---

## Overview

Zero Recap Offline App turns Burmese text into natural speech and builds a
narrated offline recap from a local video's SRT cues. The Studio screen opens
five editors: Motion, Movie, TTS, Recap and Render. Everything runs **on the
phone** after the one-time model downloads.

Activation uses **Gmail + Password**. The app calls the Cloudflare Worker
(`/api/register` or `/api/login`); the worker hashes the password with PBKDF2
(120k iterations, per-user salt), auto-approves the account and issues the
license immediately, so the app unlocks without a 6-digit code. The legacy
code flow (`/api/verify`) still works for older accounts. Passwords are never
stored in plain text.

**Forgot password:** the app sends `POST /api/reset-request` with the Gmail and
a new password. The worker stores it as a pending hash and messages the admin
with Approve / Reject. Approving replaces the stored hash (the user is told in
Telegram when a chat id is known); rejecting clears it. Requests are capped at
3 per user per day. The approved free allowance is:

- **TTS generation:** 4
- **Recap:** 1
- **Embedded subtitles / on-device ASR:** 5 per day, payment-approved accounts only
- **Payment-approved accounts:** unlimited TTS and Recap usage

The free trial lasts **1 month (30 days)** from activation. Registrations are
approved automatically by the bot; the admin only handles payments.

A new admin approval code issues a new license and resets the free allowance.

- **App name:** Zero Recap Offline App
- **Description:** Motion, Movie, TTS, Recap and Render studio
- **Package name:** `com.myanmar.tts`
- **Live API / admin bot:** private deployment — set your own
  `NARA_API_BASE` and bot token (see Configuration)

### Pro editor layout (2.6.0)
- Bottom navigation stays **Studio / Recap / Settings / About**; Voice Clone is
  removed. The navigation turns dark while Recap is open.
- Recap is a dark CapCut-style editor: a full-height preview canvas with
  safe-area guides, a video/subtitle/audio timeline with playhead, a fixed
  three-tool rail, and the Recap source panel below it.
- Tool rail: **Motion**, **Movie**, **Render**. Each opens a 70%-scrim sheet.
- The Recap panel (video, SRT, image, audio, AI script/translate/prompts,
  scenes, voice) is always on the page, so there is no duplicate Recap tool.
- Motion owns Title, Text styling, SVG animation cards, keyframes and live
  touch; subtitles open from their own compact card.
- Movie owns size, resolution, SVG effect cards and In/Out scene ranges.
- TTS stays on the bottom navigation; Render owns export.
- All dialogs use a 70% scrim and compact controls.

### Overlay targets match Title/Watermark (2.2.9)
- Choosing **Logo** or **Text cover** in the live-view target dropdown now uses
  the exact same system as Title / Subtitles / Watermark: drag anywhere on the
  video to move it, pinch to resize, handles stay visible, and the Reset button
  re-centres it.
- Intro cards stay visible while they are the active target, so they no longer
  vanish when you touch or move them.

### Google Sign-In (2.2.7)
- `google_sign_in` 7 needs a **Web OAuth client ID** on Android. The app now
  tries the lightweight (no server ID) flow first and only falls back to the
  interactive flow when `GOOGLE_SERVER_CLIENT_ID` is defined
  (`--dart-define`, wired to a GitHub secret in the release workflow).
- Configuration errors show a clear Burmese message instead of the raw
  `clientConfigurationError` exception.
- The release APK is signed with SHA-1
  `6D:27:82:21:F9:4D:62:DD:36:57:6E:E5:B1:03:6A:9E:82:41:BA:8A`; the Android
  OAuth client for `com.myanmar.tts` must include it.

### Update install fix (2.2.6)
- The versionCode jumps to **20006**, above any earlier split-ABI build, so the
  APK can replace an existing install instead of being rejected as a downgrade.
- Text covers and logos are both in the live-view target dropdown
  (`Text cover` / `Logo`), so the same drag-and-pinch system moves them.
- Edit mode keeps intro cards visible while dragging, and the image picker has
  a timeout so a cancelled pick can never block the next upload.

### Image editor fixes (2.2.3)
- The Image tool now has exactly three buttons: **Template**, **Logo** and
  **Text cover** (library, layers and safe area stay as icon actions).
- **Logo** joins Title / Subtitles / Watermark in the live-view target
  dropdown: choose it, then drag and pinch on the video to move and resize the
  selected logo, same as the other elements.
- Seven text-cover cards (Rounded, Square, Pill, Gradient, Glass, Outline,
  Neon) and five logo frames (Circle, Heart, Rounded, Square, Hexagon).
- Tapping an item no longer clears the selection; handles are larger, and
  pinch / corner drag resize works in both the Image tool and the layout
  dropdown.
- Templates stay visible while editing and are timed to the first 2.5 s in the
  export; uploads render even before the video loads.
- A play/pause badge keeps the live view running while editing.

### Templates as intro cards (2.2.2)
- Text covers and uploaded templates are **design cards**, not text fields:
  pick one and it is shown automatically for the first **2.5 s** of the video
  (adjustable with the Intro slider), then fades out.
- Uploaded **templates** (`+ Template`) drop in as an intro card; **logos** and
  images stay on screen like the title/subtitles/watermark and use the same
  touch system on the live view (drag, pinch, two-finger rotate, handles).
- **Logo Design** and template pickers are visual cards; the library lets you
  **replace** an image/logo, and the selected overlay has an **Update image**
  button.
- Intro cards are drawn in the export as a timed overlay, so the 2.5 s window
  matches the preview.

### Image Overlay & Logo Editor (2.2.0)
A new **Image** site inside the Recap page edits overlays directly on the
movie's live view (no extra menu tab):
- Upload PNG/JPG/WEBP (multi-select) into an on-device library; logos get
  transparent shapes; every upload can be replaced or deleted.
- Five text-cover templates: Rounded, Square, Pill, Gradient and Glass, each
  with fill, opacity, border, corner radius, shadow, size and alignment.
- Logos and images support Circle, Heart, Rounded and Square masks, border,
  shadow, opacity, rotation, zoom, fit/cover and horizontal/vertical flip.
- Touch editing on the live view: drag, pinch, two-finger rotate, corner
  handles, double tap to edit, long press for the layer menu, plus undo/redo,
  duplicate, delete, lock, bring forward/backward and snap to centre.
- One overlay model (`OverlayItem`, normalised 0..1) is shared by the preview,
  the recap live view and the Media3 export, so nothing shifts between preview
  and render. The Kotlin renderer draws the same shapes with Android Canvas.

### Recap length in minutes (2.1.3)
- The Recap page now offers **2 မိနစ် / 3 မိနစ် / 5 မိနစ်** chips instead of a
  seconds slider, and the summary reads e.g. `Recap အရှည်: 2 မိနစ်`.
- The default target is 2 minutes; the internal cap rose from 3 to 10 minutes so
  the 4–6 minute prompt presets are no longer truncated.
- `recapDurationLabel()` formats mixed lengths (`1 မိနစ် 30 စက္ကန့်`) and is
  unit tested.

### Narration safety and faster fallbacks (2.1.2)
- A narrated render never uses stream copy: with **Nara အသံ** on, the export
  switches to the Media3 path automatically and the Stream Copy switch is
  disabled, so the voice can no longer be dropped silently.
- If narration is requested but the TTS output is missing or empty, the render
  now fails with a clear message instead of producing a silent video.
- An audio failure skips the 720p retry (which would fail the same way), so a
  fallback no longer encodes twice.
- A device that cannot mux the copy turns the Stream Copy switch off for the
  rest of the session instead of retrying on every render.

### Auto Script (2.3)
- New **Auto Script (AI)** card: pick **2 / 3 / 5 minutes**, and the worker
  studies the transcript and writes a Burmese recap script (hook, plot beats,
  ending) sized to that speaking time.
- The script comes back as timestamped scenes; **Narration အနေနဲ့ သုံး** replaces
  the cues so the TTS narration and subtitles read the recap instead of the raw
  translation.
- The duration picker is gone from the Render card; length is chosen once in
  Auto Script.
- ModelScope `DeepSeek-V4.1-Flash` writes the script (`enable_thinking: false`),
  Groq `gpt-oss-120b` is the fallback. Long transcripts are summarised in
  chunks before the final script so long movies still fit the context.
- **Paid users and the admin only.** Daily limits follow the approved payment
  amount: 3,000 → 5, 5,000 → 10, 25,000 → 15 (Auto Script and Translate each).
  Admin has no limit. The worker returns `403 payment_required` for unpaid or
  expired accounts, and the app disables both cards with a lock hint.
- Image editor and watermark are paid-only; paid users can use them freely.

### Groq Whisper + ModelScope translation (2.3)
- ASR: **Burmese** (freococo, offline), **Whisper** (Tiny, offline),
  **Groq** (cloud, `whisper-large-v3-turbo`) and **Gemini** (optional, user key).
- Translation: **Auto Model** (ModelScope `DeepSeek-V4.1-Flash` behind the
  worker), **Groq** (`gpt-oss-120b` fallback), **Gemini** (optional, user key)
  and **Offline** (bundled EN→MY NMT). ChatAnywhere is gone.
- Gemini keys are entered in **Settings → Gemini API key (optional)** and sent
  with each request; the worker calls the Gemini endpoint, the app never does.
- No API keys on the device: the worker holds `MODELSCOPE_API_KEY` and
  `GROQ_API_KEY`, and `/api/health` only reports whether they are configured.
- ModelScope requests send `enable_thinking: false` so subtitle translation
  returns plain text instead of reasoning output.
- Smaller engine tiles, compact buttons and fewer helper lines on both cards.

### Stream copy export (2.1)
- New **Stream Copy** switch on the Recap page cuts and joins the selected
  ranges with the NDK media muxer (`AMediaExtractor` + `AMediaMuxer`, C++ in
  `android/app/src/main/cpp`): encoded samples are copied, nothing is decoded
  or re-encoded, so a 10-minute cut takes seconds and keeps the source quality.
- It keeps the source resolution, frame rate and audio, and writes the source
  rotation into the MP4. Subtitles, title, watermark and Nara narration are not
  burned in; those requests keep using the Media3 Transformer path, and a
  failed copy falls back to it automatically.
- Cuts land on the previous keyframe, so a segment can start up to one GOP
  earlier than requested.

### Recap page updates (feature/zero-recap-offline-update)
- 13 Myanmar subtitle fonts: Noto Sans/Serif Myanmar, Padauk, Pyidaungsu,
  Myanmar3, Masterpiece Uni Round, Cherry Unicode, Jasmine Unicode, Gantgaw,
  Myanmar Angoun, KT Unicode, MON3 Anonta and Akkhayar
- Compact Video/SRT import buttons with 14 px icons
- Translation engine picker: Auto Model (ModelScope), Groq, Gemini, Offline
- ASR engine picker: On-device freococo, Whisper (Tiny), Groq or Gemini
- Worker `/api/asr` uses Workers AI Whisper, then Groq Whisper as fallback

## What's new in 2.0

### Offline Recap
- Import a local video and an SRT file, extract the video's embedded subtitles,
  or transcribe the audio **on-device** with the Burmese ASR model
- Select evenly spaced cues for the target recap length
- Render an MP4 on the phone: cuts, burned subtitles, title and watermark
- Add Nara narration mixed under the selected segments
- Zero ONNX **Prompt Gallery** (10 presets with demo previews) and **Effects & Motion**
- Subtitle editor: position, alignment, size, max lines, text colour, background
  colour and opacity, plus 13 Myanmar fonts
- In-app video player for the source clip, prompt demos and the rendered MP4
- 13 Myanmar subtitle fonts, 720 × 1280 or 1080 × 1920 output
- Export subtitles as SRT, ASS or VTT, plus a versioned pipeline-job JSON
- Source video is not modified; everything runs offline after the voice is installed
- **Watermark editing is unlocked only after the payment is approved**
- Translate the SRT cues to Burmese through the worker with **Auto Model
  (ModelScope)**, **Groq**, or a **Google (HTTP)** fallback (10 requests/day
  per license)

### Whisper ASR (cloud)
- Select **Groq** in the Recap page
- The video audio is decoded to a 16 kHz mono WAV on the phone and sent to
  the worker `/api/asr` endpoint (15 MB / ~8 minutes limit)
- The worker uses Workers AI Whisper first, then Groq
  `whisper-large-v3-turbo` (`verbose_json` segments), returning timestamped cues
- Groq uses the worker secret `GROQ_API_KEY`; ModelScope translation uses
  `MODELSCOPE_API_KEY`. Neither key is stored on the device.

### Offline Burmese ASR
- `freococo` Myanmar ASR ONNX (about 78 MB) downloads once and runs on the phone
- The video's audio is decoded with MediaCodec, resampled to 16 kHz and decoded
  with CTC into syllable timings
- **Embedded subtitle extraction and ASR are payment-only and limited to 5
  runs per day**; free Get Started accounts cannot use them
- tx3g/ASS/VTT/SRT embedded tracks are read from the video; the sidecar is
  exported as SRT, ASS or VTT

### Account and device lock
- Account page from Get Started and Settings: email, USER_ID, plan, expiry,
  subscription, payment status, admin contact and sign out
- One activation per device. Reinstalling the app and registering a new e-mail
  on the same phone is blocked by the server until the admin resets the account
  (`/reset USER_ID`). A fresh device still needs admin approval.

### Zero ONNX branding
- App icon, splash, in-app logo and the purple/lavender theme follow the
  Zero ONNX microphone mark

## Payments and subscriptions

- **Payment:** KPay. The account name and number are configured privately and
  are never committed to this repository.

User flow:

1. Register in the app (the bot auto-approves and the 1-month trial starts).
2. Send `/pay` to the admin bot and enter the registered Gmail.
   (`/pay USER_ID` also works.)
3. Pick **1 / 3 / 6 months**; the bot shows the price, what the plan unlocks
   and the daily Auto Script / Translate limit.
4. **ဆက်သွားမယ်** → KPay details (Name and number are tap-to-copy) →
   **အတည်ပြုမည်**.
5. Enter **User Name**, send the **receipt photo**, then the **last 5 digits**
   of the receipt number and tap **ပို့မယ်**.
6. The admin receives a card with **User ID, Name, Gmail, Payment (amount ·
   plan) and the receipt photo + last 5 digits**, with Approve / Reject.
   When the admin approves, the user
   receives "ကျေးဇူးတင်ပါတယ် — ငွေလက်ခံရရှိပါပြီ" with the new expiry (no
   6-digit code is issued for a payment). If the admin has not approved after
   2 minutes, the user gets a reminder to call the admin's phone number.

Plans and expiry (calculated at approval time, not payment time):

| Plan | Days | Price | Auto Script / Translate per day |
|---|---:|---:|---:|
| 1 month | 30 | 3,000 Ks | 5 |
| 3 months | 90 | 5,000 Ks | 10 |
| 6 months | 180 | 25,000 Ks | 15 |

Renewals extend from the current expiry when it is still in the future. The app
stores `expiry_date` locally and refuses to open after it passes, even offline.
The daily cron marks expired subscriptions, sends a Telegram warning three days
before expiry, and the app also shows an in-app expiry dialog.

Admin commands: `/payments`, `/payapprove USER_ID plan AMOUNT` (the amount is
required), `/payreject USER_ID`, `/expiry USER_ID`, `/free` (trial list) and
`/paid` (payment list). The approved amount sets the daily Auto Script /
Translate limit: **3,000 → 5 · 5,000 → 10 · 25,000 → 15** (custom amounts use
the highest tier they reach). Admins are unlimited.

`/free` lists trial users (No · Gmail · start · expiry · active/offline) and
`/paid` lists payment users (No · Gmail · start · expiry · amount ·
active/offline).

## Features

### Offline speech engine
- 4 Nara Mini v1 voices: **Shoon**, **Thazin**, **Ko Banyar**, **Htet Myat**
- One-time voice pack download (~186 MB each) from Hugging Face
- ONNX Runtime inference with a Kotlin bridge; no cloud TTS calls
- Streaming playback with speed control and per-chunk progress
- Text normalisation, Burmese G2P, CMUdict English pronunciation and number verbalisation
- Mixed Myanmar/English text; unknown English words use a rule-based fallback

### Export and import
- **WAV** export — lossless, identical to the model output
- **MP3** export — 128 kbps, quality 2, 24 kHz (the model's native rate)
- Files are copied to **`Downloads/Myanmar TTS App/`** and the path is shown in the app
- **SRT/TXT import** via the Android document picker
- The editor keeps the original SRT visible; TTS reads only the cue dialogue
- SRT cues are spoken at their subtitle start times with silence for gaps
- **Split by line** option treats each TXT line as a sentence and adds `။`
- One **Download (WAV + MP3)** action writes both files from the same PCM

### App experience
- **Get Started** onboarding
- **Register** gate with Gmail MX / disposable-domain checks
- **TTS Generator** with editor, voices, speed, samples and history
- **Settings** — Myanmar/English, light/dark mode, storage permission, voice storage, account
- **Docs** — quick start, TTS pipeline, FAQ
- **About** — app, engine, license and admin information
- Adaptive light/dark palette; preferences persisted on device

### Activation and administration
- Email registration with MX validation and disposable-domain blocking
- Admin approval through Telegram inline buttons or commands
- 6-digit codes with expiry (30 minutes by default)
- **One Gmail + one code = one phone** (`license_device_id`)
- Block / unblock / reset revoke the stored license
- App checks server status on launch and clears revoked licenses
- Admin audit log and statistics

## Architecture

```mermaid
flowchart LR
  UI[Flutter TTS Generator] --> Provider[TTS Provider]
  Provider --> Channel[Nara MethodChannel]
  Channel --> Engine[Kotlin Nara Engine]
  Engine --> ORT[ONNX Runtime]
  ORT --> PCM[FloatArray PCM]
  PCM --> Export[WAV / MP3 Export]
  Export --> Player[Flutter Audio Player]
  Export --> Downloads[Downloads/Myanmar TTS App]
```

```mermaid
flowchart LR
  App[Android App] -->|POST /api/register| Worker[Cloudflare Worker]
  Worker --> D1[(D1 registrations)]
  Worker --> TG[Telegram Bot]
  TG -->|Approve / code| Admin[Admin]
  App -->|POST /api/verify email + USER_ID + code + device| Worker
  Worker -->|license| App
  App -->|POST /api/status| Worker
```

## Tech Stack

| Layer | Technology |
|---|---|
| UI | Flutter 3.50.2 / Dart 3.14.2, `material_ui` |
| State | `ChangeNotifier` controllers, inherited settings scope |
| Native engine | Kotlin, `MethodChannel`, `EventChannel` |
| Inference | ONNX Runtime Android 1.20.0 |
| Audio | `AudioTrack` streaming, Media3 ExoPlayer file playback |
| MP3 | LAME via `com.github.naman14:TAndroidLame:1.1` |
| Backend | Cloudflare Workers (ES modules) |
| Storage | Cloudflare D1 (SQLite), KV cache |
| Bot | Telegram Bot API (webhook + inline keyboards) |
| CI/CD | GitHub Actions, release-signed APK |
| Fonts | Noto Sans Myanmar (bundled) |

## Project Structure

```text
.
├── android/                         Android host
│   └── app/src/main/kotlin/com/myanmar/tts/
│       ├── core/NaraEngine.kt        ONNX inference, playback, export
│       ├── audio/AudioConverter.kt   LAME MP3 encoder
│       ├── audio/AudioPlayer.kt      Media3 ExoPlayer wrapper
│       └── platform/PlatformBridge.kt settings, license, permissions, file picker
├── assets/
│   ├── data/                         G2P lexicon and mined rules
│   ├── fonts/NotoSansMyanmar.ttf
│   └── branding/
├── lib/
│   ├── app/                          app shell, theme, palette, main shell
│   ├── core/
│   │   ├── platform/                 Dart MethodChannel bridges
│   │   ├── settings/                 language, theme, strings
│   │   ├── storage/                  voice pack download/verify
│   │   └── utils/                    Burmese G2P, normaliser, English CMUdict + LTS
│   ├── features/
│   │   ├── auth/                     registration and activation
│   │   ├── onboarding/               Get Started
│   │   ├── tts/                      generator UI + provider
│   │   ├── voices/                   voice manager
│   │   ├── player/                   audio player
│   │   ├── settings/                 settings page
│   │   ├── docs/                     docs page
│   │   └── about/                    about page
│   └── shared/models/                voices and voice metadata
├── server/
│   ├── worker.js                     activation API + Telegram bot
│   ├── test-worker.mjs               Miniflare end-to-end tests
│   ├── wrangler.toml                 Worker/D1/KV bindings
│   └── deploy.sh                     deployment helper
├── test/                             Flutter widget smoke tests
└── .github/workflows/release-apk.yml APK build + GitHub release
```

## Getting Started

### Prerequisites

- Flutter **3.50.2** (Dart 3.14.2)
- Android SDK **36**, JDK **17**
- Node.js **20+** for the Worker tests and Wrangler
- A Cloudflare account with Workers, D1 and KV
- A Telegram bot token from [@BotFather](https://t.me/BotFather)

### Run the app

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

The app talks to the deployed activation Worker by default. Override it at build
time:

```bash
flutter run --dart-define=NARA_API_BASE=https://your-worker.example.com
```

### Build a release APK

```bash
flutter build apk --release \
  --dart-define=NARA_API_BASE=https://<your-worker>.workers.dev
```

The release APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Configuration

| Setting | Where | Purpose |
|---|---|---|
| `NARA_API_BASE` | `--dart-define` / GitHub Actions secret | Activation API URL |
| `TELEGRAM_BOT_TOKEN` | Worker secret | Telegram bot authentication |
| `ADMIN_CHAT_ID` | Worker secret | Only this chat may run admin commands |
| `TG_WEBHOOK_SECRET` | Worker secret | Telegram webhook secret token |
| `NARA_DB` | `server/wrangler.toml` | D1 database binding |
| `NARA_KV` | `server/wrangler.toml` | MX lookup cache binding |

Never commit real secrets. The repository ignores `.secrets/`,
`client_secret_*.json`, `google-services.json`, `android/key.properties` and
`*.jks`.

## Backend Deployment

```bash
cd server
npm install
npm test
```

Create the Cloudflare resources once:

```bash
npx wrangler d1 create nara_db
npx wrangler kv namespace create NARA_KV
```

Put the returned IDs into `server/wrangler.toml`, then set the secrets and
deploy:

```bash
npx wrangler secret put TELEGRAM_BOT_TOKEN
npx wrangler secret put ADMIN_CHAT_ID
npx wrangler secret put TG_WEBHOOK_SECRET
npx wrangler deploy
```

The Worker self-registers its Telegram webhook on the first registration and
publishes the admin command menu with `setMyCommands`. The health endpoint is:

```bash
curl https://<your-worker>.workers.dev/api/health
```

## Activation Flow

1. The app sends `email` and `deviceId` to `POST /api/register`.
2. The Worker validates the address format, blocks disposable domains, and checks
   the domain MX record through Cloudflare DNS-over-HTTPS.
3. A `pending` row is stored in D1. The admin receives a Telegram message with
   **USER_ID**, **Approve** and **Reject** buttons.
4. The admin approves (button or `/approve` → user list → `user 1`).
5. The bot generates a 6-digit code (30 minutes by default) and shows it to the admin.
6. The user enters the code in the app. The app sends `email`, `USER_ID`, `code`
   and `deviceId` to `POST /api/verify`.
7. The Worker issues a license and stores `license_device_id`. The same code
   cannot activate a second phone.
8. `POST /api/status` checks the license on launch. Block/reset returns
   `blocked` / `revoked`, and the app clears its local license.

Statuses: `pending`, `approved`, `used`, `rejected`, `locked`, `blocked`.

## Telegram Admin Bot

The bot is **admin-only**. Non-admin chats receive a short refusal and can use
`/myid` to read their chat ID. Use a private chat, not a group.

### Interactive commands

Action commands open a user list first. Select a user by typing `user 1`,
`user_1`, `#1` or `1`.

| Command | Behaviour |
|---|---|
| `/start`, `/help` | Bot help and command list |
| `/users [status]` | Recent users with `USER_ID` |
| `/free` | Trial users: No · Gmail · start · expiry · active/offline |
| `/paid` | Payment users: No · Gmail · start · expiry · amount · status |
| `/pending` | Pending registrations |
| `/approve` | Show user list → `user 1` → approve + code |
| `/reject` | Show user list → `user 1` → reject |
| `/code` | Show user list → `user 1` → new 30-minute code |
| `/block` | Show user list → `user 1` → block |
| `/unblock` | Show blocked list → `user 1` → unblock |
| `/reset` | Show user list → `user 1` → reset + new code |
| `/stats` | Counts by status and last 24 hours |
| `/logs` | Last 20 admin actions |
| `/myid` | Show the sender's chat ID (works for everyone) |
| `/cancel` | Clear the pending user selection |

Direct forms such as `/approve 2`, `/reset 2` and `/code 2 60` are also
supported. A pending selection expires after 10 minutes.

### Reset a user

```text
/users
/reset
user 2
```

`/reset` clears the code, license, device binding and attempts, then issues a
fresh 30-minute code. For a blocked user, run `/unblock` first.

## API Reference

| Method | Path | Description |
|---|---|---|
| `GET` | `/api/health` | Health and configured-binding booleans |
| `POST` | `/api/register` | Register email + device, returns `userId` |
| `POST` | `/api/verify` | Verify email + `userId` + code + device, returns license |
| `POST` | `/api/status` | Status for an email, optionally with the stored license |
| `POST` | `/tg/<secret>` | Telegram webhook |

### Register

```json
{
  "email": "user@gmail.com",
  "deviceId": "android-id"
}
```

```json
{
  "ok": true,
  "status": "pending",
  "requestId": "a1b2c3d4e5f6",
  "userId": 7,
  "notified": true
}
```

### Verify

```json
{
  "email": "user@gmail.com",
  "userId": 7,
  "code": "123456",
  "deviceId": "android-id"
}
```

```json
{
  "ok": true,
  "status": "active",
  "email": "user@gmail.com",
  "userId": 7,
  "license": "48-character-token"
}
```

A second phone using the same code receives `409 device_mismatch`.

## Testing

```bash
# Flutter widget tests
flutter analyze
flutter test

# Worker end-to-end tests (Miniflare, real D1 + KV, Telegram mocked)
cd server
npm install
npm test
```

Current coverage:
- **44** Worker checks (registration, MX, rate limit, codes, device binding,
  block/unblock/reset, interactive user-list flow, stats, logs)
- **2** Flutter widget tests (onboarding, language/theme, settings/docs/about)

## Build and Release

GitHub Actions builds and publishes the release APK on pushes to `main`:

- Flutter **3.50.2**, JDK **17**
- Release signing from GitHub Actions secrets:
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`
- Optional `NARA_API_BASE` overrides the default Worker URL
- The APK is attached to the `v1.0.0` GitHub release

Latest release:
https://github.com/amkyawdev/nara-offline-app/releases/tag/v1.0.0

Release certificate SHA-1 (for Google OAuth / Android client setup):
`6D:27:82:21:F9:4D:62:DD:36:E5:76:E5:B1:03:6A:9E:82:41:BA:8A`

> If you installed an older debug-signed APK, uninstall it before installing the
> release-signed APK. Android will reject an update signed with a different key.

## Security

- The bot only accepts admin commands from `ADMIN_CHAT_ID`.
- Non-admin users can only use `/myid` and receive a refusal for admin commands.
- The Telegram webhook is protected by a secret path and `secret_token`.
- Registration is rate-limited per hashed IP; disposable domains are rejected.
- Codes expire (default 30 minutes) and are single-device.
- Block/reset revoke the license; the app checks status on launch.
- Keep the release keystore safe. Losing it prevents future updates signed with
  the same identity.
- Rotate any token that was shared in a chat or committed by mistake.

## Troubleshooting

| Problem | Fix |
|---|---|
| No voice installed | Open **Settings → Manage voices** and download a voice |
| MP3 sounds different | Set speed to **1.00×**; use **WAV** for the exact model output |
| Cannot find an export | Check **`Downloads/Myanmar TTS App/`**; the app shows the path |
| SRT not listed by the picker | Choose “All files”; `.srt` MIME types are included |
| Bot does not answer | Use the admin account in a private chat; send `/myid` |
| `403` from the API | Check the Worker URL and Cloudflare token scopes |
| `device_mismatch` | The code was already used on another phone; reset the user |

## License

Licensed under the **Apache License 2.0**. See [LICENSE](LICENSE) and
[NOTICE](NOTICE).

## Acknowledgements

- **Nara Mini v1** model and voice packs — [YeeNyunn](https://huggingface.co/YeeNyunn/nara-mini-v1)
- **ONNX Runtime** — Microsoft
- **LAME / TAndroidLame** — MP3 encoding
- **CMU Pronouncing Dictionary** — Carnegie Mellon University (English G2P)
- **Noto Sans Myanmar** — Google Fonts
- **material_ui** — Flutter Material package
- **Cloudflare Workers, D1, KV** — backend platform

## Contact

- **Admin / bot:** private — not published here.
- **Repository:** this GitHub repository.
