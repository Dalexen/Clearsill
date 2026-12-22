#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Part of Clearsill.
#
# Creates a stand-in home folder with made-up files, for trying Clearsill or
# taking screenshots without touching real data.
# Usage: scripts/make-demo-home.sh <new folder>
#        CLEARSILL_HOME=<folder> build/arm64/Clearsill.app/Contents/MacOS/Clearsill
set -euo pipefail
home="${1:?Usage: $0 <new folder>}"
[ ! -e "$home" ] || { echo "$home already exists" >&2; exit 1; }

# file <path> <megabytes>
file() { mkdir -p "$home/$(dirname "$1")"; mkfile -n "${2}m" "$home/$1" 2>/dev/null; dd if=/dev/urandom of="$home/$1" bs=1m count="$2" 2>/dev/null; }
app() {
    mkdir -p "$home/Applications/$1.app/Contents/MacOS"
    printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>%s</string><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>' "$2" "$3" > "$home/Applications/$1.app/Contents/Info.plist"
    file "Applications/$1.app/Contents/MacOS/$1" "$4"
}

app Papercut com.example.papercut 3.2 24; app Lanternfish org.example.lanternfish 1.8 41; app Marigold net.example.marigold 5.0 17
file "Library/Application Support/Papercut/library.db" 9
file Library/Caches/com.example.papercut/blobs 12
echo x > "$home/Library/Caches/com.example.papercut/index"
mkdir -p "$home/Library/Preferences"; echo x > "$home/Library/Preferences/com.example.papercut.plist"
file Library/Caches/org.example.lanternfish/frames 31
file Library/Caches/Google/Chrome/Default/Cache/data 48
file Library/Caches/Firefox/Profiles/demo.default/cache2 19
file "Library/Application Support/Slack/Cache/data" 14
file Library/Developer/Xcode/DerivedData/Orchard-abc/Build/out 63
file "Library/Developer/Xcode/iOS DeviceSupport/27.0 (24A300)/Symbols" 38
file Library/Caches/Homebrew/downloads/bottle 22
file .npm/_cacache/content 26
file Library/Logs/Lanternfish/session.log 3; touch -t 202610010000 "$home/Library/Logs/Lanternfish"
file Downloads/Lanternfish-1.7.dmg 27; touch -t 202610010000 "$home/Downloads/Lanternfish-1.7.dmg"
file Downloads/holiday.mov 34; mkdir -p "$home/Movies"; cp "$home/Downloads/holiday.mov" "$home/Movies/holiday.mov"
file Movies/garden-timelapse.mov 72; file Documents/scans.pdf 13; file Pictures/panorama.tiff 29; file Music/demo.wav 21
file Code/orchard/node_modules/pkg/index.js 33; echo '{}' > "$home/Code/orchard/package.json"; touch -t 202609010000 "$home/Code/orchard/node_modules"
file Code/tidal/target/debug/tidal 45; echo > "$home/Code/tidal/Cargo.toml"; touch -t 202609010000 "$home/Code/tidal/target"
file "Library/Application Support/com.oldvendor.sketchpad/data" 16; file Library/Containers/com.oldvendor.sketchpad/data 5
mkdir -p "$home/Library/LaunchAgents"
printf '<plist version="1.0"><dict><key>Label</key><string>com.oldvendor.updater</string><key>Program</key><string>/Applications/Gone.app/updater</string></dict></plist>' > "$home/Library/LaunchAgents/com.oldvendor.updater.plist"
echo "Created $home"
