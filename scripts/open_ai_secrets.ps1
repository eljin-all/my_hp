$root = Split-Path $PSScriptRoot -Parent
$path = Join-Path $root 'lib\core\config\ai_secrets.dart'
$example = Join-Path $root 'lib\core\config\ai_secrets.example.dart'
if (-not (Test-Path $path)) {
  Copy-Item $example $path
}
notepad $path
