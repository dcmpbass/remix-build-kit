#!/usr/bin/env bash
# v1.00 — Rebuild the pinned SDK's FFmpeg targets from its configured build tree.
set -euo pipefail

if [[ ${1:-} = --print-configure && $# = 1 ]]; then
    cat <<'FLAGS'
./configure --cc=clang-9 --arch=x86_64 --disable-everything --disable-programs --disable-all --disable-x86asm --disable-autodetect --disable-network --enable-avcodec --enable-avformat --enable-avutil --enable-decoder='mp3,mp3float,wmav2,xmaframes' --enable-parser=mpegaudio --enable-demuxer='asf,mp3' --enable-protocol=file
FLAGS
    exit 0
fi
if [[ $# != 1 || ${1:-} = --help ]]; then
    printf '%s\n' 'Usage: build_ffmpeg_v1_00.sh SDK_BUILD_DIR | --print-configure' >&2
    if [[ ${1:-} = --help ]]; then exit 0; fi
    exit 2
fi
build=$1
jobs=${SDK_JOBS:-2}
[[ $jobs = 1 || $jobs = 2 ]] || { echo 'SDK_JOBS must be 1 or 2.' >&2; exit 2; }
[[ -f $build/CMakeCache.txt ]] || { echo 'A configured SDK build directory is required.' >&2; exit 2; }
nice -n 19 cmake --build "$build" --config Release --parallel "$jobs" --target libavcodec libavutil
