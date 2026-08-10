#!/usr/bin/env bash
set -euo pipefail

label="com.sergey.mydisplayplacer.restorer"
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
install_dir="$HOME/Library/Application Support/MyDisplayPlacer"
launch_agents_dir="$HOME/Library/LaunchAgents"
plist_path="$launch_agents_dir/$label.plist"
binary_path="$install_dir/display-layout-restorer"
restore_script_path="$install_dir/restore-display-layout.sh"
log_path="$install_dir/display-layout-restorer.log"
domain="gui/$(id -u)"

echo "Building display-layout-restorer..."
swift build -c release --package-path "$project_dir"

mkdir -p "$install_dir" "$launch_agents_dir"
install -m 755 "$project_dir/.build/release/display-layout-restorer" "$binary_path"
install -m 755 "$project_dir/restore-display-layout.sh" "$restore_script_path"

temporary_plist="$(mktemp "${TMPDIR:-/tmp}/mydisplayplacer.XXXXXX.plist")"
trap 'rm -f "$temporary_plist"' EXIT

plutil -create xml1 "$temporary_plist"
plutil -insert Label -string "$label" "$temporary_plist"
plutil -insert ProgramArguments -array "$temporary_plist"
plutil -insert ProgramArguments.0 -string "$binary_path" "$temporary_plist"
plutil -insert ProgramArguments.1 -string "--restore-script" "$temporary_plist"
plutil -insert ProgramArguments.2 -string "$restore_script_path" "$temporary_plist"
plutil -insert ProgramArguments.3 -string "--serial" "$temporary_plist"
plutil -insert ProgramArguments.4 -string "s858994517" "$temporary_plist"
plutil -insert ProgramArguments.5 -string "--serial" "$temporary_plist"
plutil -insert ProgramArguments.6 -string "s875574357" "$temporary_plist"
plutil -insert RunAtLoad -bool true "$temporary_plist"
plutil -insert KeepAlive -bool true "$temporary_plist"
plutil -insert LimitLoadToSessionType -string "Aqua" "$temporary_plist"
plutil -insert ProcessType -string "Background" "$temporary_plist"
plutil -insert ThrottleInterval -integer 10 "$temporary_plist"
plutil -insert StandardOutPath -string "$log_path" "$temporary_plist"
plutil -insert StandardErrorPath -string "$log_path" "$temporary_plist"
plutil -lint "$temporary_plist"
install -m 644 "$temporary_plist" "$plist_path"

launchctl bootout "$domain/$label" 2>/dev/null || true
launchctl bootstrap "$domain" "$plist_path"
launchctl enable "$domain/$label"
launchctl kickstart -k "$domain/$label"

echo "Installed and started $label"
echo "Log: $log_path"
