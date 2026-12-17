# Get Started onboarding — motion and Flutter port notes

Prototype: `prototype/onboarding/index.html` (single file, inline CSS/JS, bundled
`fonts/NotoSansMyanmar.ttf`). Open it directly from disk; it makes no network
requests. Dev panel: `index.html?dev=1` or Shift+D.

## Motion timeline

| # | Element | Start | Duration | Easing | Property |
| --- | --- | --- | --- | --- | --- |
| 1 | Logo | 0 ms | 400 ms | easeOutCubic | opacity 0→1, scale 0.9→1.0 |
| 2 | Title lines | 120 ms + 60 ms/line | 500 ms | cubic-bezier(.22,1,.36,1) | translateY 110%→0 (mask up) |
| 3 | Eyebrow | 80 ms | 250 ms | ease | opacity, translateY 12→0 |
| 4 | Body | 240 ms | 250 ms | ease | opacity, translateY 12→0 |
| 5 | Stat tiles | 320 / 400 ms | 250 ms | ease | opacity, translateY 12→0 |
| 6 | Feature cards | 480 ms + 80 ms/card | 250 ms | ease | opacity, translateY 16→0 |
| 7 | CTA block | 720 ms | 300 ms | cubic-bezier(.22,1,.36,1) | opacity, scale 0.96→1 |
| 8 | Primary shimmer | 1.4 s, then every 8 s | 800 ms sweep | linear | translateX −120%→120% |
| 9 | Waveform | continuous | 1.6 s/cycle | sine | bar height (28 bars, 0.55 rad phase step) |
| 10 | Wave hot state | on CTA hover/focus | 200 ms | ease | opacity cross-fade to accent layer; cycle speeds to 1.35× |
| 11 | Language swap | on change | 200 ms | ease | text cross-fade; title slides ±8 px (direction aware) |
| 12 | Lock shake | on locked entry | 300 ms | ease-out | translateX 0→−3→3→0, once |
| 13 | Card hover | pointer devices | 200 ms | ease | translateY −4 px + shadow; icon rotate 6° |
| 14 | Card press | touch | 120 ms | ease | scale 0.98 |
| 15 | Google icon swap | hover | 250 ms | ease | two icons cross-fade/translate |
| 16 | Ripple | pointerdown | 450 ms | ease-out | scale 0→1, opacity→0 |
| 17 | Desktop reveal | in view | 300 ms | ease | opacity 0→1, translateY 16→0 (IntersectionObserver) |
| 18 | Blob drift | continuous | 24 s | ease-in-out alternate | translate + scale (decorative) |

Entrance total: the last CTA starts at 720 ms and ends at 1,020 ms (< 1.2 s).

## Flutter mapping

| HTML element | Flutter widget | Animation |
| --- | --- | --- |
| `.logo` | `Image`/`SvgPicture` in `ScaleTransition` | `AnimationController(400 ms)` + `CurvedAnimation(easeOutCubic)`, `FadeTransition` |
| `#title` lines | `Column` of `ClipRect` + `SlideTransition` | one controller, `Interval(0.1, 0.5)` per line, 60 ms stagger via intervals |
| `.eyebrow`, `.body`, `.stat` | `FadeTransition` + `SlideTransition` | controller with `Interval` offsets (80 ms steps) |
| `.card` | `Card` + `AnimatedSlide`/`AnimatedContainer` | `AnimatedContainer(200 ms)` hover; entrance via `Interval` |
| `.wave` | `CustomPainter` bars in a `SizedBox(height: 48)` | `AnimationController(vsync, 1600 ms)..repeat()`; `CustomPainter` computes `sin(2πt + i·0.55)`; speed via `controller.duration`; colour via `ColorTween`/opacity cross-fade |
| `.btn.primary` | `FilledButton` inside `Stack` | shimmer: `AnimationController(800 ms)` inside an 8 s `Timer.periodic`; ripple: `InkWell`/`InkResponse` |
| Language control | `SegmentedButton`/`ToggleButtons` with `Semantics(selected:)` | `AnimatedSwitcher(200 ms)` for text; `SlideTransition` for the title |
| Lock card | `AnimatedContainer`/`Card` with `TweenAnimationBuilder` | one-shot `TweenSequence` translateX (3 px) |
| Feature grid | `GridView`/`Wrap` + `VisibilityDetector` or `ScrollController` | `Interval` entrance; desktop reveal via scroll listener |
| Blob | `DecoratedBox` + `Transform` | `AnimationController(24 s)..repeat(reverse: true)` |
| CTA block | `FadeTransition` + `ScaleTransition` | `Interval(0.6, 0.9)` |

Flutter timings must mirror the table above: 400 ms logo, 500 ms line reveal,
250 ms body/stats/cards, 300 ms CTA, 60/80 ms stagger, 200 ms hover/language,
300 ms shake, 450 ms ripple, 8 s shimmer period, 1.6 s wave cycle.

## Reduced motion rules

- `prefers-reduced-motion: reduce` (OS) and `html[data-motion="reduce"]` (dev)
  disable every animation and transition (`animation:none!important`).
- Entrance elements render at their final position immediately.
- Waveform bars are drawn at mid height (20 px of the 48 px box) and never loop.
- Blob is removed; shimmer and ripple are skipped in JS.
- In Flutter: check `MediaQuery.disableAnimationsOf(context)` and use
  `Duration.zero`, `controller.value = 1`, and a static painter.

## Contrast ratios (WCAG 2.1, sRGB)

| Text | Background | Ratio |
| --- | --- | --- |
| #1A1333 body (light) | #FBF9FF | 16.96:1 |
| #5B5673 muted (light) | #FBF9FF | 6.65:1 |
| #5B21B6 primary (light) | #FBF9FF | 8.60:1 |
| #FFFFFF button label | #5B21B6 | 8.98:1 |
| #F5F3FF body (dark) | #0F0A1F | 17.67:1 |
| #A6A0C0 muted (dark) | #0F0A1F | 7.76:1 |
| #C4B5FD link (dark) | #0F0A1F | 10.50:1 |
| #F5F3FF body on card | #1A1333 | 16.16:1 |
| #A6A0C0 muted on card | #1A1333 | 7.10:1 |

## Measured checks

- Inline JS after minification: **5,939 bytes** (< 8 KB).
- Language switch hero height delta at desktop: **6.0 px** (dev panel, EN→MY).
  Phone widths rely on the fixed `.body` min-height (112 px) and
  `min-height: 2.7em` title, so the delta stays under the same 8 px budget.
- No runtime errors (`Errors 0` in the dev panel after load and language swaps).
- Font served from `fonts/NotoSansMyanmar.ttf`; Burmese renders without tofu.

## Deviations from the brief

- The language control is a two-button radio group (`မြန်မာ` / `EN`) with
  `aria-checked`, satisfying the accessibility requirement; the brief also asked
  for a single toggle label, which would not expose the radio group.
- The footer is the placeholder `Zero Recap · v1.0.0` (no AppStrings key exists).
- The app ships a light theme only today; the prototype's dark palette is a
  preview for the future token phase.
