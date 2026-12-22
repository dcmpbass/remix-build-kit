#!/usr/bin/env bash
# v1.02 — Fetch the hash-pinned Jammy amd64 packages from a fixed snapshot of the Ubuntu archive. Run it again to continue after a stop.
set -euo pipefail
[[ $# = 1 ]] || { printf 'Usage: %s OUT_DIR\n' "${0##*/}" >&2; exit 2; }
# The normal Ubuntu servers delete old package versions. This snapshot keeps every version of the list.
export snapshot=https://snapshot.ubuntu.com/ubuntu/20261205T000000Z
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
mkdir -p -- "$1"
output=$(cd -- "$1" && pwd -P)
export output
verify() { # FILE SIZE SHA256
    [[ -f $1 && ! -L $1 && $(stat -c %s -- "$1") = "$2" ]] &&
        printf '%s  %s\n' "$3" "$1" | sha256sum --check --status
}
fetch() { # PACKAGE VERSION POOL_PATH SIZE SHA256
    set -euo pipefail
    local dest=$output/${3##*/} message
    partial=''
    trap 'if [[ -n $partial ]]; then unlink -- "$partial"; fi' EXIT
    if [[ -L $dest || ( -e $dest && ! -f $dest ) ]]; then echo "Not a regular file: $dest" >&2; exit 1; fi
    if [[ -e $dest ]]; then
        if verify "$dest" "$4" "$5"; then exit 0; fi
        echo "Damaged file, fetching it again: ${dest##*/}" >&2
    fi
    partial=$(mktemp -- "$output/.deb.XXXXXXXX")
    # The snapshot server is slow at times and then answers some requests with an error, so ask up to 20 times.
    message=$(nice -n 19 curl --fail --location --show-error --silent --retry 20 --retry-delay 3 --connect-timeout 20 --speed-limit 100 --speed-time 60 \
        --output "$partial" "$snapshot/$3" 2>&1) || { printf '%s\nDownload of %s %s failed.\n' "$message" "$1" "$2" >&2; exit 1; }
    verify "$partial" "$4" "$5" || { echo "Digest or size mismatch for $1 $2" >&2; exit 1; }
    # Only a complete and checked package gets its final name.
    mv -fT -- "$partial" "$dest"
    partial=''
    printf '%s %s\n' "$1" "$2"
}
export -f verify fetch
list=$here/fetch_list_v1_00.tsv
IFS= read -r header < "$list"
[[ $header = $'package\tversion\tpool_path\tsize\tsha256' ]]
# Eight packages at a time, because the server needs seconds to answer each request. After a failure the others are still fetched.
tail -n +2 "$list" | xargs -n 5 -P 8 bash -c 'fetch "$@"' fetch ||
    { echo 'Some packages are still missing. Run the same command again to continue.' >&2; exit 1; }
echo 'All packages are complete.'
