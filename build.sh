#!/bin/sh
# Builds Clawd.app, installs it to ~/Applications and restarts it. Run: sh build.sh
set -e
cd "$(dirname "$0")"
mkdir -p Clawd.app/Contents/MacOS
swiftc -O -target arm64-apple-macos13 pet.swift -o Clawd.app/Contents/MacOS/Clawd
cat > Clawd.app/Contents/Info.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Clawd</string>
<key>CFBundleIdentifier</key><string>local.clawd.pet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleName</key><string>Clawd</string>
<key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign --force -s - Clawd.app # a stable identity so the location permission sticks
mkdir -p ~/Applications && rm -rf ~/Applications/Clawd.new.app && cp -R Clawd.app ~/Applications/Clawd.new.app # copied whole, then swapped in, so a relaunch never meets a half-copied app (20 Nov crash)
rm -rf ~/Applications/Clawd.app && mv ~/Applications/Clawd.new.app ~/Applications/Clawd.app
# Restart onto the new build. The login agent (~/Library/LaunchAgents/local.clawd.pet.plist) keeps Clawd running;
# without it, fall back to opening the app.
launchctl kickstart -k "gui/$(id -u)/local.clawd.pet" 2>/dev/null || open ~/Applications/Clawd.app
sleep 4; pgrep -x Clawd >/dev/null || { sleep 6; launchctl kickstart -k "gui/$(id -u)/local.clawd.pet" 2>/dev/null || open ~/Applications/Clawd.app; } # a fresh copy can be refused at first launch (signature check, 20 and 23 Nov): try once more
