$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
dotnet test "$root\tests\Glide.Windows.Tests\Glide.Windows.Tests.csproj" -c Release --nologo
