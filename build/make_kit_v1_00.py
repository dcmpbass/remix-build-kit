#!/usr/bin/env python3
"""v1.00 - Put the build kit together from checked inputs. Same inputs, same kit.

Usage: make_kit_v1_00.py --sdk DIR --cxx-runtime DIR --ubuntu-debs DIR --downloads DIR [--lld FILE] NEW_KIT_DIR
  --sdk          the SDK made by build_sdk_v1_00.sh
  --cxx-runtime  the C++ runtime made by the same script
  --ubuntu-debs  the Ubuntu 22.04 packages, checked against ../sdk/sysroot-jammy/fetch_list_v1_00.tsv
  --downloads    the files of inputs-v1.00.tsv, checked against that list
  --lld          an lld program that was already taken out of the LLVM 20.1.8 archive (its checksum is checked)
Only copies files. Uses dpkg-deb to unpack. Writes KIT-CONTENTS.txt and SHA256SUMS.
"""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import zipfile

SYSROOT_PACKAGES = ("libc6", "libc6-dev", "libgcc-12-dev", "libgcc-s1", "linux-libc-dev")
DOC_PACKAGES = ("gcc-12-base",)  # holds the licence text of the GCC files
# libc++.so.1 of the SDK needs libatomic.so.1, which a plain Ubuntu 22.04 does not have.
SDK_PACKAGES = ("libatomic1",)
# Libraries that the bundled compiler and linker need and that a small Linux system may lack.
TOOL_PACKAGES = ("libedit2", "libbsd0", "libmd0", "libffi8", "libxml2", "libicu70", "liblzma5",
                 "libtinfo6", "libzstd1", "zlib1g")
LLVM_PACKAGES = ("clang-21", "libclang-cpp21", "libllvm21", "libclang-common-21-dev")
HERE = Path(__file__).resolve().parent
MATERIAL = HERE.parent / "sdk"
LLD_SHA256 = "4213c4392590fad303a8c36dc4819e46a3d344ee656ee6431204410f36a79d3d"
LIB = "usr/lib/x86_64-linux-gnu"
GCC = "usr/lib/gcc/x86_64-linux-gnu/12"
LINK_FILES = (f"{LIB}/Scrt1.o", f"{LIB}/crt1.o", f"{LIB}/crti.o", f"{LIB}/crtn.o", f"{LIB}/libc.so",
              f"{LIB}/libc_nonshared.a", f"{LIB}/libm.so", f"{LIB}/libmvec.so", f"{LIB}/libpthread.a",
              f"{LIB}/libdl.a", f"{LIB}/librt.a", f"{GCC}/crtbegin.o", f"{GCC}/crtbeginS.o", f"{GCC}/crtend.o",
              f"{GCC}/crtendS.o", f"{GCC}/libgcc.a", f"{GCC}/libgcc_s.so", "lib/x86_64-linux-gnu/libc.so.6",
              "lib/x86_64-linux-gnu/libm.so.6", "lib/x86_64-linux-gnu/libmvec.so.1",
              "lib/x86_64-linux-gnu/libgcc_s.so.1", "lib/x86_64-linux-gnu/ld-linux-x86-64.so.2",
              "lib64/ld-linux-x86-64.so.2")


def sha256(path):
    with open(path, "rb") as handle:
        return hashlib.file_digest(handle, "sha256").hexdigest()


def ubuntu_index(fetch_list):
    lines = Path(fetch_list).read_text().splitlines()
    if lines[0] != "package\tversion\tpool_path\tsize\tsha256":
        raise SystemExit("unexpected fetch list header")
    return {f[0]: (f[1], f[2], f[4]) for f in (line.split("\t") for line in lines[1:])}


def read_inputs(folder):
    """Return path, size and SHA-256 of the files in inputs-v1.00.tsv."""
    inputs = {}
    for line in (HERE / "inputs-v1.00.tsv").read_text().splitlines()[1:]:
        name, size, digest, _ = line.split("\t")
        inputs[name] = (Path(folder) / name, int(size), digest)
    return inputs


