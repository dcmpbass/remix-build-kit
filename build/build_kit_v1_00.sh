#!/usr/bin/env bash
# v1.00 - Make the kit archive with fixed order, dates and owners, so that the same inputs give the same bytes.
# usage: build_kit_v1_00.sh NEW_WORK_FOLDER OUT.tar.xz MAKE_KIT_OPTIONS...
# MAKE_KIT_OPTIONS are those of make_kit_v1_00.py: --sdk --cxx-runtime --ubuntu-debs --downloads [--lld]
# Prints the SHA-256 of the plain tar too. That one does not depend on the version of xz.
set -euo pipefail
(($# > 2)) || { sed -n '2,5p' "$0" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P); work=$1 out=$2; shift 2; name=remix-build-kit-linux-x86_64-v1.00
[[ ! -e $out ]] || { echo "This file exists already: $out" >&2; exit 1; }
mkdir -- "$work"
nice -n 19 python3 -I "$here/make_kit_v1_00.py" "$@" "$work/$name"
LC_ALL=C nice -n 19 tar -C "$work" --sort=name --mtime=@1797897600 --owner=0 --group=0 --numeric-owner --mode=u+rwX,go+rX,go-w --format=gnu -cf - "$name" |
    tee >(sha256sum | sed 's/-$/plain tar/' >&2) | nice -n 19 xz -T"${XZ_JOBS:-2}" -6 --block-size=64MiB > "$out"
printf 'unpacked_bytes %s\n' "$(du -s --block-size=1 --apparent-size -- "$work/$name" | cut -f1)"
stat -c '%s bytes %n' -- "$out"; sha256sum -- "$out"
