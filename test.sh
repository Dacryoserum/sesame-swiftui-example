#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Command Line Tools installs Swift Testing outside SwiftPM's default search path.
developer=$(xcode-select -p)
frameworks="$developer/Library/Developer/Frameworks"
lib="$developer/Library/Developer/usr/lib"
if [ -d "$frameworks/Testing.framework" ]; then
  exec swift test -Xswiftc -F -Xswiftc "$frameworks" -Xlinker -F -Xlinker "$frameworks" \
    -Xlinker -rpath -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$lib" "$@"
fi
exec swift test "$@"
