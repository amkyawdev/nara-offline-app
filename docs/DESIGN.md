# Zero Recap design map

This file is the coverage table required by the recap completeness spec. Every
widget method in `lib/features/recap/pages/recap_page.dart` maps to exactly one
entry of `update design for recap.md` (section 3.2, 3.3 or the A–L addendum).
Methods that only support another entry are listed as such.

## Foundations

| Topic | Rule |
| --- | --- |
| Tokens | `lib/app/palette.dart` is the single colour source; `NaraPalette` for every page. |
| Type scale | labelSmall 11, labelMedium 12, bodySmall 13, bodyMedium 15. No 7.5 / 8.5 / 9 / 9.5 / 10 / 10.5 sizes in the recap editor. |
| Tap targets | 48 dp minimum for chips, swatches, icon actions and sheet rows. |
| Motion | 150 ms micro, 200 ms standard, 250 ms sheet/page. |
| Strings | Every user-visible string comes from `L10n` in `lib/core/settings/app_strings.dart` (Burmese + English). |
| Dialogs | `AlertDialog` only for destructive confirmation; sheets use `ToolSheet`. |

## Mode scaffolds (K)

| Mode | Title key | Sections |
| --- | --- | --- |
| motion | `motionEditorTitle` | subtitle panel, title text, text style, motion library, audio timeline |
| movie | `movieEditingTitle` | movie settings, effects, image upload, audio upload |
| recap | `recapEditorTitle` | live card, video, SRT, translate, script, cues, scenes, voice |
| render | `renderTitle` | render card only |
| full | `recapTitle` | top bar, live box, subtitle stream, timeline, tool tray, render system |

## Method coverage

| Method | Spec entry |
| --- | --- |
| `_recapTopBar`, `_modeChip` | J — top bar mode controls |
| `_liveBox` | 3A + B — live box header, chips, touch switch, hint badge |
| `_layoutChips` | B1 — 48 dp chips with semantics |
| `_preview` / `LivePreviewBinding` | 3A — single `RecapLivePreview` construction site |
| `_liveCard` | 3.2.a — edit row and reset menu (B3, B4) |
| `_motionLibraryCard` | 3.3.6 — motion library grid |
| `_subtitleStreamBox`, `_subtitlePanel`, `_cueEditor`, `_genderDot` | 3.2.b / F — cue chips, cue editor, speaker gender |
| `_openWritingDialog`, `_textStyleCard`, `_fontPicker`, `_transitionCards`, `_sizeCards`, `_colourChips`, `_titleTextCard` | 3.3.1 — Text tools sheet |
| `_timelineBox` | 3.2.c — 72 dp timeline strip |
| `_toolButtons`, `_toolCard` | 3.2.d / 2.3 — tool tray |
| `_openUploadSheet`, `_uploadAction`, `_pickImage`, `_recordVoice`, `_openImageSheet` | 3.3.3 — upload sheet and voice record |
| `_imageUploadCard` | H — image card |
| `_audioUploadCard`, `_audioTimelineCard`, `_pickAudio` | H — audio card and music volume |
| `_renderSystem`, `_toggleRow` | 3.2.f — render actions |
| `_renderCard`, `_autoProgress`, `_play`, `_animatedText` | 3.2.f — render summary, progress and action |
| `_editorBody`, `_editorScaffold`, `_editorHeader`, `_editorTitle`, `_editorSubtitle`, `_editorSvg` | K — mode scaffolds |
| `_videoCard` | D — video import card |
| `_srtCard` | D — SRT import card |
| `_translateCard` | 3.3.4 — translate card |
| `_recapScriptCard` | E — script card and processing |
| `_voiceCard`, `_openVoices` | B — narration voice card |
| `_scenesCard`, `_sceneTile`, `_editSceneRange`, `_splitScene`, `_sceneTime` | G — scenes |
| `_promptGallery` | A — prompt gallery |
| `_effectsCard`, `_effectTile`, `_effectSvg` | 3.3.5 — effects grid |
| `_movieSettingsCard` | C — movie size and resolution |
| `_openVideo` + `video_preview_page.dart` | I — fullscreen player |
| `_refresh`, `_size`, `_duration`, `_time`, `_canEditWatermark`, `_canExtractSubtitles`, `_setLayoutTarget`, `_dialogButton`, `_miniChip`, `_dropdown`, `_title`, `_banner`, `_smallButtonStyle` | support — no section of their own |

## Live preview split (3A)

| File | Contents |
| --- | --- |
| `pages/live_preview.dart` | widget, state, lifecycle |
| `pages/preview_body.dart` | `PreviewView` + header/stage/layout bar composition |
| `pages/preview_stage.dart` | video surface, overlay canvas, colour grade, video open helpers |
| `pages/preview_gestures.dart` | pure drag/pinch math, motion interpolation, overlay target selection |
| `pages/preview_subtitles.dart` | title, watermark and animated subtitle layer |
| `pages/preview_style.dart` | `PreviewTextStyle` value object |
| `pages/preview_cues.dart` | cue lookup, typewriter, tick resolution |
| `pages/preview_controls.dart` | header, layout bar, playback controls, auto-hide |
| `pages/recap/live_box.dart` | `LivePreviewBinding`, live box, chips, hint, edit card |

## Status

Done in this branch:

- 3A: single `LivePreviewBinding`, preview modules split under 400 lines, pure
  gesture/cue/grade helpers with unit tests, live box widget tests.
- A prompt gallery cards with confirm; B live box header/touch/hint/reset/More;
  C movie size card; D video and subtitle cards; E script card states, expand
  sheet and step counter; F gender SegmentedButton; G scenes summary, sheet,
  range sheet and split confirmation; H audio/image cards; I fullscreen player
  with auto-hide, speed and position hand-back; J segmented mode switch and
  Wiper sheet; K mode titles and sections.
- Text, upload and effects sheets; 11/12/13 type scale across recap_page.dart;
  every user-visible string in recap_page.dart comes from AppStrings.

Still open:

- SRT language detection and audio duration need new controller fields; the
  controller was left unchanged, so those two rows are not shown yet.
- Motion library category tabs (3.3.6) still render as a section subtitle.
- Golden tests for the listed components and the manual device checklist (L).
