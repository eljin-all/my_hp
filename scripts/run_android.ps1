$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\env.ps1"

$projectRoot = Split-Path $PSScriptRoot -Parent
Set-Location $projectRoot

$adb = Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
$emulator = Join-Path $env:ANDROID_HOME 'emulator\emulator.exe'
$avd = 'my_hp'

$devices = & $adb devices
$hasEmulator = $devices -match 'emulator-\d+\s+device'

if (-not $hasEmulator) {
  Write-Host 'Запускаю эмулятор my_hp...' -ForegroundColor Cyan
  Start-Process $emulator -ArgumentList @('-avd', $avd, '-no-snapshot', '-gpu', 'auto', '-no-boot-anim', '-no-metrics')
  & $adb wait-for-device
  Write-Host 'Ожидаю загрузку Android...' -ForegroundColor Cyan
  for ($i = 0; $i -lt 120; $i++) {
    $booted = (& $adb shell getprop sys.boot_completed 2>$null).Trim()
    if ($booted -eq '1') { break }
    Start-Sleep -Seconds 2
  }
}

Write-Host 'Собираю и запускаю My HP...' -ForegroundColor Green
flutter run -d emulator-5554
