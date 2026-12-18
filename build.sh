#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/Asteri.app
rm -rf build
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
swiftc -O -o "$APP/Contents/MacOS/Asteri" *.swift
strip -x "$APP/Contents/MacOS/Asteri"
codesign --force --sign - "$APP"
echo "Built $APP ($(du -sh "$APP" | cut -f1))"
