param([Parameter(Mandatory)][string]$Root)

$ErrorActionPreference = 'Stop'
# Installation registers shortcuts and the per-user uninstaller. Only run this
# test on disposable hosted runners, never on a developer's existing profile.
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\BiliBiliDesktop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or (Test-Path $reg)) {
    throw 'Installer verification requires a clean GitHub-hosted runner.'
}

$release = Join-Path $Root 'build\windows\x64\runner\Release'
$setup = Get-Item "$Root\dist\*-x64.exe"
$dir = Join-Path $env:LOCALAPPDATA "Programs\哔哩 Desktop Smoke $([guid]::NewGuid().ToString('N'))"
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$programs = [Environment]::GetFolderPath('Programs')
$shortcuts = @(
    "$desktop\哔哩哔哩桌面端.lnk",
    "$programs\哔哩哔哩桌面端\哔哩哔哩桌面端.lnk",
    "$programs\哔哩哔哩桌面端\卸载 哔哩哔哩桌面端.lnk"
)
function Invoke-SetupCheck([string]$Step, [string]$File, [string]$Options) {
    $log = Join-Path $env:RUNNER_TEMP "$Step-stderr.txt"
    Write-Output "Checking $Step in $dir"
    $p = Start-Process -FilePath $File -ArgumentList $Options -Wait -PassThru -WindowStyle Hidden -RedirectStandardError $log
    if ($p.ExitCode -ne 0) {
        Get-Content -LiteralPath $log
        throw "$Step failed with exit code $($p.ExitCode)"
    }
}

Invoke-SetupCheck 'Installation' $setup.FullName ('/S /launch=0 /D="' + $dir + '"')
foreach ($link in $shortcuts) {
    if (-not (Test-Path -LiteralPath $link -PathType Leaf)) { throw "Missing shortcut: $link" }
}
foreach ($item in Get-ChildItem -LiteralPath $release -File -Recurse) {
    $rel = $item.FullName.Substring($release.Length + 1)
    if ((Get-FileHash -LiteralPath "$dir\$rel").Hash -ne (Get-FileHash -LiteralPath $item.FullName).Hash) {
        throw "Installed file mismatch: $rel"
    }
}
$markers = @("$dir\personal.txt", "$dir\data\personal.txt")
foreach ($marker in $markers) { Set-Content -LiteralPath $marker -Value 'keep' }
$main = "$dir\bili_windows.exe"
Set-Content -LiteralPath $main -Value 'outdated executable'
Invoke-SetupCheck 'Upgrade' $setup.FullName '/S /launch=0'
if ((Get-FileHash -LiteralPath $main).Hash -ne (Get-FileHash -LiteralPath "$release\bili_windows.exe").Hash) {
    throw 'Upgrade did not replace outdated files in the registered folder'
}
Invoke-SetupCheck 'Uninstall' "$dir\Uninstall.exe" '/S'
for ($i=0; $i -lt 20 -and (Test-Path "$dir\Uninstall.exe"); $i++) {
    Start-Sleep -Milliseconds 250
}
foreach ($marker in $markers) {
    if ((Get-Content -LiteralPath $marker) -ne 'keep') { throw "Unrelated file changed: $marker" }
}
foreach ($link in $shortcuts) {
    if (Test-Path -LiteralPath $link) { throw "Shortcut remained: $link" }
}
if ((Test-Path $reg) -or @(Get-ChildItem -LiteralPath $dir -File -Recurse).Count -ne 2) {
    throw 'Unexpected registration or installed files remaining'
}
Write-Output 'All file hashes match, upgrade restored the executable, and uninstall preserved both personal files.'
