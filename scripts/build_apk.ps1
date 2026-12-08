$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
flutter build apk --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Copy-Item "$root\build\app\outputs\flutter-apk\app-release.apk" "$root\apk\my_hp_v2.apk" -Force
Write-Host 'APK: apk\my_hp_v2.apk' -ForegroundColor Green
