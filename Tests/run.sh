#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun swiftc Sources/FolderLock.swift Sources/LockedFolderIcon.swift Tests/Integration.swift -o .build/integration
.build/integration
