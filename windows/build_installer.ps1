$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$dist = Join-Path $root "dist"
$payloadDir = Join-Path $root "payload"
$payload = Join-Path $payloadDir "GlidePayload.zip"
$setupOut = Join-Path $root "setup"

Write-Host "Publishing Glide..."
dotnet publish "$root\src\Glide.Windows\Glide.Windows.csproj" -c Release -r win-x64 --self-contained true -o $dist
if (-not (Test-Path "$dist\Glide.exe")) { throw "Glide.exe was not published." }

Write-Host "Packing the installer payload..."
New-Item -ItemType Directory -Force -Path $payloadDir | Out-Null
if (Test-Path $payload) { Remove-Item $payload -Force }
Compress-Archive -Path "$dist\*" -DestinationPath $payload -Force

Write-Host "Building GlideSetup.exe..."
dotnet publish "$root\src\Glide.Setup\Glide.Setup.csproj" -c Release -r win-x64 --self-contained true -o $setupOut
$setup = Join-Path $setupOut "GlideSetup.exe"
if (-not (Test-Path $setup)) { throw "GlideSetup.exe was not built." }

Copy-Item $setup (Join-Path $root "GlideSetup.exe") -Force
Write-Host ""
Write-Host "Installer package ready:"
Write-Host "  $root\GlideSetup.exe"
Write-Host "Run GlideSetup.exe to install Glide into Program Files."
