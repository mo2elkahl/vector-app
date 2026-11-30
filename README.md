# Vector — فيكتور

**Illustrator-like vector drawing for Android — رسم فيكتور احترافي على أندرويد**

Vector is a mobile vector graphics editor in the spirit of Adobe Illustrator:
shapes, Pen Tool with Bézier curves, Arabic typography with real calligraphy
brushes, layers, alignment, Pathfinder booleans, Image Trace, and SVG / PDF /
PNG export. Android only. Version 0.1.0 is the foundation — the drawing core,
the brush engine and the import/export pipeline are in place; the toolset
grows from here.

فيكتور هو محرّر رسوميات فيكتور للهاتف على غرار أدوبي إليستريتور: أشكال، أداة
القلم بمنحنيات بيزييه، نصوص عربية بخطوط وفرش خطّ عربي حقيقية، طبقات، محاذاة،
عمليات Pathfinder، تتبّع الصور، وتصدير SVG / PDF / PNG. أندرويد فقط. الإصدار
0.1.0 هو الأساس — نواة الرسم ومحرّك الفرش وخط الاستيراد/التصدير موجودة،
والأدوات ستكبر من هنا.

## Features — الميزات

- **Canvas** — pan / pinch zoom, artboard you resize by hand (tap the empty
  canvas, drag the orange handles), grid, snap-to-grid.
  لوحة رسم بالتكبير والتحريك، والأرت بورد يتكبّر ويتصغّر باليد (اضغط على مساحة
  فارغة واسحب المقابض البرتقالية).
- **Shapes** — rectangle, ellipse, star, polygon, line, arrow; drag to draw,
  rotate / scale / move with handles.
- **Pen Tool** — tap to place anchors, drag for Bézier control points, live
  preview, undo last point.
- **Arabic calligraphy brushes** — the 17 real Illustrator Arabic brushes
  (Thuluth 70°, Diwani 90°, Nasikh 78°, Ruqaa, Farisi, Sunbeli, …) with a
  **true flat-nib engine** (swept-ellipse stroke, reed-pen geometry), plus
  Infinite Painter-style brush editor: Stroke / Head / Texture / Paint /
  Special tabs, SIZE & FLOW profile curves, Dynamics (pressure / tilt /
  velocity), Jitter, 33 blend modes, all 175 IP brush presets as parameters.
- **Text** — 16 bundled OFL Arabic font families (Amiri, Aref Ruqaa, Cairo,
  Tajawal, Almarai, Noto Naskh, Scheherazade New, Reem Kufi, Rakkas, Lalezar,
  Markazi Text, El Messiri, Changa, Mada, Harmattan, Lateef), OpenType feature
  panel (liga / calt / salt / ss01 / kern / smcp / frac), **MaddTool**
  (automatic + manual kashida), tashkeel + kashida, text on an arc, **convert
  text to outlines** (real TTF glyph outlines via a built-in parser + Arabic
  shaper with presentation forms and lam-alef ligatures), separate letters to
  vector objects.
- **Font import + renaming** — import TTF/OTF from files (WhatsApp /
  Telegram shares), rename the display name (the most important feature),
  delete, persist across restarts.
- **Layers** — reorder, show/hide, lock, rename, opacity.
- **Align & Distribute** — left / center / right / top / middle / bottom,
  center on artboard, horizontal & vertical distribution.
- **Transform panel** — position, size, rotation, flip.
- **Pathfinder** — union / subtract / intersect / exclude (via `Path.combine`).
- **Image Trace** — raster → vector (threshold, colour count, fidelity).
- **Import / Export** — SVG import & export; PDF export (Arabic text embedded
  with Amiri) and PDF import (content-stream path parsing — this is how
  PDF-compatible `.ai` files open); PNG export of the artboard; projects save
  / load as JSON.
- **Header** — File / Edit / View menus + Undo / Redo / Save / Import only,
  as requested.

## What is NOT in the app — ما ليس في التطبيق

- No AI features, no stickers, no emojis, no backgrounds (explicitly excluded
  by the owner).
- No licensed fonts or assets: every bundled font is OFL (Google Fonts).
  PixelLab / Infinite Painter assets were analysed for parameters only and
  never copied.

## File formats — الصيغ

| Import | Export |
| ------ | ------ |
| SVG, PDF (incl. PDF-compatible `.ai`), project JSON, TTF/OTF fonts, PNG/JPG images | SVG, PDF (Illustrator-compatible), PNG, project JSON |

Native `.ai` writing is impossible without the Adobe SDK; the realistic path
is PDF-compatible `.ai` import + Illustrator-compatible PDF export, which is
what this app does.

## Build — البناء

```bash
flutter pub get
bash tools/fetch_fonts.sh   # downloads the 30 OFL fonts (not committed)
python3 tools/generate_icons.py  # regenerates launcher icons (not committed)
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

- Flutter 3.50.1, Dart 3.14.0, Android SDK 35, JDK 17.
- Release signing: dedicated keystore kept **outside** the repo
  (`~/.vector-keys/vector-release.keystore`, alias `vector`); `key.properties`
  is read from `~/.vector-keys/`. A backup lives under
  `~/workspace/user/vector-keys-backup/` (never committed).
- Package: `com.mo2elkahl.vector` — display name "Vector — فيكتور".

## Continuous build on GitHub — البناء المستمر على جيت هاب

[![Build release APK](https://github.com/mo2elkahl/vector-app/actions/workflows/build-apk.yml/badge.svg)](https://github.com/mo2elkahl/vector-app/actions/workflows/build-apk.yml)

Every push to `master` builds the release APK on GitHub itself
(`.github/workflows/build-apk.yml`, Flutter 3.50.1 pinned, Java 17, Gradle
cache) and uploads the three split APKs (`arm64-v8a`, `armeabi-v7a`,
`x86_64`) as the `vector-release-apks` artifact — download it from the
Actions tab of the run. No local build machine is needed.

**Signing note — ملاحظة التوقيع:** the CI APKs are signed with the **debug
key only** (Flutter's fallback when no `key.properties` exists) — fine for
testing, NOT store-ready. For a properly signed release, add these
repository secrets and the workflow will use them automatically:
`ANDROID_KEYSTORE_BASE64` (base64 of the release keystore),
`KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`.

**Fonts & icons in the repo — الخطوط والأيقونات:** the 30 OFL font files
(`assets/fonts/`, ~8 MB) and the launcher PNGs are **not committed** (binary
files); the workflow fetches the fonts from the official `google/fonts`
repository and regenerates the icons with `tools/generate_icons.py` before
building. Run `bash tools/fetch_fonts.sh` once after cloning to get the
same files locally.

## Roadmap — خارطة الطريق

- v0.2.0 — brush feel pass (the brushes are still not right — «لا لسه»),
  more PixelLab tools (gradients, Bevel & Emboss, Warp, shape recognition).
- v0.3.0 — multi-artboard, symbols, improved PDF/AI import fidelity.
- v0.4.0 — cloud sync / backup of projects.
- Later — iOS is out of scope; Android only.

## License — الترخيص

Code: MIT. Bundled fonts: SIL Open Font License 1.1 (see each font's
`OFL.txt` where applicable; all are from Google Fonts).
