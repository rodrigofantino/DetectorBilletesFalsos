param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceDir = Join-Path $repoRoot 'assets/branding'
$uiDir = Join-Path $repoRoot 'godot/assets/ui'
$exportDir = Join-Path $repoRoot 'exports'
$previewDir = Join-Path $exportDir 'branding_review'
$magick = (Get-Command magick -ErrorAction Stop).Source

function Invoke-Magick {
    param([string[]]$ImageArgs)
    & $magick @ImageArgs
    if ($LASTEXITCODE -ne 0) { throw "ImageMagick failed: $ImageArgs" }
}

$mark = Join-Path $sourceDir 'app_mark_source.png'
$mono = Join-Path $sourceDir 'app_mark_monochrome.svg'
$feature = Join-Path $sourceDir 'feature_graphic_source.png'
foreach ($source in @($mark, $mono, $feature)) {
    if (-not (Test-Path -LiteralPath $source)) { throw "Missing branding source: $source" }
}
New-Item -ItemType Directory -Path $exportDir, $previewDir -Force | Out-Null

# One approved mark supplies the project, store and Android launcher artwork.
# Square backgrounds remain unmasked: the store/launcher supplies its own shape.
$icon512 = Join-Path $uiDir 'app_icon_512.png'
Invoke-Magick -ImageArgs @($mark, '-trim', '+repage', '-filter', 'Lanczos', '-resize', '400x400', '-gravity', 'center', '-background', '#081d30', '-extent', '512x512', '-alpha', 'on', '-depth', '8', "PNG32:$icon512")
Invoke-Magick -ImageArgs @($icon512, '-filter', 'Lanczos', '-resize', '192x192', '-depth', '8', "PNG32:$(Join-Path $uiDir 'app_icon_192.png')")
Copy-Item -LiteralPath $icon512 -Destination (Join-Path $exportDir 'playstore_icon_512.png')

# The complete foreground fits inside Android's central 66dp safe circle.
# 432px represents the 108dp adaptive-icon canvas, including animation overscan.
$foreground = Join-Path $uiDir 'app_icon_adaptive_foreground_432.png'
$background = Join-Path $uiDir 'app_icon_adaptive_background_432.png'
$monochrome = Join-Path $uiDir 'app_icon_adaptive_monochrome_432.png'
Invoke-Magick -ImageArgs @($mark, '-trim', '+repage', '-filter', 'Lanczos', '-resize', '216x216', '-gravity', 'center', '-background', 'none', '-extent', '432x432', '-depth', '8', "PNG32:$foreground")
Invoke-Magick -ImageArgs @('-size', '432x432', 'xc:#081d30', '-depth', '8', "PNG32:$background")
Invoke-Magick -ImageArgs @('-background', 'none', $mono, '-trim', '+repage', '-filter', 'Lanczos', '-resize', '204x204', '-gravity', 'center', '-background', 'none', '-extent', '432x432', '-depth', '8', "PNG32:$monochrome")

# Preserve the existing compatibility asset, even though current presets use app_icon_*.
Invoke-Magick -ImageArgs @($icon512, '-resize', '192x192', '-depth', '8', "PNG32:$(Join-Path $uiDir 'ic_launcher.png')")
Invoke-Magick -ImageArgs @($feature, '-filter', 'Lanczos', '-resize', '1024x500!', '-alpha', 'off', '-depth', '8', "PNG24:$(Join-Path $exportDir 'playstore_feature_graphic_1024x500.png')")

# Review at native launcher size and under an Android circular mask.
Invoke-Magick -ImageArgs @($background, $foreground, '-compose', 'over', '-composite', '-gravity', 'center', '-crop', '288x288+0+0', '+repage', '(', '-size', '288x288', 'xc:none', '-fill', 'white', '-draw', 'circle 144,144 144,0', ')', '-compose', 'CopyOpacity', '-composite', "PNG32:$(Join-Path $previewDir 'adaptive_circle.png')")
Invoke-Magick -ImageArgs @($icon512, '-resize', '48x48', "PNG32:$(Join-Path $previewDir 'icon_48.png')")
Invoke-Magick -ImageArgs @($monochrome, '-background', '#081d30', '-alpha', 'remove', '-alpha', 'off', "PNG24:$(Join-Path $previewDir 'monochrome_preview.png')")
Write-Output 'Branding exported: Godot/Android icons, Play icon 512x512, feature graphic 1024x500.'
