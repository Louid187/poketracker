# Makes the Flutter app's icons from the iOS ones (apple/.../Assets.xcassets/AppIcon*.appiconset):
#   Android: mipmap-*/ic_launcher.png (default, shiny Gyarados) and ic_launcher_<pokemon id>.png
#            for every alternate icon (App Icon picker, activity-alias per icon), plus adaptive icons
#            (Android 8+): mipmap-*/<name>_fg.png (the art at 75% of the 108dp layer, so the round or
#            squircle mask shows nearly all of it) on the art's dark edge colour, mipmap-anydpi-v26/<name>.xml.
#   Windows: windows/runner/resources/app_icon.ico from the default icon.
# Run from anywhere: powershell -ExecutionPolicy Bypass -File tools\make_flutter_icons.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$assets = Join-Path $root 'apple\PokeTracker\Resources\Assets.xcassets'
$res = Join-Path $root 'flutter\android\app\src\main\res'
$densities = @{ 'mdpi' = 48; 'hdpi' = 72; 'xhdpi' = 96; 'xxhdpi' = 144; 'xxxhdpi' = 192 }

function Resize-Png([string]$src, [int]$size, [double]$scale = 1.0) {
    $img = [System.Drawing.Image]::FromFile($src)
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $inner = [int]($size * $scale); $off = [int](($size - $inner) / 2)
    $g.DrawImage($img, $off, $off, $inner, $inner)
    $g.Dispose(); $img.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return ,$ms.ToArray()
}

$sets = Get-ChildItem $assets -Directory -Filter 'AppIcon*.appiconset'
foreach ($set in $sets) {
    $png = Get-ChildItem $set.FullName -Filter '*.png' | Select-Object -First 1
    if (-not $png) { continue }
    $base = $set.Name -replace '\.appiconset$', ''
    $name = if ($base -eq 'AppIcon') { 'ic_launcher' } else { 'ic_launcher_' + $base.Substring(8) }
    foreach ($d in $densities.Keys) {
        $dir = Join-Path $res "mipmap-$d"
        New-Item -ItemType Directory -Force $dir | Out-Null
        [System.IO.File]::WriteAllBytes((Join-Path $dir "$name.png"), (Resize-Png $png.FullName $densities[$d]))
        # Adaptive foreground: 108dp layer = 2.25 x the 48dp legacy size.
        [System.IO.File]::WriteAllBytes((Join-Path $dir "${name}_fg.png"), (Resize-Png $png.FullName ([int]($densities[$d] * 2.25)) 0.75))
    }
    $any = Join-Path $res 'mipmap-anydpi-v26'
    New-Item -ItemType Directory -Force $any | Out-Null
    $xml = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<adaptive-icon xmlns:android=`"http://schemas.android.com/apk/res/android`">`n" +
        "    <background android:drawable=`"@color/ic_launcher_background`"/>`n" +
        "    <foreground android:drawable=`"@mipmap/${name}_fg`"/>`n</adaptive-icon>`n"
    [System.IO.File]::WriteAllText((Join-Path $any "$name.xml"), $xml, (New-Object System.Text.UTF8Encoding $false))
    Write-Output "Android: $name"
}

# Background behind adaptive icons: the art's dark edge colour (IconPreview's outer gradient colour).
$values = Join-Path $res 'values'
[System.IO.File]::WriteAllText((Join-Path $values 'ic_launcher_background.xml'),
    "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<resources>`n    <color name=`"ic_launcher_background`">#1C183E</color>`n</resources>`n",
    (New-Object System.Text.UTF8Encoding $false))

# Windows .ico: PNG frames (allowed since Vista) at 16, 32, 48 and 256 px.
$default = Get-ChildItem (Join-Path $assets 'AppIcon.appiconset') -Filter '*.png' | Select-Object -First 1
$sizes = 16, 32, 48, 256
$frames = foreach ($s in $sizes) { ,(Resize-Png $default.FullName $s) }
$ms = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $ms
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $b = if ($s -ge 256) { 0 } else { $s }
    $w.Write([byte]$b); $w.Write([byte]$b); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$frames[$i].Length); $w.Write([uint32]$offset)
    $offset += $frames[$i].Length
}
foreach ($f in $frames) { $w.Write($f) }
$w.Flush()
[System.IO.File]::WriteAllBytes((Join-Path $root 'flutter\windows\runner\resources\app_icon.ico'), $ms.ToArray())
Write-Output 'Windows: app_icon.ico'
