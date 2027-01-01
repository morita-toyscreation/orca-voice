#!/bin/sh
# Runs the tests. With only the Command Line Tools installed (no Xcode), Swift does not find
# its own Testing framework, so this points to it.
set -e
cd "$(dirname "$0")/.."
DEV=$(xcode-select -p)
FW="$DEV/Library/Developer/Frameworks"
if [ -d "$FW/Testing.framework" ]; then
  LIB="$DEV/Library/Developer/usr/lib"
  exec swift test -Xswiftc -F -Xswiftc "$FW" -Xlinker -F -Xlinker "$FW" \
    -Xlinker -rpath -Xlinker "$FW" -Xlinker -rpath -Xlinker "$LIB" "$@"
fi
exec swift test "$@"
