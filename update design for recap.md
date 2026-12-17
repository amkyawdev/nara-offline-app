You are a principal product designer and Flutter engineer. Redesign the
complete interface of "Zero Recap Offline App" (package com.myanmar.tts,
Flutter 3.50, Dart 3.14, Android-first) from the ground up: every page,
the app-level bottom navigation, the contextual bottom action bar, the
tool tray, and the bottom sheets. The app is a fully offline Burmese
speech and recap studio. Burmese is the primary language; English is
secondary and must be fully supported.

================================================================
0. NON-NEGOTIABLE CONSTRAINTS
================================================================
- Do NOT change business logic: providers, services, RecapController,
  TTS engine, ASR, translation, render/ffmpeg pipeline, quota, activation,
  payment, update checks, native Kotlin code, MethodChannels.
- Do NOT remove features. Flag redundancy in the report instead.
- Keep public constructors, enums (RecapWorkspaceMode) and route entry
  points used by main_shell.dart and auth_gate.dart unchanged.
- Keep the package id com.myanmar.tts and app identity icon colours.
- No new packages. Remove unused font files only after confirming no
  reference in pubspec.yaml or code.
- Each phase is a separate, reviewable commit: pure refactor first,
  visual change second, localization third, tests last.

================================================================
1. DESIGN FOUNDATION (build before any page)
================================================================
1.1 Tokens: ONE source of truth in lib/app/design/tokens.dart.
  Colour roles (light and dark values for each):
    surface, surfaceContainer, surfaceElevated, onSurface,
    onSurfaceMuted, outline, outlineStrong, primary, onPrimary,
    primaryContainer, onPrimaryContainer, accent, success, warning,
    error, scrim, videoCanvas (always dark, both themes).
  Seed palette: the purple family from the app icon (#5B21B6 primary,
  #7C3AED accent, #EDE9FE container, dark counterparts). Do NOT use
  any colour literal outside this file.
  Spacing: 4, 8, 12, 16, 20, 24, 32. Nothing else.
  Radius: 8 (chips, small controls), 12 (inputs, buttons), 16 (cards),
  24 (sheets, nav bar).
  Elevation: at most two levels (flat, raised). Shadows only on the
  floating nav bar and sheets; no shadows on cards (use 0.5px outline).

1.2 Type scale (Myanmar-safe; Burmese line-height >= 1.8, English 1.4):
  labelSmall 11 (min size anywhere), labelMedium 12, bodySmall 13,
  bodyMedium 15, bodyLarge 17, titleSmall 15 w700, titleMedium 17 w700,
  headlineSmall 22 w800, display 28 w800 (hero only).
  Font: NotoSansMyanmar for all UI. Pyidaungsu is the optional
  alternative for body copy only if the user selects it in Settings.
  Fallback chain: NotoSansMyanmar -> system sans-serif.
  Drop unused bundled families (Akkhayar, Gantgaw, MON3Anonta,
  MasterpieceUniRound, CherryUnicode, JasmineUnicode, KTUnicode,
  Myanmar3, MyanmarAngoun, Padauk, NotoSerifMyanmar) from pubspec and
  assets after confirming no reference. Keep OFL licence texts for any
  font still shipped. Document the choice in docs/DESIGN.md.

1.3 Motion: 150 ms (micro), 200 ms (standard), 250 ms (sheet/page).
  Curve: easeOutCubic. MediaQuery.disableAnimations => instant.

1.4 Components (lib/app/design/components/), each with golden tests:
  AppScaffold, AppTopBar (title, optional subtitle, max 2 actions),
  SectionCard (replaces NaraCard, _Card, _CardShell), ListRowCard
  (56dp min), ChoiceCard (selected = 2dp accent border + check),
  SegmentedControl (48dp), ChipGroup (48dp targets), StatusChip,
  PrimaryButton (52dp), SecondaryButton (48dp), IconAction (48dp),
  EmptyState, SkeletonBlock, InlineNotice, SnackBar helper,
  ProgressStepper, QuotaMeter, OfflineBadge, SwitchRow (title +
  one-line helper + Switch, 56dp), ValueSlider (label with value),
  PageHeroHeader (replace NaraHeroHeader; compact by default).
  The current NaraHeroHeader is large and decorative. Replace it with a
  compact header on every page except Onboarding.

================================================================
2. APP-LEVEL NAVIGATION (bottom system)
================================================================
2.1 Primary navigation: the 4 tabs stay: Studio (TTS), Recap,
  Settings, About. Replace the floating NavigationBar with a Material 3
  NavigationBar inside SafeArea, 64 dp high, full width, 1 dp top
  outline, no floating card, no tinted shadow. Labels 11sp, always
  visible. Icons 24dp. Selected uses the primary container pill.
  Tab state is preserved (lazy IndexedStack replacement): build each
  tab on first visit, keep it alive after.

2.2 Contextual action dock (new component ActionDock):
  - Sits ABOVE the nav bar, inside SafeArea, 64 dp high, with 16 dp
    horizontal padding and 8 dp gap to the nav bar.
  - Contains: a status line (labelMedium 12, one line, ellipsis), one
    PrimaryButton (52 dp, right-aligned, full label), and at most two
    IconAction buttons.
  - Used by: Studio (Generate, with Play and Export icons), Recap
    (Render, with status line showing step N of 4), Voices (Use voice).
  - Hidden when the keyboard is open (use viewInsets.bottom > 0) so the
    text field stays usable.
  - Never shows more than one primary action.

2.3 Tool tray (inside Recap only, see section 4.2): a horizontally
  scrolling row of ToolChips above the ActionDock. Each ToolChip is
  64 dp wide x 56 dp high: icon 24 dp, label labelSmall 11 below.
  Tap opens the tool's ToolSheet.

2.4 Bottom sheets (ToolSheet, used everywhere a sheet is needed):
  - Presented with showModalBottomSheet; drag handle; rounded top 24.
  - Initial height 60% of screen; expandable to 92%.
  - Header: title (titleMedium), one-line subtitle (labelMedium, muted),
    close IconAction (48 dp, right).
  - Body: scrollable ToolSection list; section title labelLarge 13 w700.
  - Footer (optional): one PrimaryButton full width, 52 dp, with 16 dp
    safe-area padding.
  - Sheets never stack. A sheet opening another sheet closes the first.
  - Replace every showNaraSheet and inline expandable panel with
    ToolSheet. Known inline panels: _effectsCard, _translateCard,
    _renderCard, _cueEditor (use a sheet for the full editor and keep a
    summary card on the page).

2.5 Dialogs: AlertDialog only for destructive confirmation (delete,
  reset all, clear history). Dialog max width 360, 2 actions max.

================================================================
3. PAGE SPECIFICATIONS
================================================================
Every page: compact AppTopBar (no hero except Onboarding), 16 dp side
padding, max content width 720 dp on tablets, one primary action per
view, states for loading (skeleton), empty (EmptyState), error
(InlineNotice), offline (OfflineBadge in top bar).

3.1 STUDIO / TTS (lib/features/tts/pages/tts_page.dart)
  Goal: type text, pick a voice, generate and play speech.
  Layout (portrait):
    - AppTopBar: title "Studio" (localized), actions: voices (icon),
      overflow menu (Export, Clear, Manage voices).
    - Voice row: horizontal list of VoiceCards (name, gender icon,
      language tag, preview play IconAction). Selected = 2 dp accent
      border + check. Empty voice list => EmptyState with "Add voice"
      action.
    - Text input card: min 6 lines, max 10, character count and SRT cue
      count in the footer. Body text: bodyLarge 17, line-height 1.85.
    - Quota row: QuotaMeter (progress bar + "4 / 4 remaining today"
      localized). Not plain text.
    - Advanced section (collapsed by default, ExpansionTile-like with
      AnimatedSize): speed, pitch/tone, subtitle format. Use ValueSlider.
    - Plan card: shown only when a plan exists, collapsible.
    - Samples: horizontal row of 3-4 SampleCards (tap to load text).
    - History: list of ListRowCards grouped by day, swipe-to-delete
      with undo SnackBar.
    - ActionDock: status line (Speaking / Rendering / Ready), Generate
      PrimaryButton, Play and Export IconActions.
  Known fixes: remove 7.5 font, remove English-only labels ('Back',
  'SRT · ...', '—'), use one Export entry (not header + dock + menu).

3.2 RECAP (lib/features/recap/pages/recap_page.dart and recap/)
  Goal: build a narrated recap video from a local movie and SRT.
  Flow indicator (top, under AppTopBar): ProgressStepper with four
  steps: Video, Script, Voice, Render. Each step is tappable and shows
  done / current / pending state. The current step drives which
  section is expanded by default.

  Portrait layout (< 600 dp):
    a. LivePreviewBox (16:9, pinned at top of scroll area, collapses
       to 40% height while editing subtitles):
       - Header row: target chips (Title, Subtitles, Watermark, Logo,
         Text cover) with a leading "Editing:" label; touch-mode
         SwitchRow inline on the right. Chips 48 dp tall.
       - Preview canvas (videoCanvas background, always dark).
       - Hint badge "drag, pinch, rotate" that fades after 3 s when
         touch mode is on.
       - Footer: Edit subtitles button (opens ToolSheet), More menu
         (Reset subtitle / title / watermark / logo / text cover) using
         a PopupMenuButton that opens correctly on device.
    b. Subtitle strip: horizontal list of cue chips with the active cue
       highlighted; tap opens the cue editor sheet. Summary line shows
       cue count and total duration.
    c. Timeline: fixed-height 72 dp strip (video, subtitle, audio rows)
       with a scrub handle. Tap on the strip seeks.
    d. Tool tray (section 2.3): Text, Image, Upload, Translate, Effects,
       Motion. Each opens a ToolSheet.
    e. Scene list: summary card with count and total duration; "Detect
       scenes" and "Auto script" as SecondaryButtons. Full list in a
       ToolSheet.
    f. ActionDock (bottom): status line "Step 4 of 4 · Scene 3 of 5",
       Render PrimaryButton, and a Cancel IconAction while rendering.
       Show quota impact text above the button.

  Landscape or width >= 600 dp:
    Left column (flex 3): LivePreviewBox at full height.
    Right column (flex 2): tool tray as a vertical list of ListRowCards
    (icon, title, one-line subtitle, chevron), then subtitle list, then
    scene summary. ActionDock stays at the bottom of the right column.
    Timeline spans the full width below both columns.

  Mode variants (RecapWorkspaceMode motion, movie, recap, render): keep
  the same components, show only the sections relevant to the mode, and
  use the same compact AppTopBar. Mode titles from AppStrings, never
  English literals.

  Known fixes: remove English literals ('Motion Editor', 'Movie
  Editing', 'Add', 'Text colour', 'Music volume', 'Offline', 'Online',
  'Video CC', 'Copy SRT', 'Live view touch', '4 categories', 'Wiper',
  'Translate'); fix the mixed-language render hint; remove 7.5 / 8.5 /
  9 / 9.5 / 10 / 10.5 font sizes; fix the More popup that may never
  open; the reset menu must cover logo and text cover.

3.3 TOOL SHEETS (content of the tray, all using ToolSheet)
  3.3.1 Text tools
    Sections in order: Title, Cue editor (summary + open), Subtitle
    layout (position, align, max lines as three compact dropdowns in a
    row), Font (font cards: sample "မင်္ဂလာပါ" at 15sp, 64x56 dp,
    labelSmall name, selected state), Size (S/M/L SegmentedControl),
    Colour (swatches 48 dp tap, 28 dp circle, 2 dp ring), Border and
    shadow (same swatch component), Background opacity (ValueSlider),
    Animation (text transition cards: 2 columns below 400 dp, 3 above,
    each with a 28 dp animated preview and label; selected state shows
    check, not colour alone; disabled while busy with a reason caption),
    Add text overlay (single row that opens the Image tool).
    Colour labels must be unique: give each swatch its own AppStrings key.

  3.3.2 Image tools
    Owns the single OverlayToolsPanel instance. Sections: Frame,
    Border and shadow, Opacity, Layers. If the image editor is not
    available: EmptyState with reason and action. Payment-locked: same
    EmptyState with the payment action.

  3.3.3 Upload
    Five ListRowCards (Movie, SRT, Audio, Voice, Image), each 56 dp,
    icon 24 dp, title bodyMedium 15 w700, subtitle labelMedium 12.
    Voice row opens a Voice Record sheet:
      - Big mic button (72 dp), elapsed time mm:ss (labelLarge tabular),
        Stop and Use PrimaryButton.
      - Permission denied => InlineNotice + "Open settings" action.
      - Closing the sheet while recording stops and releases the recorder.
      - Recorder is disposed when the page is disposed.

  3.3.4 Translate
    One card in the editor flow, not a sheet, with three zones:
    header (step badge "1", title, status chip: Writing / N scenes),
    body (one-sentence explanation, bodySmall 13, muted), footer
    (PrimaryButton "Generate script" or "Translate", and a TextButton
    "Download model" with size "~317 MB", storage and Wi-Fi notice).
    Download shows a linear progress with percent and cancel.
    Downloaded state: check chip "Offline model ready".
    Payment-locked state: lock icon (not an emoji) and the Burmese
    message with the admin contact action.
    Keep ONE translate entry in the top bar (icon with tooltip from
    AppStrings) plus this card. No third entry point.

  3.3.5 Effects
    Header: title, selected count chip, chevron (48 dp tap target).
    Grid: 2 columns below 400 dp, 3 at 400 dp and above. Tile minimum
    72 dp high: icon 24, name labelMedium 12 w700, description
    labelSmall 11 muted. Selected = 2 dp accent border + check.
    Intensity ValueSlider. Info row (icon + text) with two AppStrings
    keys: preview behaviour and render behaviour. AnimatedSize 200 ms.

  3.3.6 Motion library
    Grid of motion cards, 4 categories as segmented tabs (not a
    subtitle string). Card shows animated thumbnail, name, duration.

3.4 SETTINGS (lib/features/settings/settings_page.dart, 875 lines)
  Grouped sections with section headers (labelLarge 13 w700): Account,
  Playback, Appearance, Language, Storage, About and Update. Each
  SwitchRow has a one-line helper. Language switch shows a segmented
  control (Burmese / English) that applies immediately. Storage row
  shows used space and a "Clear cache" action with confirmation dialog.
  Theme: system / light / dark segmented control (current code only
  supports a boolean lightMode; extend it without breaking the stored
  value).

3.5 ABOUT (lib/features/about/about_page.dart)
  Compact header with logo, app name "Zero Recap", version, licence
  links. Credits as ListRowCards (model licences: Nara Mini v1 Apache
  2.0, Kokoro, VoxCPM2, CMUdict BSD-2, Noto fonts OFL). Open source
  licences page as a sub-route.

3.6 VOICES (lib/features/voices/voice_page.dart)
  Grid of voice cards (2 columns below 400 dp), each with preview
  button, download state (not downloaded / downloading with percent /
  ready), size label. ActionDock with "Use voice" for the selection.

3.7 DOCS (lib/features/docs/docs_page.dart)
  Sectioned reading layout: table of contents chips at top (horizontal
  scroll), body at 17sp with line-height 1.85 for Burmese, max line
  length 65 characters on tablet. Code blocks in videoCanvas-like dark
  surface.

3.8 PLAYER (lib/features/player/player_page.dart)
  Full-screen dark surface. Controls auto-hide after 3 s. Audio controls
  (play, seek, speed) in a bottom sheet-like panel with 48 dp targets.
  Close is a top-left IconAction.

3.9 ONBOARDING (lib/features/onboarding/get_started_page.dart)
  Three steps max, one task per screen, a PageView with dot indicator.
  Hero illustration area (use existing assets/svg icons). Primary
  button at the bottom (52 dp), skip as TextButton on top right.
  Language choice on the first screen.

3.10 AUTH (auth_gate.dart, register_page.dart 793 lines, account_page.dart)
  - Sign in with Google and email/password tabs using a SegmentedControl
    (Sign in / Create account).
  - Fields with label above (labelMedium 12), inline validation under
    the field (InlineNotice style), password visibility IconAction.
  - Forgot password: its own page with one field and a result state.
  - Account page: plan card (trial days left or payment status),
    quota meters, sign out (destructive dialog).
  - Do not show activation codes in plain text. Mask codes after entry.

3.11 PAYMENT (payment_page.dart, payment_lock.dart)
  Full-screen centered layout: lock icon, reason text (Burmese first),
  plan summary card, single PrimaryButton "Contact admin" or the
  correct payment action from existing logic. Show payment status
  chip (pending / approved / rejected) from existing state.

3.12 UPDATE (update_page.dart, update_gate.dart)
  Full-screen, centered: app icon, current and new version, release
  notes in bodySmall 13 (max 6 lines, expandable), PrimaryButton
  "Update" and SecondaryButton "Check again". Required updates block
  navigation with a clear reason line; optional updates show "Later".

================================================================
4. RESPONSIVE, ACCESSIBILITY, LOCALIZATION
================================================================
4.1 Breakpoints: compact < 400 dp, medium 400-599 dp, expanded >= 600 dp.
    Test at 360, 412 and 600 dp widths and in landscape.
4.2 Text scale 1.0 to 1.3 without clipping. Use Flexible, Wrap and
    maxLines with ellipsis only on single-line labels, never on body.
4.3 Tap targets >= 48 dp everywhere, including chips and swatches.
4.4 Contrast >= 4.5:1 for body text in both themes; verify tokens with
    a small script or test.
4.5 Semantics: label every icon-only control; selected states must be
    announced; sheets have a semantic title.
4.6 Localization: every user-visible string in AppStrings with my and en
    keys in the same commit. Never put two languages in one string.
    Known English-only literals are listed per page above; search the
    lib/ tree for Text('...') and label: '...' after each phase.
4.7 Burmese numerals option in Settings is out of scope for this pass.

================================================================
5. KNOWN DEFECTS TO FIX (regression list)
================================================================
- Recap "More" menu button: onPressed: () {} may swallow taps so the
  PopupMenuButton never opens. Verify on device.
- Recap reset menu omits logo and text cover.
- Voice recorder keeps recording after the sheet closes; no feedback on
  missing microphone permission; recorder not disposed with the page.
- Colour swatch labels duplicate "colourPurple".
- Tool card subtitle at 7.5 sp is unreadable.
- Translate card: emoji lock icon; hard-coded Burmese heading.
- Live view touch switch sits in a separate card far from the preview.
- Duplicate OverlayToolsPanel instances (Text and Image tools).
- Duplicate translate entry points.
- Duplicate text editing UI in the sheet and the editor panel.
- Hard-coded English tooltips ('Back', 'Wiper', 'Translate').

================================================================
6. PHASES AND COMMITS (follow in order)
================================================================
P0 Audit report: page inventory, screenshot list, token map, string map.
P1 Design foundation: tokens, type scale, components (no page changes).
   Golden tests for each component.
P2 App shell: NavigationBar, ActionDock, ToolSheet, AppTopBar.
   Replace floating nav card. Keep existing page content unchanged.
P3 Refactor recap_page.dart and live_preview.dart into the folder
   structure in the earlier plan (pure move, analyzer green).
P4 Recap page visual redesign (sections 3.2 and 2.3).
P5 Tool sheets (section 3.3), including the Text transition cards.
P6 Studio (3.1), Voices (3.6), Player (3.8).
P7 Settings (3.4), About (3.5), Docs (3.7).
P8 Onboarding (3.9), Auth (3.10), Payment (3.11), Update (3.12).
P9 Localization sweep and defect list closure (section 5).
P10 Tests, accessibility audit, DESIGN.md, screenshots for review.

Each phase ends with:
  - flutter analyze: zero new issues against baseline
  - flutter test: all existing tests green, new goldens added
  - a short diff stat and a list of changed user-visible behaviour
  - a list of items to verify on a real Android device

================================================================
7. ACCEPTANCE CRITERIA
================================================================
- One design token file; no colour literal or font size literal outside
  lib/app/design/.
- Font sizes used in the app are only the type scale values.
- Every page has: loading, empty, error and normal goldens, light and
  dark, Burmese and English, at 360 and 412 dp, text scale 1.0 and 1.3.
- No file over 400 lines in features/recap/ or features/tts/ after P3.
- Bottom navigation is a single NavigationBar; no floating card.
- Only one primary action visible per view.
- ActionDock hides when the keyboard is open.
- Sheets never stack; ToolSheet is the only sheet presentation.
- Zero hard-coded user-visible strings outside AppStrings.
- Known defects in section 5 are closed or explicitly listed as open.
- Business logic diff is empty (verify with git diff on services,
  providers and native code).

================================================================
8. DELIVERABLES
================================================================
1. docs/DESIGN.md: tokens, components, screen map, bottom system rules.
2. Phase reports (P0 to P10) in docs/design-reports/.
3. Golden images under test/goldens/.
4. A device test checklist: open each tab, generate speech, add a
   subtitle, drag a logo in touch mode, render a short recap, download
   the translate model, record a voice clip with permission denied and
   granted, change language, switch theme, sign out.
5. Open questions and any feature you think should be removed.