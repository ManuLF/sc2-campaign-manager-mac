#!/bin/zsh
# Builds and runs the core logic tests against a temporary fake StarCraft II folder.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
cp Tests/CoreTests.swift build/main.swift
swiftc -swift-version 5 -o build/ccm-tests Sources/Core/*.swift build/main.swift
rm build/main.swift
./build/ccm-tests
