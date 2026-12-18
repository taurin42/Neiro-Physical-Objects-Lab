#requires -Version 7.0
$ErrorActionPreference='Stop'
function New-LabArchive($Dir,$Zip) {
  $temp="$Zip.$([guid]::NewGuid()).tmp"
  [IO.Compression.ZipFile]::CreateFromDirectory("$PSScriptRoot/$Dir",$temp)
  [IO.File]::Move($temp,$Zip,$true)
}
$out="$PSScriptRoot/dist/physical_objects_lab_0.2.0.10.zip"
New-Item -ItemType Directory -Force "$PSScriptRoot/dist" | Out-Null
New-LabArchive mod $out
Get-FileHash $out | Select-Object -ExpandProperty Hash
