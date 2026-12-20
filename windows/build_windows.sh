#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
powershell.exe -File "$ROOT/build_installer.ps1"
echo "Built $ROOT/GlideSetup.exe"
echo "Run GlideSetup.exe to install Glide into Program Files."
echo "This build is local only. Do not push it to GitHub until asked."
