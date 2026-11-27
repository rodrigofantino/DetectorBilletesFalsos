param([switch]$ReplaceKey, [switch]$SaveOnly)

$ErrorActionPreference = 'Stop'
$server = Join-Path (Split-Path $PSScriptRoot -Parent) 'backend/server.py'
$keyDirectory = Join-Path $env:LOCALAPPDATA 'DetectorBilletesFalsos'
$keyPath = Join-Path $keyDirectory 'openai-beta.dpapi'
$previousKey = $env:OPENAI_API_KEY
$secret = $null
$pointer = [IntPtr]::Zero
try {
    $saveKey = $ReplaceKey -or -not (Test-Path -LiteralPath $keyPath -PathType Leaf)
    if (-not $saveKey) {
        $encrypted = Get-Content -LiteralPath $keyPath -Raw
        $secret = ConvertTo-SecureString $encrypted.Trim()
    } elseif (-not $ReplaceKey -and -not [string]::IsNullOrWhiteSpace($previousKey)) {
        $secret = ConvertTo-SecureString $previousKey -AsPlainText -Force
    } else {
        $secret = Read-Host 'OpenAI API key (hidden)' -AsSecureString
    }
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    $apiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer).Trim()
    if ([string]::IsNullOrWhiteSpace($apiKey)) {
        throw 'The API key is empty.'
    }
    if ($saveKey) {
        New-Item -ItemType Directory -Path $keyDirectory -Force | Out-Null
        $encrypted = ConvertFrom-SecureString $secret
        $stagedKey = Join-Path $keyDirectory ([Guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($stagedKey, $encrypted)
        if (Test-Path -LiteralPath $keyPath -PathType Leaf) {
            [IO.File]::Replace($stagedKey, $keyPath, [NullString]::Value)
        } else {
            [IO.File]::Move($stagedKey, $keyPath)
        }
    }
    if ($SaveOnly) {
        Write-Output 'OpenAI API key saved encrypted for this Windows user.'
        return
    }
    $env:OPENAI_API_KEY = $apiKey
    python $server serve
    if ($LASTEXITCODE -ne 0) { throw 'The AI server stopped with an error.' }
} finally {
    if ($pointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
    if ($null -ne $secret) { $secret.Dispose() }
    $env:OPENAI_API_KEY = $previousKey
}
