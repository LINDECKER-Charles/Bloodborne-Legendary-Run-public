# Points the package at the installer of a public release: its version, release notes, installer
# address and checksum. Every value must replace exactly one place, or no file is written.
param(
  [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
  [Parameter(Mandatory)][ValidatePattern('^https://github\.com/\S+\.exe$')][string]$Url,
  [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{64}$')][string]$Checksum
)
$ErrorActionPreference = 'Stop'

$packageDir = Join-Path $PSScriptRoot 'bloodborne-legendary-run'
$nuspec = Join-Path $packageDir 'bloodborne-legendary-run.nuspec'
$installScript = Join-Path (Join-Path $packageDir 'tools') 'chocolateyinstall.ps1'

$edits = @(
  @{ File = $nuspec; Pattern = '(?<=<version>)[^<]*(?=</version>)'; Value = $Version },
  @{ File = $nuspec; Pattern = '(?<=<releaseNotes>[^<]*/releases/tag/v)[^<]*(?=</releaseNotes>)'
     Value = $Version },
  @{ File = $installScript; Pattern = "(?<=\`$softwareVersion = \[version\]')[^']*(?=')"
     Value = $Version },
  @{ File = $installScript; Pattern = "(?<=\bUrl64bit\s*=\s*')[^']*(?=')"; Value = $Url },
  @{ File = $installScript; Pattern = "(?<=\bChecksum64\s*=\s*')[^']*(?=')"; Value = $Checksum }
)

$texts = @{}
foreach ($edit in $edits) {
  $file = $edit.File
  if (-not $texts.ContainsKey($file)) { $texts[$file] = [IO.File]::ReadAllText($file) }
  $count = [regex]::Matches($texts[$file], $edit.Pattern).Count
  if ($count -ne 1) {
    throw "$(Split-Path $file -Leaf): '$($edit.Pattern)' matches $count places, not one."
  }
  $texts[$file] = [regex]::Replace($texts[$file], $edit.Pattern, $edit.Value.Replace('$', '$$'))
}

$utf8 = New-Object System.Text.UTF8Encoding $false
foreach ($file in $texts.Keys) { [IO.File]::WriteAllText($file, $texts[$file], $utf8) }
Write-Host "The package now installs $Version from $Url ($Checksum)."
