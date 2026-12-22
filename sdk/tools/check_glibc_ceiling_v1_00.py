#!/usr/bin/env python3
"""v1.00 — Read ELF ABI versions and declared GNU x86 ISA levels with readelf."""
import argparse
from pathlib import Path
import os
import re
import subprocess
import sys

CEILINGS = {"GLIBC": (2, 35), "GLIBCXX": (3, 4, 30), "CXXABI": (1, 3, 13)}
VERSION = re.compile(r"\bName:\s+(GLIBCXX|GLIBC|CXXABI)_([0-9]+(?:\.[0-9]+)+)(?=\s|$)")
ISA = re.compile(r"x86 ISA (?:needed|used):[^\n]*", re.I)


def candidates(paths):
    seen = set()
    for path in paths:
        if path.is_dir():
            entries = (Path(directory) / name
                       for directory, _, files in os.walk(path, followlinks=False)
                       for name in sorted(files))
        elif path.is_file():
            entries = (path,)
        else:
            raise ValueError(f"missing input or unsupported file type: {path}")
        for entry in entries:
            if not entry.is_file():
                if entry.is_symlink() and ".so" in entry.name:
                    raise ValueError(f"dangling shared-library symlink: {entry}")
                continue
            real = entry.resolve()
            if real in seen:
                continue
            seen.add(real)
            with real.open("rb") as stream:
                if stream.read(4) == b"\x7fELF":
                    yield entry


def inspect(path, readelf):
    env = dict(os.environ, LC_ALL="C")
    result = subprocess.run([readelf, "--wide", "--file-header", "--version-info", "--notes",
                             str(path.resolve())], text=True, capture_output=True, env=env)
    if result.returncode or result.stderr:
        raise ValueError(f"readelf failed for {path}: {result.stderr.strip()}")
    output = result.stdout
    versions = {name: set() for name in CEILINGS}
    for name, version in VERSION.findall(output):
        versions[name].add(tuple(map(int, version.split("."))))
    failures = []
    if (not re.search(r"^\s*Machine:\s+Advanced Micro Devices X86-64\s*$", output, re.M)
            or not re.search(r"^\s*Class:\s+ELF64\s*$", output, re.M)):
        failures.append("ELF machine or class is outside x86-64")
    if re.search(r"Name:\s+GLIBC_PRIVATE\s+Flags:", output):
        failures.append("requires GLIBC_PRIVATE")
    for name, requested in versions.items():
        above = sorted(version for version in requested if version > CEILINGS[name])
        if above:
            failures.append(f"{name} exceeds ceiling: " + ", ".join(map(dotted, above)))
    notes = ISA.findall(output)
    for note in notes:
        if re.search(r"x86-64-v(?:[3-9]|[1-9][0-9]+)\b", note):
            failures.append(note)
        if "<unknown" in note.lower():
            failures.append(f"undecoded ISA bits in {note}")
    return versions, notes, failures


def dotted(version):
    return ".".join(map(str, version))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", type=Path, nargs="+")
    parser.add_argument("--readelf", default="readelf", help="GNU readelf executable")
    args = parser.parse_args()
    count = violations = annotated = 0
    maxima = {name: () for name in CEILINGS}
    try:
        for path in candidates(args.paths):
            count += 1
            versions, notes, failures = inspect(path, args.readelf)
            annotated += bool(notes)
            for name, values in versions.items():
                maxima[name] = max(maxima[name], max(values, default=()))
            if failures:
                violations += 1
                print(f"FAIL {path}: " + " | ".join(failures))
        if not count:
            raise ValueError("no ELF files found")
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 2
    print(f"{count} ELF files, {violations} failing, {annotated} with decoded ISA declarations")
    print("Highest versions: " + ", ".join(f"{name} {dotted(version) or 'absent'}"
                                           for name, version in maxima.items()))
    print("ISA inspection uses GNU notes. An absent note provides no instruction-level assurance.")
    return int(bool(violations))


if __name__ == "__main__":
    sys.exit(main())
