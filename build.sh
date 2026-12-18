#!/bin/sh
set -e
cd "$(dirname "$0")"
APP=build/Countdown.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
swiftc -O -o "$APP/Contents/MacOS/Countdown" main.swift
strip -x "$APP/Contents/MacOS/Countdown"
codesign --force --sign - "$APP"
echo "Built $APP ($(du -sh "$APP" | cut -f1))"
