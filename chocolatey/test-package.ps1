#Requires -RunAsAdministrator
# Packs the Chocolatey package, then installs and uninstalls it silently, checking what each
# step leaves behind. Meant for a disposable Windows machine: it refuses to run where the
# application is already installed, since it would uninstall it. The tested package stays in
# OutputDirectory.
param(
  [string]$OutputDirectory = (Join-Path ([IO.Path]::GetTempPath()) 'bloodborne-legendary-run-feed')
)
$ErrorActionPreference = 'Stop'

$packageId = 'bloodborne-legendary-run'
$appName = 'Bloodborne Legendary Run'
$urlSchemeKey = 'HKCU:\Software\Classes\com.lindecker.bblr'
$newerVersion = '9.9.9+1'
$olderVersion = '0.0.1+1'
$packageDir = Join-Path $PSScriptRoot $packageId
$feed = $OutputDirectory

function Get-AppKey {
  Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
    Where-Object DisplayName -eq $appName
}

function Invoke-Choco {
  & choco @args --no-progress --yes | Out-Host
  if ($LASTEXITCODE -ne 0) { throw "choco $($args -join ' ') exited with code $LASTEXITCODE." }
}

function Assert-Check([bool]$condition, [string]$description) {
  if (-not $condition) { throw "Check failed: $description" }
  Write-Host "OK  $description"
}

if (Get-AppKey) { throw "$appName is already installed here: this test would uninstall it." }

[xml]$nuspec = Get-Content -Raw -Encoding UTF8 (Join-Path $packageDir "$packageId.nuspec")
$softwareVersion = (($nuspec.package.metadata.version -split '\.')[0..2]) -join '.'

New-Item -ItemType Directory -Force $feed | Out-Null
Invoke-Choco pack (Join-Path $packageDir "$packageId.nuspec") --output-directory $feed

Invoke-Choco install $packageId --source $feed
$key = Get-AppKey
Assert-Check ($null -ne $key) 'the application is registered after install'
$installDir = $key.InstallLocation -replace '"', ''
Assert-Check ((($key.DisplayVersion -split '\+')[0]) -eq $softwareVersion) `
  "the installed version $($key.DisplayVersion) is $softwareVersion"
Assert-Check ((Get-AuthenticodeSignature (Join-Path $installDir 'bblr.exe')).Status -eq 'Valid') `
  'bblr.exe carries a valid Authenticode signature'
Assert-Check (Test-Path $urlSchemeKey) 'the com.lindecker.bblr URL scheme is registered'

# A newer version already installed (the application updates itself) must stay in place.
Invoke-Choco uninstall $packageId --skip-powershell --skip-autouninstaller
Set-ItemProperty -Path $key.PSPath -Name DisplayVersion -Value $newerVersion
Invoke-Choco install $packageId --source $feed
Assert-Check ((Get-AppKey).DisplayVersion -eq $newerVersion) 'a newer installed version is left in place'

# An older installed version is upgraded in place (/UPDATE).
Invoke-Choco uninstall $packageId --skip-powershell --skip-autouninstaller
Set-ItemProperty -Path $key.PSPath -Name DisplayVersion -Value $olderVersion
Invoke-Choco install $packageId --source $feed
Assert-Check ((Get-AppKey).DisplayVersion -eq $key.DisplayVersion) `
  "an older installed version is upgraded in place to $($key.DisplayVersion)"

Invoke-Choco uninstall $packageId
Assert-Check ($null -eq (Get-AppKey)) 'the application is unregistered after uninstall'
Assert-Check (-not (Test-Path $installDir)) 'the installation folder is removed'
Assert-Check (-not (Test-Path $urlSchemeKey)) 'the URL scheme is unregistered'
