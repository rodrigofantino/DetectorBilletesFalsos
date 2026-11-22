---
name: png-to-svg
description: Convert PNG raster images into faithful, editable, pure-vector SVG artwork built from clean semantic shapes, masks, and painted detail layers. Use for logos, icons, sprites, flat illustrations, and line art; do not use for photorealistic images where tracing would create unusable geometry.
---

# PNG to SVG

Convert supplied PNG into a pure, editable SVG. Reconstruct the image as an illustration made from meaningful vector forms: large silhouettes, component shapes, masks, gradients, shadows, highlights, and controlled texture. Never embed source PNG or raster fallback.

## Core principle

Shape first, paint inside second. The final SVG must look authored from vector forms, not like a mosaic of sampled pixels.

Color quantization, edge maps, and contour extraction are analysis aids only. They must not become the final geometry one pixel or one tiny color island at a time.

## Fidelity targets

Choose target before drawing:

- `baja`: clean silhouette, major components, broad palette, minimal detail.
- `media`: balanced silhouette, materials, shadows, highlights, and recognizable texture.
- `alta`: closest practical reproduction using more semantic shapes and painted detail, while remaining clean and editable.

Default to `alta` when user asks for faithful reproduction. Fidelity level changes shape/detail budget, never changes the rule against pixel soup.

## Workflow

1. Inspect dimensions, color mode, alpha, transparency, visual complexity, and object category. Classify as `graphic`, `illustration`, `line-art`, `shaded`, or `texture-heavy`.
2. Analyze source pixels for measurements only: alpha bounding box, object center, major component proportions, dominant palette, shadows, highlights, edge density, and background clusters. Use this data to guide shapes; do not copy every pixel into geometry.
3. Build a semantic object map before SVG authoring. Identify real-world parts and materials. Example goblin tent: `silueta_lona`, `lona_frontal`, `entrada_sombra`, `postes_madera`, `cuerdas`, `parches`, `hueso`, `sombras`, `reflejos`.
4. Build a depth map. Order groups from rear to front according to physical construction. Document important overlaps. Do not let color segmentation decide depth.
5. Draw primary forms first:
   - one clean outer silhouette for the object;
   - one or a few large shapes for each physical component;
   - shared boundaries and intentional overlap between adjacent pieces;
   - holes and openings as real negative spaces or masks.
6. Paint detail inside those forms:
   - use `clipPath`, masks, gradients, opacity, and nested groups;
   - add broad shadows and highlights before fine texture;
   - add material-specific grain, stitches, folds, cracks, or wear as a small number of deliberate paths;
   - keep texture clipped to the material it belongs to.
7. Use pure-vector extraction selectively:
   - `graphic`: extract or manually refine the main silhouette and a limited number of color regions;
   - `illustration`: use quantization only to sample palette and locate broad tonal zones, then reconstruct semantic forms;
   - `line-art`: use skeleton/stroke extraction for intentional linework, then place strokes over fills;
   - `shaded`/`texture-heavy`: use masks, gradients, broad tonal shapes, and controlled detail paths; never emit one path per pixel or tiny color island.
8. Keep shape budget proportional to target. Prefer tens of meaningful paths for `baja`, dozens to low hundreds for `media`, and more only when each path represents a recognizable form, material feature, or important tonal region. A huge path count is a failure signal, not proof of fidelity.
9. Recreate materials as vector structures: wood uses directional grain and tonal variation; cloth uses folds, seams, patches, and clipped shadows; leather uses closed overlapping bands with volume; metal uses controlled hard highlights; bone uses warm ivory planes and cracks.
10. Organize layers with coherent semantic names. Every major `<g>` must have descriptive `id` and/or `inkscape:label`, never `group1`, `path42`, or color-only names. Names must match actual item parts and materials: `hoja`, `guardamano`, `empunadura`, `cuero`, `pomo`; or `lona`, `postes_madera`, `entrada`, `parches`, `cuerdas`, `hueso` for a tent.
11. Keep all coordinates in one source/viewBox system. Preserve aspect ratio and transparent background. Do not place details from source coordinates into SVG without checking alignment against the SVG render.
12. Prevent halos and gaps with shared boundaries, masks, controlled overlap, or same-fill gap coverage. Never hide errors with a background rectangle.
13. Render at source size and 2x size. Compare source and SVG side by side. Check silhouette, proportions, component placement, depth, material identity, texture direction, transparency, and small-size readability. Iterate.
14. Sanitize SVG: no `<image>`, `data:image`, base64 raster, external PNG/JPG/WebP, external fonts, or hidden source image. Ensure XML parses and IDs are unique.

## Quantitative acceptance checks

Verify when measurable:

- alpha bounding box and object center within 2% of source;
- major component proportions within 2% of source;
- silhouette overlap/IoU visually confirmed or reported;
- dominant palette and material colors preserved;
- no missing major component or wrong front/back overlap;
- no accidental background pixels or transparency holes;
- path count appropriate for fidelity target;
- no excessive tiny paths: inspect minimum-area/path-size distribution;
- no raster elements or external references.

Reject output if it looks pixelated at normal size, if each quantized region became an isolated shard, if texture is outside its material mask, or if increased detail only increases path count without improving recognizable forms.

## Deliverable

Return SVG file plus concise note stating fidelity target, pure-vector method, validation performed, path count, and known tradeoffs. Confirm no raster image is embedded. Keep source PNG untouched. Put output beside source unless user specifies another location.

## Tool selection

Use installed tools when present, such as Inkscape, Potrace, ImageMagick, OpenCV, scikit-image, or a project-native vectorizer. Use them for measurement, palette analysis, masks, and rendering; do not let automatic contour output bypass semantic shape reconstruction. Never overwrite an existing SVG without explicit permission; create suffixed output or ask when target is ambiguous.

## Quality boundaries

- Do not claim pixel-perfect equivalence; SVG rendering and rasterization differ. Report fidelity target and remaining differences.
- Never convert every pixel, quantized label, or tiny contour fragment into a path. This is the primary anti-pattern.
- Do not use raw per-cluster contour extraction as final artwork for shaded illustrations. Merge regions into semantic forms first.
- Do not hand-draw blindly from imagination when high fidelity is requested; use source measurements and rendered comparisons, then author clean forms.
- For anti-aliased edges, use alpha mask or controlled outer contour rather than thousands of fringe paths.
- Layer names must describe actual object components and materials. Reject vague names or physically incoherent stacking.
- Do not use raster-in-SVG fallback, base64 image, external image, external font, or hidden source image.
- Do not globally boost saturation or flatten all materials into one palette. Adjust measured regions selectively.
- Do not use excessive smoothing, dilation, or simplification that destroys holes, bevels, silhouettes, or material texture.
- Validate SVG parses and renders. If no renderer is available, inspect XML, paths, dimensions, IDs, references, and absence of image elements, and disclose visual QA limitation.
