# Studio device checklist

Run on a real Android device with the release build. Fill the Result column
with pass/fail and what the voice actually said.

| # | Step | Expected | Result |
| --- | --- | --- | --- |
| 1 | Install a voice from Voices | Download completes, voice becomes selected | |
| 2 | Type a Burmese sentence, press Generate | Audio plays, dock shows Speaking then Ready | |
| 3 | Press Export | MP4/MP3 saved, path shown in the controls card | |
| 4 | Speak "API" in English | "A P I" (letters), not "appy" | |
| 5 | Speak "GPU" in English | "G P U" | |
| 6 | Speak "US" in English | "U S" | |
| 7 | Speak "NASA" in English | "nasa" as a word | |
| 8 | Speak "HELLO" in English | "hello" as a word | |
| 9 | Speak "API" inside a Burmese sentence | Burmese part unchanged, "A P I" in place | |
| 10 | Speak "GPU" inside a Burmese sentence | Burmese part unchanged, "G P U" in place | |
| 11 | Speak "US" inside a Burmese sentence | Burmese part unchanged, "U S" in place | |
| 12 | Speak "NASA" inside a Burmese sentence | Burmese part unchanged, "nasa" in place | |
| 13 | Speak "HELLO" inside a Burmese sentence | Burmese part unchanged, "hello" in place | |
| 14 | Reuse a history row | Text loads into the editor | |
| 15 | Tap a sample card | Sample loads, card shows the check | |
| 16 | Change voice, generate again | New voice is used | |
| 17 | Consume the daily quota | Dock primary disables, reset hint shows | |
| 18 | Switch language to English and back | All labels switch, no mixed strings | |
| 19 | Switch theme (settings) | Page remains readable | |
| 20 | Rotate the device | No overflow, dock stays fixed | |
| 21 | Open the keyboard in the editor | Dock hides, editor keeps focus | |
| 22 | Turn on reduced motion in system settings | Advanced section opens without animation | |

Notes: the app currently ships a light theme only, so the theme step checks the
settings toggle rather than a dark palette.
