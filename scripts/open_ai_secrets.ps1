$path = Join-Path (Split-Path $PSScriptRoot -Parent) 'lib\config\ai_secrets.dart'
$example = Join-Path (Split-Path $PSScriptRoot -Parent) 'lib\config\ai_secrets.example.dart'
if (-not (Test-Path $path)) {
  Copy-Item $example $path
}
notepad $path
