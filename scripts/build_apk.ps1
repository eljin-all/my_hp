param(
  [string]$ProxyUrl = ''
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# Production-сборка идёт через AI-прокси: ключ провайдера в APK не попадает.
# 32-битный android-arm не включаем: с OCR-библиотеками APK превышает
# лимит GitHub в 100 МБ. arm64 — современные устройства, x64 — эмулятор.
$flutterArgs = @(
  'build', 'apk', '--release',
  '--target-platform=android-arm64,android-x64',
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
