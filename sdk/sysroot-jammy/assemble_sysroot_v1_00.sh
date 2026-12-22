#!/usr/bin/env bash
# v1.00 — Verify and extract Jammy packages into an isolated sysroot.
set -euo pipefail
[[ $# = 2 ]] || { printf 'Usage: %s DEBS_DIR SYSROOT_OUT\n' "${0##*/}" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
debs=$(cd -- "$1" && pwd -P)
out=$(cd -- "$(dirname -- "$2")" && printf '%s/%s\n' "$PWD" "$(basename -- "$2")")
die() { echo "$*" >&2; exit 1; }
[[ ! -L $out ]] || die 'Sysroot output cannot be a symlink.'
if [[ -e $out ]]; then
    [[ -d $out && -z $(find "$out" -mindepth 1 -maxdepth 1 -print -quit) ]] ||
        die 'Sysroot output must be absent or an empty directory.'
fi
packages=()
{
    IFS= read -r header
    [[ $header = $'package\tversion\tpool_path\tsize\tsha256' ]]
    while IFS=$'\t' read -r package version pool size sha; do
        file=$debs/${pool##*/}
        [[ -f $file && ! -L $file && $(stat -c %s -- "$file") = "$size" ]] &&
            printf '%s  %s\n' "$sha" "$file" | sha256sum --check --status ||
            die "Missing package or SHA-256/size mismatch: $package $version"
        packages+=("$file")
    done
} < "$here/fetch_list_v1_00.tsv"
((${#packages[@]} > 0)) || die 'Empty fetch list.'
stage=$(mktemp -d -- "$(dirname -- "$out")/.jammy-sysroot.XXXXXXXX")
trap 'if [[ -n $stage ]]; then python3 -I -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$stage"; fi' EXIT
for file in "${packages[@]}"; do
    nice -n 19 dpkg-deb -x "$file" "$stage"
done
nice -n 19 python3 -I - "$stage" <<'PY'
import os
from pathlib import Path
import sys

root = Path(sys.argv[1])
count = 0
for directory, subdirs, files in os.walk(root, followlinks=False):
    for name in subdirs + files:
        path = Path(directory) / name
        if path.is_symlink():
            target = os.readlink(path)
            if target.startswith("/"):
                # Normalize at the virtual root, including leading ".." components.
                relative = os.path.relpath(root / os.path.normpath("/" + target.lstrip("/")).lstrip("/"),
                                           path.parent)
                path.unlink()
                path.symlink_to(relative)
                count += 1
print(f"Rewrote {count} absolute symlinks")
PY
chmod 0755 -- "$stage"
mv -T -- "$stage" "$out"
stage=''
printf 'Extracted %d packages into %s\n' "${#packages[@]}" "$out"
