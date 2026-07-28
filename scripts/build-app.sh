#!/bin/zsh
set -euo pipefail

project_dir="${0:A:h:h}"
app_dir="$project_dir/dist/Agent Pulse.app"
contents_dir="$app_dir/Contents"

cd "$project_dir"
swift build -c release

mkdir -p "$contents_dir/MacOS" "$contents_dir/Resources"
cp "$project_dir/.build/release/CodexAmount" "$contents_dir/MacOS/CodexAmount"
cp "$project_dir/App/Info.plist" "$contents_dir/Info.plist"
cp "$project_dir/App/AppIcon.icns" "$contents_dir/Resources/AppIcon.icns"
cp "$project_dir/App/codex.png" "$contents_dir/Resources/codex.png"
codesign --force --deep --sign - "$app_dir"

echo "$app_dir"
