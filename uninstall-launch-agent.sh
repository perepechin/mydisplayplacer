#!/usr/bin/env bash
set -euo pipefail

label="com.sergey.mydisplayplacer.restorer"
install_dir="$HOME/Library/Application Support/MyDisplayPlacer"
plist_path="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

launchctl bootout "$domain/$label" 2>/dev/null || true
rm -f "$plist_path"
rm -f "$install_dir/display-layout-restorer"
rm -f "$install_dir/restore-display-layout.sh"

echo "Uninstalled $label"
echo "The existing log was kept at: $install_dir/display-layout-restorer.log"
