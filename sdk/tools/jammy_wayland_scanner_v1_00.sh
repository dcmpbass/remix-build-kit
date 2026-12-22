#!/usr/bin/env bash
# v1.00 — Run the Jammy-native scanner with its matching system libraries.
set -euo pipefail
root=${JAMMY_SYSROOT:?Set JAMMY_SYSROOT}
syslib=$root/lib/x86_64-linux-gnu
usrlib=$root/usr/lib/x86_64-linux-gnu
exec "$syslib/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$syslib:$usrlib" \
    "$root/usr/bin/wayland-scanner" "$@"
