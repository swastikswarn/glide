#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
dotnet publish "$ROOT/src/Glide.Windows/Glide.Windows.csproj" -c Release -r win-x64 --self-contained true -o "$ROOT/dist"
echo "Built $ROOT/dist/Glide.exe"
echo "Copy the dist folder to a Windows PC and run Glide.exe."
echo "This build is local only. Do not push it to GitHub until asked."
