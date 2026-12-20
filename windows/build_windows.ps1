$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
dotnet publish "$root\src\Glide.Windows\Glide.Windows.csproj" -c Release -r win-x64 --self-contained true -o "$root\dist"
Write-Host "Built $root\dist\Glide.exe"
