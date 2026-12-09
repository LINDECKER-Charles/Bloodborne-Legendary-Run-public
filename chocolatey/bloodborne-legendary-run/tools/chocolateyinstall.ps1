$ErrorActionPreference = 'Stop'

$softwareName = 'Bloodborne Legendary Run'
$softwareVersion = [version]'3.4.3'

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
  Url64bit       = 'https://github.com/LINDECKER-Charles/Bloodborne-Legendary-Run-public/releases/download/v3.4.3/Bloodborne-Legendary-Run-3.4.3-windows-setup.exe'
  Checksum64     = 'd8cacfadf77eed0c4de9a70cad4ad330408ece68ac69333b75fe4ec193852a0f'
  ChecksumType64 = 'sha256'
  SilentArgs     = $silentArgs
  ValidExitCodes = @(0)
}

Install-ChocolateyPackage @packageArgs
