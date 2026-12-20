# Builds the Windows app and zips it as dist/PokeTracker-Windows-<version>.zip (portable: unzip and
# run poketracker.exe). The version comes from flutter/pubspec.yaml (same number as the iOS app).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'flutter'
$line = Select-String -Path (Join-Path $app 'pubspec.yaml') -Pattern '^version:\s*([0-9.]+)'
$version = $line.Matches[0].Groups[1].Value

Push-Location $app
try {
    flutter test
    if ($LASTEXITCODE -ne 0) { throw 'Tests failed.' }
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
} finally { Pop-Location }

$release = Join-Path $app 'build\windows\x64\runner\Release'
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$zip = Join-Path $dist "PokeTracker-Windows-$version.zip"
if (Test-Path $zip) { Remove-Item $zip }
$stage = Join-Path $dist "PokeTracker-$version"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
Copy-Item -Recurse $release $stage
Compress-Archive -Path $stage -DestinationPath $zip
Remove-Item -Recurse -Force $stage
Write-Output "Built $zip"
