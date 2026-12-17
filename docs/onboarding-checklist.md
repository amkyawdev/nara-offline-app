# Get Started onboarding — visual checklist

Reproduce any cell with
`prototype/onboarding/index.html?lang=my|en&theme=light|dark&motion=reduce|auto&state=locked|normal&scale=1.3`.
Open `?dev=1` for the state panel.

| View | Light | Dark | Locked | Reduced motion |
| --- | --- | --- | --- | --- |
| 360 dp · MY | [x] verified | [ ] | [x] verified | [ ] |
| 360 dp · EN | [ ] | [x] verified | [ ] | [x] verified |
| 412 dp · MY | [ ] | [ ] | [ ] | [ ] |
| 412 dp · EN | [x] verified | [ ] | [ ] | [ ] |
| ≥900 dp · MY | [x] verified | [ ] | [ ] | [ ] |
| ≥900 dp · EN | [ ] | [ ] | [ ] | [ ] |
| Text scale 1.3 · 360 | [ ] | [ ] | [ ] | [ ] |
| Text scale 1.3 · 412 | [ ] | [ ] | [ ] | [ ] |

Verified in the session browser (Chromium) at 360×800, 412×800 and 900×800
iframes. Screenshots were reviewed live; commit-ready PNGs can be produced with
the reproduction URLs above.

Acceptance checks:

- [x] Opens with no network (all assets inline except the local font).
- [x] No console errors (dev panel `Errors 0`).
- [x] Burmese renders with the bundled font.
- [x] Language switch height delta 6.0 px (< 8 px) at desktop.
- [x] Inline JS 5.9 KB (< 8 KB).
- [x] Entrance timeline ends at 1,020 ms (< 1.2 s).
- [ ] Text scale 1.3 at 360/412 (run the URLs with `&scale=1.3`).
- [ ] Screenshot matrix fully captured for the repo.
