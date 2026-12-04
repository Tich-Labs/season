#!/bin/sh
# Compiles the pure sign-in logic with its tests and runs them. No simulator needed.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$(mktemp -d)"
swiftc -O "$DIR/../SeasonApp/NativeSignIn/NativeSignInCore.swift" "$DIR/main.swift" -o "$OUT/tests"
"$OUT/tests"
rm -rf "$OUT"
