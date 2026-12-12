#requires -Version 7.0
$ErrorActionPreference = 'Stop'

$source = Join-Path $PSScriptRoot 'mod'
$dist = Join-Path $PSScriptRoot 'dist'
$archive = Join-Path $dist 'neiro_lab_021.zip'
$temporaryArchive = Join-Path $dist "neiro_lab_021.$([guid]::NewGuid()).tmp"

New-Item -ItemType Directory -Force -Path $dist | Out-Null
try {
    [IO.Compression.ZipFile]::CreateFromDirectory($source, $temporaryArchive)
    [IO.File]::Move($temporaryArchive, $archive, $true)
} finally {
    [IO.File]::Delete($temporaryArchive)
}

Get-FileHash -LiteralPath $archive -Algorithm SHA256
