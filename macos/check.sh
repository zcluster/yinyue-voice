#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -target arm64-apple-macosx14.0 -swift-version 6 -module-cache-path .build/ModuleCache \
    macos/Sources/{Panel,PanelState,Settings}.swift macos/Tests/main.swift -o .build/check
.build/check
