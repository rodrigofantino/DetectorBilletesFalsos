param([Parameter(Mandatory=$true)][string]$FirebaseOptionsPath)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$sourceOptions = Get-Content -LiteralPath $FirebaseOptionsPath -Raw -Encoding UTF8
$null = $sourceOptions | ConvertFrom-Json
$targetDirectory = Join-Path $projectRoot 'config'
New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
$defines = @{ FIREBASE_OPTIONS = $sourceOptions } | ConvertTo-Json -Depth 10
[System.IO.File]::WriteAllText((Join-Path $targetDirectory 'local-defines.json'), $defines, [System.Text.UTF8Encoding]::new($false))
Write-Output 'Prepared ignored local Firebase configuration. No values were printed.'
