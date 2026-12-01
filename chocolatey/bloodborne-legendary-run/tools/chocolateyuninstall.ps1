$ErrorActionPreference = 'Stop'

# Exact name: the BBLR Test and BBLR Dev variants install side by side under their own names.
$softwareName = 'Bloodborne Legendary Run'
$uninstallTimeout = New-TimeSpan -Minutes 5

[array]$keys = Get-UninstallRegistryKey -SoftwareName $softwareName
if ($keys.Count -eq 0) {
  Write-Warning "$softwareName is not installed: nothing to uninstall."
  return
}
if ($keys.Count -gt 1) {
  throw "Several '$softwareName' installations found: $($keys.PSChildName -join ', ')."
}

Uninstall-ChocolateyPackage -PackageName $env:ChocolateyPackageName -FileType 'exe' `
  -SilentArgs '/S' -File ($keys[0].UninstallString -replace '"', '') -ValidExitCodes @(0)

# The NSIS uninstaller relaunches itself from the temp folder and returns at once.
$deadline = (Get-Date) + $uninstallTimeout
while ((Get-UninstallRegistryKey -SoftwareName $softwareName) -and (Get-Date) -lt $deadline) {
  Start-Sleep -Seconds 1
}
if (Get-UninstallRegistryKey -SoftwareName $softwareName) {
  throw "$softwareName is still registered $($uninstallTimeout.TotalMinutes) minutes after its uninstaller ran."
}
