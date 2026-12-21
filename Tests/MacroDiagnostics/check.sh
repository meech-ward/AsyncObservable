#!/bin/bash
# Exercise the actual compiler plug-in and its public declarations on macOS.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
swift build --traits Macros "$@"
bin=$(swift build --traits Macros "$@" --show-bin-path)
compile() {
  swiftc -swift-version 6 -target "$(uname -m)-apple-macos15" -parse-as-library \
    -enable-upcoming-feature ApproachableConcurrency -enable-upcoming-feature MemberImportVisibility \
    -I "$bin" -load-plugin-executable "$bin/AsyncObservableMacros#AsyncObservableMacros" \
    "$@" Tests/MacroDiagnostics/Availability.swift -c -o "$work/owner.o"
}

compile -warnings-as-errors
if compile -D INVALID_MEMBERS > "$work/errors" 2>&1; then
  echo "Expected the compiler to reject all five member annotations"
  exit 1
fi
# Check distinct source positions. A failed plug-in load must never count as a pass.
grep -F ': error: The writer is initialized with its owner.' "$work/errors" \
  | cut -d ':' -f 1-3 | sort -u > "$work/locations" || true
if [[ "$(wc -l < "$work/locations")" -ne 5 ]]; then
  cat "$work/errors"
  exit 1
fi
cat "$work/locations"
echo "PASS owner availability and deprecation accepted, all five invalid member annotations diagnosed"
