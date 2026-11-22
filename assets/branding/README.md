# App branding

The approved identity is an ivory/teal illustrated banknote with a cyan magnifier on midnight navy (#081d30). It represents examining security features. It is an abstract brand illustration, not a banknote specimen or catalog asset.

## Sources

- `app_mark_source.png`: original transparent artwork from the built-in image generation tool, preserved at its generated resolution.
- `feature_graphic_source.png`: original English feature graphic from the built-in image generation tool. English matches the existing store asset; copy uses the current Godot app name and describes guided inspection.
- `app_mark_monochrome.svg`: editable pure-vector reconstruction using the png-to-svg workflow, low-detail fidelity for Android themed icons. Semantic banknote, medallion and magnifier forms; four path elements including the masking path, plus geometric primitives. No embedded raster or external references. Engraving and shading are intentionally omitted.

## Rebuild

Requires ImageMagick on PATH. From the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build_app_branding.ps1
```

The script exports the existing Godot icon filenames, including both Android presets' adaptive layers, and the compatibility `ic_launcher.png`. The empty-note viewer uses the same `app_icon_512.png` as the project. Publisher logos and archived Eclipse resources are distinct from the active application's icon.

Store deliverables (the existing `exports/` directory is intentionally gitignored):

- `exports/playstore_icon_512.png`: 512 × 512, 8-bit RGBA PNG, opaque square canvas, identical to the Godot project icon.
- `exports/playstore_feature_graphic_1024x500.png`: 1024 × 500, 8-bit RGB PNG without alpha.

The launcher background covers all 432 × 432 pixels. Both foregrounds fit inside the central 264-pixel-diameter adaptive safe circle. Review files in `exports/branding_review/` include a circular launcher preview, a 48-pixel icon, and the themed monochrome preview. Google Play supplies its own icon corner mask.

References: [Google Play preview asset requirements](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en), [existing listing](https://play.google.com/store/apps/details?id=com.appsimple.DetectorBilleteFalso2).

## Generation prompts

Mode: built-in image_gen, followed by deterministic ImageMagick size/format exports. The monochrome SVG was authored from measured semantic forms rather than using the noisy generated monochrome trial.

### App mark

Use case: logo-brand. Create a polished premium Android app icon SYMBOL on a genuinely transparent background, square 1024x1024 canvas. App is a banknote security reference guide. Redesign of existing blue/cyan banknote-and-magnifier identity with much stronger small-size readability. Subject: one crisp stylized ivory banknote with rounded corners, rotated slightly counterclockwise, a teal inset border and minimal teal engraved line details, an abstract oval medallion (NO actual person, no real currency, no denominations). In front at lower right: one large magnifying glass with a bold vivid cyan circular ring, dark midnight-blue lens through which a simplified banknote detail is visible, and a short substantial ivory handle angled down-right. Professional restrained vector-like illustration with carefully controlled subtle dimensional shading; bold coherent shapes, very clean edges, high contrast. No text, no letters, no UV label, no dollar sign, no checkmark, no shield, no sparkles. The full unified symbol fills about 78% of the canvas width and height centered, with generous transparent padding on all sides. Everything must be legible as a 48px launcher icon on a dark navy background. Do not draw an enclosing square, app tile, rounded-square background, border, mockup, or extra objects. Output ONLY the symbol with alpha transparency.

### Feature graphic

Use case: ads-marketing. Create a premium Google Play feature graphic for Banknote Security Guide. Output landscape exactly 2048x1000 pixels (aspect 2.048:1), intended to downsample to 1024x500. Input image is the approved app BRAND SYMBOL reference, preserve this exact ivory/teal banknote and cyan magnifying glass design as the dominant illustration on the right half, fully visible with breathing room. Elegant deep midnight navy background (#081d30) with a restrained teal ambient glow behind the symbol, extremely subtle engraved banknote wave lines only near the far edges. Professional sophisticated utility app advertising, crisp modern typography, uncluttered generous spacing, superb contrast. Left half has left-aligned typography. Small uppercase label at top left, exact text: 'BANKNOTE SECURITY GUIDE'. Large bold headline on two lines, exact text: 'Know your' then 'banknotes.' Set first line ivory white and second line vivid cyan. Under it a smaller ivory-white subtitle on two lines, exact text: 'Explore security features.' then 'Review step by step.' All text within generous safe margins (at least 7% canvas width and 12% canvas height); do not overlap illustration. Right symbol spans about 40% canvas width, with sophisticated soft depth but no platform app tile or rounded-square badge. No phones, no screenshots, no additional banknotes, no real currency reproduction, no UV beam, no checkmark or authenticity claim, no ratings, no download button, no badges, no borders. The whole banner must be a cohesive composition, not a collage. Keep all text perfectly spelled.
