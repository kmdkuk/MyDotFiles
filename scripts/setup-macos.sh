#!/usr/bin/env bash
# Apply macOS preferences. Safe to rerun: apps restart only when a value changes.
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
changed=0

# set_default <domain> <key> <type> <value> <value as printed by "defaults read">
function set_default() {
    if [ "$(defaults read "$1" "$2" 2>/dev/null || true)" = "$5" ]; then
        return
    fi
    defaults write "$1" "$2" "$3" "$4"
    changed=1
}

# clear_array <domain> <key>
function clear_array() {
    if [ "$(defaults read "$1" "$2" 2>/dev/null | tr -d '[:space:]')" = "()" ]; then
        return
    fi
    defaults write "$1" "$2" -array
    changed=1
}

function restart_if_changed() {
    if [ "$changed" = "1" ]; then
        killall "$1" 2>/dev/null || true
    fi
    changed=0
}

echo "Dock: show only running apps, in the smallest size, and hide it when unused"
clear_array com.apple.dock persistent-apps
clear_array com.apple.dock persistent-others
set_default com.apple.dock show-recents -bool false 0
# 16 is the smallest size that System Settings offers
set_default com.apple.dock tilesize -int 16 16
set_default com.apple.dock magnification -bool false 0
set_default com.apple.dock autohide -bool true 1
restart_if_changed Dock

echo "Desktop: hide icons and widgets"
set_default com.apple.finder CreateDesktop -bool false 0
restart_if_changed Finder
set_default com.apple.WindowManager StandardHideWidgets -bool true 1
set_default com.apple.WindowManager StageManagerHideWidgets -bool true 1
restart_if_changed WindowManager

echo "Keyboard: free Ctrl+Space from switching input sources"
# 60 is "Select the previous input source"; 32, 49, 262144 mean Ctrl+Space
hotkey_enabled="$(defaults export com.apple.symbolichotkeys - 2>/dev/null |
    plutil -extract AppleSymbolicHotKeys.60.enabled raw - 2>/dev/null || true)"
if [ "$hotkey_enabled" != "false" ]; then
    defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
        '<dict><key>enabled</key><false/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>262144</integer></array></dict></dict>'
    # Apply without logging out
    /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
fi

echo "Raycast: open with Ctrl+Space"
if [ "$(defaults read com.raycast.macos raycastGlobalHotkey 2>/dev/null || true)" != "Control-49" ]; then
    # Raycast reads the hotkey at launch
    raycast_was_running=0
    if killall Raycast 2>/dev/null; then
        raycast_was_running=1
        sleep 2
    fi
    defaults write com.raycast.macos raycastGlobalHotkey -string "Control-49"
    if [ "$raycast_was_running" = "1" ]; then
        open -g -a Raycast || true
    fi
fi

echo "Karabiner-Elements: reload the linked settings"
# The service name has a version suffix that depends on the release
karabiner="$(launchctl list | awk '/org\.pqrs\.service\.agent\.Karabiner-Console-User-Server/ { print $3; exit }')"
if [ -n "$karabiner" ]; then
    launchctl kickstart -k "gui/$(id -u)/${karabiner}" || true
fi

echo "Input source: Google Japanese Input"
if [ -d "/Library/Input Methods/GoogleJapaneseInput.app" ]; then
    swift "${root}/scripts/enable-google-ime.swift" || true
else
    echo "skip: Google Japanese Input is not installed"
fi
