$ErrorActionPreference = 'Stop'

$softwareName = 'Bloodborne Legendary Run'
$softwareVersion = [version]'3.0.0'

# The application updates itself: an older installer must never downgrade it.
$installed = Get-UninstallRegistryKey -SoftwareName $softwareName | Select-Object -First 1
$installedVersion = $null
if ($installed -and -not $env:ChocolateyForce -and
    [version]::TryParse(($installed.DisplayVersion -split '\+')[0], [ref]$installedVersion) -and
    $installedVersion -ge $softwareVersion) {
  Write-Host "$softwareName $($installed.DisplayVersion) is already installed, at $softwareVersion or newer."
  return
}

# /UPDATE upgrades in place, keeping the shortcuts the user kept or removed.
$silentArgs = if ($installed) { '/S /UPDATE' } else { '/S' }

$packageArgs = @{
  PackageName    = $env:ChocolateyPackageName
  FileType       = 'exe'
  Url64bit       = 'https://github.com/LINDECKER-Charles/Bloodborne-Legendary-Run-public/releases/download/v3.0.0/Bloodborne-Legendary-Run-3.0.0-windows-setup.exe'
  Checksum64     = '76ec0e40f08d48336f2d1e1c530ef3c61849e79468b0d70825eaffbff21d3b71'
  ChecksumType64 = 'sha256'
  SilentArgs     = $silentArgs
  ValidExitCodes = @(0)
}

Install-ChocolateyPackage @packageArgs
