$ErrorActionPreference = "Stop"

$projectRoot = Split-Path -Parent $PSScriptRoot
$pubspec = Get-Content -LiteralPath (Join-Path $projectRoot "pubspec.yaml") -Raw
if ($pubspec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$') {
    throw "Expected a Flutter version in the form x.y.z+build"
}
$appVersion = $Matches[1]
$fileVersion = "$appVersion.$($Matches[2])"
$releaseDir = Join-Path $projectRoot "build\windows\x64\runner\Release"
$installerDir = Join-Path $projectRoot "installer"
$assetDir = Join-Path $installerDir "assets"
$buildDir = Join-Path $installerDir "build"
$distDir = Join-Path $projectRoot "dist"
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$fwDir = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319"
$wpfDir = Join-Path $fwDir "WPF"

if (-not (Test-Path $releaseDir)) {
    throw "Release directory not found: $releaseDir. Run 'flutter build windows --release' first."
}
if (-not (Test-Path $csc)) {
    throw "csc.exe not found at $csc"
}

New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
New-Item -ItemType Directory -Force -Path $distDir | Out-Null

$csFile = Join-Path $installerDir "BiliInstaller.cs"
$versionSource = Join-Path $buildDir "Version.cs"
@"
[assembly: System.Reflection.AssemblyVersion("$fileVersion")]
[assembly: System.Reflection.AssemblyFileVersion("$fileVersion")]
[assembly: System.Reflection.AssemblyInformationalVersion("$appVersion")]
namespace BiliBiliSetup {
    public static partial class Program {
        public const string AppVersion = "$appVersion";
        public const long EstimatedInstallKB = 0L;
    }
}
"@ | Set-Content -LiteralPath $versionSource -Encoding UTF8
$manifest = Join-Path $buildDir "app.manifest"
(Get-Content -Raw -LiteralPath (Join-Path $installerDir "app.manifest")).Replace('@VERSION@', $fileVersion) |
    Set-Content -LiteralPath $manifest -Encoding UTF8
$icoFile = Join-Path $assetDir "bili_setup.ico"
$heroWelcome = Join-Path $assetDir "hero_welcome.jpg"
$heroInstalling = Join-Path $assetDir "hero_installing.jpg"

# Embed the allowlist in both executables. An editable file in the destination
# must never control which paths the uninstaller can remove.
$fileList = Join-Path $buildDir "InstalledFiles.txt"
$releaseFiles = Get-ChildItem -LiteralPath $releaseDir -Recurse -Force -File
foreach ($file in @("bili_windows.exe", "flutter_windows.dll")) {
    if (-not (Test-Path -LiteralPath (Join-Path $releaseDir $file) -PathType Leaf)) {
        throw "Missing release file: $file"
    }
}
$names = @($releaseFiles | ForEach-Object { $_.FullName.Substring($releaseDir.Length + 1) })
$names += @("Uninstall.exe", "bili_setup.ico")
$names | Sort-Object -Unique | Set-Content -LiteralPath $fileList -Encoding UTF8

$refs = @(
    "/codepage:65001",
    $versionSource,
    "/resource:$fileList,InstalledFiles.txt",
    "/r:$wpfDir\PresentationCore.dll",
    "/r:$wpfDir\PresentationFramework.dll",
    "/r:$wpfDir\WindowsBase.dll",
    "/r:$fwDir\System.Xaml.dll",
    "/r:$fwDir\System.IO.Compression.dll",
    "/r:$fwDir\System.IO.Compression.FileSystem.dll",
    "/r:$fwDir\System.Windows.Forms.dll",
    "/r:$fwDir\System.Drawing.dll"
)

# 1. Build lightweight standalone Uninstall.exe
$uninstExe = Join-Path $buildDir "Uninstall.exe"
Write-Output "[1/3] Compiling Bilibili Uninstaller ($uninstExe)..."
& $csc /nologo /target:winexe /platform:x64 /optimize+ /define:UNINSTALLER_ONLY `
    "/win32icon:$icoFile" `
    "/win32manifest:$manifest" `
    "/resource:$heroWelcome,hero_welcome.jpg" `
    "/resource:$heroInstalling,hero_installing.jpg" `
    "/resource:$icoFile,bili_setup.ico" `
    "/out:$uninstExe" `
    @refs `
    $csFile
if ($LASTEXITCODE -ne 0) { throw "Failed to compile Uninstall.exe" }

# 2. Pack Release files + Uninstall.exe + bili_setup.ico into payload.zip
$stageDir = Join-Path $buildDir "stage"
if (Test-Path -LiteralPath $stageDir) {
    $stage = Get-Item -LiteralPath $stageDir -Force
    if ($stage.FullName -ne "$projectRoot\installer\build\stage" -or
        ($stage.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected staging path: $stageDir"
    }
    Remove-Item -LiteralPath $stage.FullName -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Copy-Item -Path "$releaseDir\*" -Destination $stageDir -Recurse -Force
Copy-Item -Path $uninstExe -Destination (Join-Path $stageDir "Uninstall.exe") -Force
Copy-Item -Path $icoFile -Destination (Join-Path $stageDir "bili_setup.ico") -Force
$bytes = (Get-ChildItem -LiteralPath $stageDir -Recurse -Force -File | Measure-Object -Property Length -Sum).Sum
$sizeKB = [Math]::Ceiling($bytes / 1KB)
(Get-Content -Raw -LiteralPath $versionSource).Replace('EstimatedInstallKB = 0L', "EstimatedInstallKB = ${sizeKB}L") |
    Set-Content -LiteralPath $versionSource -Encoding UTF8

$payloadZip = Join-Path $buildDir "payload.zip"
if (Test-Path $payloadZip) { Remove-Item -Force $payloadZip }
Write-Output "[2/3] Compressing payload.zip (Optimal)..."
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    $stageDir,
    $payloadZip,
    [System.IO.Compression.CompressionLevel]::Optimal,
    $false
)
$zipMB = [math]::Round((Get-Item $payloadZip).Length / 1MB, 2)
Write-Output "      payload.zip created ($zipMB MB)"

# 3. Compile single-file Setup EXE embedding payload.zip + artwork + ICO
$setupExe = Join-Path $distDir "BiliBili-Desktop-Setup-$appVersion-x64.exe"
if (Test-Path $setupExe) { Remove-Item -Force $setupExe }
Write-Output "[3/3] Compiling single-file $setupExe..."
& $csc /nologo /target:winexe /platform:x64 /optimize+ `
    "/win32icon:$icoFile" `
    "/win32manifest:$manifest" `
    "/resource:$heroWelcome,hero_welcome.jpg" `
    "/resource:$heroInstalling,hero_installing.jpg" `
    "/resource:$icoFile,bili_setup.ico" `
    "/resource:$payloadZip,payload.zip" `
    "/out:$setupExe" `
    @refs `
    $csFile
if ($LASTEXITCODE -ne 0) { throw "Failed to compile Setup EXE" }

$setupMB = [math]::Round((Get-Item $setupExe).Length / 1MB, 2)
$sha = (Get-FileHash -LiteralPath $setupExe -Algorithm SHA256).Hash.ToLowerInvariant()
"$sha  $(Split-Path -Leaf $setupExe)" | Set-Content -LiteralPath "$setupExe.sha256" -Encoding ASCII
Write-Output "SUCCESS! Built: $setupExe ($setupMB MB)"
