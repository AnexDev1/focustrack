# Brand

| Folder | What | Make it again |
| --- | --- | --- |
| `logo` | SVG logo, PNGs in `png` | `python make_logo.py`, then `python make_icons.py` for every app icon |
| `screens` | Screenshots, illustrations and app icons, all with made-up data | set `PROMO` to a folder, `flutter test test/promo_shots_test.dart`, then `python tools/to_webp.py <folder> screens` |
| `graphics/out` | `store`, `featured`, `social` and `ads`, named by size | `node graphics/render.mjs` (add part of a name to draw only those) |
| `film/out` | Wide, vertical and web versions of the film | `node film/render.mjs wide <folder for frames>`, or `tall` |

Everything is drawn by Google Chrome, with no other tools. Ads for sizes up to 336 px wide are saved at 2 or 3 times their size, so they stay sharp.

The apps in the screenshots don't exist, and the music and sounds are made in `film/sound.js`, so nothing here needs a licence.
