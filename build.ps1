#requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$outputDirectory = Join-Path $PSScriptRoot 'dist'
$modNames = @('neiro_breakable_pine', 'neiro_guardrail')
$commonRelativePath = 'lua/common/neiro'
$commonFilesByPackage = foreach ($modName in $modNames) {
    $directory = Join-Path $PSScriptRoot "mods/$modName/$commonRelativePath"
    Get-ChildItem -LiteralPath $directory -File -Filter '*.lua' |
        ForEach-Object { [pscustomobject]@{ Name = $_.Name; Hash = (Get-FileHash -LiteralPath $_.FullName).Hash } }
}
foreach ($group in ($commonFilesByPackage | Group-Object Name)) {
    if ($group.Count -ne $modNames.Count -or @($group.Group.Hash | Select-Object -Unique).Count -ne 1) {
        throw "Shared Lua file '$($group.Name)' must match across both packages."
    }
}

New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

foreach ($modName in $modNames) {
    $sourceDirectory = Join-Path $PSScriptRoot "mods/$modName"
    $outputPath = Join-Path $outputDirectory "$modName.zip"
    $stagingPath = Join-Path $outputDirectory "$modName.$([guid]::NewGuid()).tmp"

    try {
        [IO.Compression.ZipFile]::CreateFromDirectory(
            $sourceDirectory,
            $stagingPath,
            [IO.Compression.CompressionLevel]::Optimal,
            $false
        )
        $archive = [IO.Compression.ZipFile]::Open($stagingPath, [IO.Compression.ZipArchiveMode]::Update)
        try {
            foreach ($notice in @('LICENSE', 'THIRD_PARTY_NOTICES.md')) {
                [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $archive,
                    (Join-Path $PSScriptRoot $notice),
                    $notice
                ) | Out-Null
            }
        }
        finally {
            $archive.Dispose()
        }
        [IO.File]::Move($stagingPath, $outputPath, $true)
        Write-Output $outputPath
    }
    finally {
        if (Test-Path -LiteralPath $stagingPath) {
            Remove-Item -LiteralPath $stagingPath
        }
    }
}
