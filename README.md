# remix-build-kit

This is a building block for our Linux ports of Xbox 360 games:
[captam_remix](https://github.com/dcmpbass/captam_remix),
[kid_remix](https://github.com/dcmpbass/kid_remix) and
[im2_remix](https://github.com/dcmpbass/im2_remix).

**You want to play? You do not have to download anything here.** Get the game
package from one of the pages above. Its `install.sh` fetches the right kit by
itself, checks it and uses it.

## What the kit is

Each game is built on the player's own PC, from the player's own disc. That
needs a compiler, a linker, some system files and a ready-made SDK. The kit
holds these parts in one archive of about 107 MB, so that nobody has to install
or build them.

- **No game code and no game data** is in the kit or in this repository.
- **System:** 64-bit Linux with glibc 2.35 or newer, for example Ubuntu 22.04.
- **Place on the PC:** `~/.local/share/remix-build-kit`, about 0.6 GB.
- **To remove it:** `rm -r ~/.local/share/remix-build-kit`. Installed games
  keep working. The next installation fetches the kit again.

## Unofficial and modified

The kit contains a **modified** build of the
[ReXGlue SDK](https://github.com/rexglue/rexglue-sdk), which is partly based on
the Xenia emulator. It also contains a modified libunwind from LLVM 21.1.8. Our
changes are the patch files in [`sdk/common`](sdk/common).

ReXGlue, Xenia, LLVM and the other projects did not make, check or approve this
kit. **Please do not report problems with the kit or the games to them.** Report
them at the page of the game.

## What is inside

| Part | Version | From |
|---|---|---|
| ReXGlue SDK, modified | commit `f160828dc5e1` (0.13.0) | built by us |
| C++ runtime (libc++, libc++abi, libunwind) | LLVM 21.1.8, libunwind modified | built by us |
| Clang | 21.1.8 | apt.llvm.org |
| LLD | 20.1.8 | LLVM release |
| CMake | 3.31.10 | CMake release |
| Ninja | 1.13.2 | Ninja release |
| C headers and start files (glibc, GCC, Linux) | Ubuntu 22.04 | Ubuntu |
| Small libraries for the tools, libatomic | Ubuntu 22.04 | Ubuntu |

`KIT-CONTENTS.txt` in the kit lists every package with version and SHA-256.

## Files of a release

| File | What it is |
|---|---|
| `remix-build-kit-linux-x86_64-v1.00.tar.xz` | the kit |
| `remix-build-kit-v1.00-sdk-source.tar.xz` | source of the SDK with all submodules (also FFmpeg and libmspack), our patches and scripts, and the source of the C++ runtime |
| `remix-build-kit-v1.00-ubuntu-source-gcc-12.tar` | Ubuntu's source package of GCC 12 |
| `remix-build-kit-v1.00-ubuntu-source-glibc.tar` | Ubuntu's source package of glibc |
| `remix-build-kit-v1.00-ubuntu-source-linux.tar` | Ubuntu's source package of the Linux kernel, for its headers |
| `SHA256SUMS` | checksums of these files |

A published file never changes. A correction gets a new version number, and
each game package names exactly one kit by address, size and SHA-256.

## Build it yourself

You need a 64-bit Linux PC, about 10 GB of free space, and these programs:
`python3`, `patch`, `pkg-config`, `ar`, `dpkg-deb`, `curl`, `tar` and `xz`. On
Ubuntu:

```bash
sudo apt install python3 patch pkg-config binutils dpkg curl xz-utils libstdc++6
```

Use a folder without spaces in its path. The commands use the compiler of the
finished kit. Any other Clang 21 with LLD 20.1.8 works too.

**1. Unpack the kit and the SDK source.**

```bash
tar xJf remix-build-kit-linux-x86_64-v1.00.tar.xz
tar xJf remix-build-kit-v1.00-sdk-source.tar.xz
export PATH="$PWD/remix-build-kit-linux-x86_64-v1.00/tools/bin:$PATH"
export REXGLUE_LLD="$PWD/remix-build-kit-linux-x86_64-v1.00/tools/bin/ld.lld-20"
```

**2. Build the C++ runtime and the SDK.** This downloads 115 MB of Ubuntu
packages. On a fast PC with 2 jobs it took 11 minutes.

```bash
bash remix-build-kit-v1.00-sdk-source/remix-build-kit/build/build_sdk_v1_00.sh \
  remix-build-kit-v1.00-sdk-source sdk-work --jobs 2
```

**3. Put the kit together.** This downloads the finished tools, 2.1 GB, because
LLVM offers LLD only as a part of a large archive.

```bash
cd remix-build-kit-v1.00-sdk-source/remix-build-kit/build
bash fetch_inputs_v1_00.sh ../../../downloads
bash build_kit_v1_00.sh ../../../kit-work ../../../my-kit.tar.xz \
  --sdk ../../../sdk-work/sdk --cxx-runtime ../../../sdk-work/cxx-runtime \
  --ubuntu-debs ../../../sdk-work/debs --downloads ../../../downloads
```

### What to expect

- **The same inputs give the same kit,** byte for byte.
- **The SDK we ship** was built with Ubuntu's Clang 21.1.8 (`6ubuntu1`). With
  that compiler, all files built from this source are identical to ours, except
  for three: a text file with the folder of the build, a record that names the
  toolchain file, and the notice of the `rexglue` tool, which we replaced.
- **With the compiler of the kit** the machine code is the same too. The files
  then hold another version text of the compiler.

`build/make_sdk_source_v1_00.sh` and `build/pack_sources_v1_00.sh` are the
scripts that made the source files of the release.

To change FFmpeg, libmspack or any other library, edit its source under
`rexglue-sdk/thirdparty` and repeat step 2. You can copy a changed library over
the one in the kit or in an installed game.

## Use of AI

The scripts, patches and documents in this repository were written with AI
models. The kit was checked with automatic tests, for example by building the
SDK from the published source and comparing every file. Not every line has been
read by a person. The third-party source code is unchanged except for the patch
files.

## Licences

Our own scripts and documents are under the [MIT licence](LICENSE). The parts of
the kit keep their own licences. [NOTICE](NOTICE) lists them, and the kit holds
all texts in `licenses/` and `sdk/licenses/`. This independent project has no
affiliation with the projects named here or with the makers of the games.