def checked(entry):
    path, size, digest = entry
    if not path.is_file() or path.stat().st_size != size or sha256(path) != digest:
        raise SystemExit(f"missing file or checksum mismatch: {path}")
    return path


def unpack(names, index, folder, target, origin, record):
    for name in names:
        version, pool, expected = index[name]
        deb = Path(folder) / Path(pool).name
        if sha256(deb) != expected:
            raise SystemExit(f"checksum mismatch: {deb}")
        subprocess.run(["dpkg-deb", "-x", str(deb), str(target)], check=True)
        record.append((origin, name, version, expected))


def copy(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    if source.is_symlink():
        destination.symlink_to(os.readlink(source))
    else:
        shutil.copyfile(source, destination)
        destination.chmod(0o755 if source.stat().st_mode & 0o111 else 0o644)


def copy_tree(source, destination, skip=lambda path: False):
    for path in sorted(source.rglob("*")):
        relative = path.relative_to(source)
        if (path.is_symlink() or path.is_file()) and not skip(relative.as_posix()):
            copy(path, destination / relative)


def inside(root, name):
    """Resolve one path in the sysroot without leaving it, and return every link on the way."""
    seen, current = [], Path("/" + str(name).lstrip("/"))
    for _ in range(40):
        done = Path("/")
        for part in current.parts[1:]:
            here = root / str(done / part).lstrip("/")
            if here.is_symlink():
                link = os.readlink(here)
                seen.append((done / part).as_posix().lstrip("/"))
                rest = current.parts[len((done / part).parts):]
                base = Path("/") if link.startswith("/") else done
                current = Path(os.path.normpath(base / link.lstrip("/") if link.startswith("/") else base / link), *rest)
                break
            done = done / part
        else:
            seen.append(current.as_posix().lstrip("/"))
            return seen
    raise SystemExit(f"too many links: {name}")


def make_sysroot(root, target):
    wanted = set()
    names = [n for n in LINK_FILES if os.path.lexists(root / n)]
    for folder in ("usr/include", f"{GCC}/include"):
        names += [p.relative_to(root).as_posix() for p in (root / folder).rglob("*") if p.is_symlink() or p.is_file()]
    for name in names:
        for found in inside(root, name):
            if not os.path.lexists(root / found):
                raise SystemExit(f"not in the packages: {name}")
            wanted.add(found)
    for name in sorted(wanted):
        source = root / name
        destination = target / name
        if os.path.lexists(destination):
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        if source.is_symlink():
            link = os.readlink(source)
            if link.startswith("/"):  # stay inside the sysroot
                link = os.path.relpath(root / link.lstrip("/"), source.parent)
            destination.symlink_to(link)
        elif source.is_file():
            copy(source, destination)


WRAPPER = """#!/bin/sh
# v1.00 - Start the bundled {what} with the libraries of this kit.
here=$(dirname -- "$(readlink -f -- "$0")")/..
LD_LIBRARY_PATH=$here/lib${{LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}}
export LD_LIBRARY_PATH
exec "$here/{program}"{extra} "$@"
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("--sdk", "--cxx-runtime", "--ubuntu-debs", "--downloads"):
        parser.add_argument(name, required=True, type=Path)
    parser.add_argument("--lld", type=Path)
    parser.add_argument("kit", type=Path)
    args = parser.parse_args()
    inputs = read_inputs(args.downloads)
    kit = args.kit.resolve()
    kit.mkdir()
    record = []
    ubuntu = ubuntu_index(MATERIAL / "sysroot-jammy/fetch_list_v1_00.tsv")
    with tempfile.TemporaryDirectory(prefix=".kit-", dir=kit.parent) as work:
        work = Path(work)
        for name in ("sys", "lib", "llvm"):
            (work / name).mkdir()
        unpack(SYSROOT_PACKAGES + DOC_PACKAGES + SDK_PACKAGES, ubuntu, args.ubuntu_debs, work / "sys", "Ubuntu 22.04", record)
        make_sysroot(work / "sys", kit / "sysroot")
        for name in SYSROOT_PACKAGES + SDK_PACKAGES:
            copy((work / "sys/usr/share/doc" / name / "copyright").resolve(), kit / "licenses/ubuntu" / f"{name}.txt")

        for name in ("GPL-2", "GPL-3", "LGPL-2.1", "Apache-2.0"):
            copy(HERE / "licenses" / f"{name}.txt", kit / "licenses/texts" / f"{name}.txt")

        # SDK as built, plus the C++ runtime. Both get the same corrected libunwind.
        copy_tree(args.sdk, kit / "sdk", skip=lambda p: p.startswith("bin/logs"))
        # The original notice says that the public repository is the source. That is not true for this changed build.
        copy(HERE / "rexglue-notice-v1.00.txt", kit / "sdk/bin/rexglue-NOTICE.txt")
        for path in sorted([*MATERIAL.glob("common/sdk-patches-*/*.patch"), *MATERIAL.glob("common/sdk-provenance-*/*.patch"),
                            *MATERIAL.glob("common/ffmpeg-lgpl-*/*.patch"), *MATERIAL.glob("common/llvm-patches-*/*.patch")]):
            copy(path, kit / "licenses/changes" / path.name)
        # The SDK build writes its own install path into this file. Make it relative to the file.
        pc = kit / "sdk/lib/pkgconfig/sdl3.pc"
        text = pc.read_text().splitlines(keepends=True)
        if not text[0].startswith("prefix="):
            raise SystemExit("unexpected sdl3.pc")
        pc.write_text("".join(["prefix=${pcfiledir}/../..\n", *text[1:]]))
        copy((work / "sys" / LIB / "libatomic.so.1").resolve(), kit / "sdk/lib/libatomic.so.1")
        runtime = args.cxx_runtime
        copy_tree(runtime / "include", kit / "cxx-runtime/include")
        for name in ("libc++", "libc++abi", "libunwind"):
            copy(args.sdk / f"lib/{name}.so.1", kit / f"cxx-runtime/lib/{name}.so.1")
        copy(runtime / "lib/libc++.so", kit / "cxx-runtime/lib/libc++.so")
        for name in ("libc++abi", "libunwind"):
            (kit / f"cxx-runtime/lib/{name}.so").symlink_to(f"{name}.so.1")
        copy(runtime / "LLVM-RUNTIMES-LICENSE-v1.00.txt", kit / "licenses/llvm-runtimes.txt")

        tools = kit / "tools"
        for name in LLVM_PACKAGES:
            deb = checked(next(entry for file, entry in inputs.items() if file.startswith(name + "_")))
            subprocess.run(["dpkg-deb", "-x", str(deb), str(work / "llvm")], check=True)
            record.append(("apt.llvm.org", name, deb.name.split("_")[1], sha256(deb)))
        unpack(TOOL_PACKAGES, ubuntu, args.ubuntu_debs, work / "lib", "Ubuntu 22.04", record)
        copy(work / "llvm/usr/lib/llvm-21/bin/clang-21" if not (work / "llvm/usr/lib/llvm-21/bin/clang-21").is_symlink()
             else (work / "llvm/usr/lib/llvm-21/bin/clang-21").resolve(), tools / "libexec/clang-21")
        lld = args.lld
        if lld is None:
            lld = work / "lld"
            with tarfile.open(checked(inputs["LLVM-20.1.8-Linux-X64.tar.xz"]), "r|xz") as tar, open(lld, "wb") as out:
                for item in tar:
                    if item.name == "LLVM-20.1.8-Linux-X64/bin/lld":
                        shutil.copyfileobj(tar.extractfile(item), out)
                        break
            lld.chmod(0o755)
        if sha256(lld) != LLD_SHA256:
            raise SystemExit("unexpected lld program")
        copy(lld, tools / "libexec/ld.lld")
        record.append(("LLVM release llvmorg-20.1.8, LLVM-20.1.8-Linux-X64.tar.xz", "lld", "20.1.8", LLD_SHA256))
        # clang finds its own headers at ../lib/clang/21 of its program.
        copy_tree(work / "llvm/usr/lib/llvm-21/lib/clang/21/include", tools / "lib/clang/21/include",
                  skip=lambda p: p.split("/")[-1].startswith(("arm_", "opencl", "altivec", "riscv", "sifive")))
        for name in ("libLLVM.so.21.1", "libclang-cpp.so.21.1"):
            copy((work / "llvm" / LIB / name).resolve(), tools / "lib" / name)
        for path in sorted([*(work / "lib" / LIB).glob("*.so.*"), *(work / "lib/lib/x86_64-linux-gnu").glob("*.so.*")]):
            if path.is_symlink():  # keep only the name that programs ask for
                copy(path.resolve(), tools / "lib" / path.name)
        for name in TOOL_PACKAGES:
            copy((work / "lib/usr/share/doc" / name / "copyright").resolve(), kit / "licenses/ubuntu" / f"{name}.txt")
        for name in ("clang-21",):
            copy((work / "llvm/usr/share/doc" / name / "copyright").resolve(), kit / "licenses/llvm-tools" / f"{name}.txt")
        for name, program, extra, what in (("clang-21", "libexec/clang-21", "", "C compiler"),
                                           ("clang++-21", "libexec/clang-21", " --driver-mode=g++", "C++ compiler"),
                                           ("ld.lld-20", "libexec/ld.lld", "", "linker")):
            script = tools / "bin" / name
            script.parent.mkdir(exist_ok=True)
            script.write_text(WRAPPER.format(what=what, program=program, extra=extra))
            script.chmod(0o755)
        cmake_file = checked(inputs["cmake-3.31.10-linux-x86_64.tar.gz"])
        with tarfile.open(cmake_file) as tar:
            if hasattr(tarfile, "data_filter"):
                tar.extraction_filter = tarfile.data_filter
            tar.extractall(work)
        cmake = work / "cmake-3.31.10-linux-x86_64"
        record.append(("CMake release", "cmake", "3.31.10", sha256(cmake_file)))
        copy(cmake / "bin/cmake", tools / "bin/cmake")
        share = next((cmake / "share").glob("cmake-*"))
        copy_tree(share, tools / "share" / share.name, skip=lambda p: p.split("/")[0] in ("Help", "completions"))
        copy(next(cmake.glob("doc/cmake*/Copyright.txt")), kit / "licenses/cmake.txt")
        for path in sorted(next(cmake.glob("doc/cmake*")).glob("cm*/*")):  # licences of libraries inside CMake
            copy(path, kit / "licenses/cmake-parts" / path.parent.name / path.name)
        copy(HERE / "licenses/openssl.txt", kit / "licenses/cmake-parts/openssl/LICENSE.txt")
        copy(HERE / "licenses/ninja.txt", kit / "licenses/ninja.txt")
        ninja_file = checked(inputs["ninja-linux.zip"])
        with zipfile.ZipFile(ninja_file) as archive:
            (tools / "bin/ninja").write_bytes(archive.read("ninja"))
        record.append(("Ninja release", "ninja", "1.13.2", sha256(ninja_file)))
        (tools / "bin/ninja").chmod(0o755)

    copy(HERE / "kit-notice-v1.00.txt", kit / "NOTICE.txt")
    # Python 3.10 of Ubuntu 22.04 refuses correct relative links when it unpacks, so the kit has no links.
    for path in sorted(p for p in kit.rglob("*") if p.is_symlink()):
        real = path.resolve(strict=True)
        if not real.is_file() or not real.is_relative_to(kit):
            raise SystemExit(f"unexpected link: {path}")
        path.unlink()
        shutil.copy2(real, path)

    lines = [f"{origin}\t{name}\t{version}\t{digest}" for origin, name, version, digest in record]
    (kit / "KIT-CONTENTS.txt").write_text("source\tpackage\tversion\tsha256\n" + "\n".join(lines) + "\n")
    sums = [f"{sha256(p)}  {p.relative_to(kit).as_posix()}\n" for p in sorted(kit.rglob("*"))
            if p.is_file() and not p.is_symlink()]
    (kit / "SHA256SUMS").write_text("".join(sums))
    print(f"{len(sums)} files in {kit}")


if __name__ == "__main__":
    main()
