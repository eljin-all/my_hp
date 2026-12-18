param(
  [string]$ProxyUrl = ''
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# Production-сборка идёт через AI-прокси: ключ провайдера в APK не попадает.
# Собираем только arm64-v8a: это современные телефоны и ARM64-образы
# эмулятора. x86_64 и 32-битный armeabi-v7a не включаем, чтобы APK был
# заметно меньше (лишние .so плагина OCR вырезаются в build.gradle.kts).
$flutterArgs = @(
  'build', 'apk', '--release',
  '--target-platform=android-arm64',
  '--dart-define=AI_USE_PROXY=true'
)
if ($ProxyUrl -ne '') {
  $flutterArgs += "--dart-define=AI_PROXY_URL=$ProxyUrl"
}

# Gradle/Flutter могут писать предупреждения в stderr — не считаем их фатальной ошибкой.
$ErrorActionPreference = 'Continue'
& flutter @flutterArgs
$flutterExitCode = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($flutterExitCode -ne 0) { exit $flutterExitCode }

$apk = "$root\build\app\outputs\flutter-apk\app-release.apk"
Copy-Item $apk "$root\apk\my_hp_v2.apk" -Force
Copy-Item $apk "$root\apk\my_hp_no_key.apk" -Force
Write-Host 'APK: apk\my_hp_v2.apk, apk\my_hp_no_key.apk' -ForegroundColor Green
