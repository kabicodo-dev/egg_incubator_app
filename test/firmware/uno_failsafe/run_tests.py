#!/usr/bin/env python3
"""Compile and run actual Uno firmware against RAM-only host mocks."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", help="Path to host g++/clang++ (including .exe)")
    parser.add_argument("--variant", choices=("both", "stable", "advanced"), default="both")
    parser.add_argument("--build-dir", type=Path, help="Keep binaries in this directory")
    parser.add_argument("--extra-cxxflag", action="append", default=[])
    args = parser.parse_args()
    compiler = args.compiler or shutil.which("g++") or shutil.which("clang++")
    if not compiler:
        parser.error("No host compiler found; pass --compiler PATH_TO_G++_OR_CLANG++")
    here = Path(__file__).resolve().parent
    root = here.parents[2]
    environment = os.environ.copy()
    # Standalone Windows toolchains may need runtime DLLs beside the compiler.
    resolved = shutil.which(compiler) or compiler
    environment["PATH"] = str(Path(resolved).resolve().parent) + os.pathsep + environment.get("PATH", "")
    variants = ("stable", "advanced") if args.variant == "both" else (args.variant,)
    failures = 0
    cases = 0

    def run_in(build):
        nonlocal failures, cases
        build.mkdir(parents=True, exist_ok=True)
        for variant in variants:
            executable = build / (variant + (".exe" if os.name == "nt" else ""))
            command = [
                compiler, "-std=c++11", "-Wall", "-Wextra", "-pedantic",
                "-I" + str(here / "fakes"),
                "-I" + str(root / "docs/firmware/arduino-smarthatch/src"),
            ]
            if os.name == "nt":
                # MinGW's MS-compatible layout can override packed journals.
                command.append("-mno-ms-bitfields")
            if variant == "stable":
                command.append("-DTEST_STABLE")
            command += args.extra_cxxflag + [str(here / "regression.cpp"), "-o", str(executable)]
            print("COMPILE", subprocess.list2cmdline(command), flush=True)
            result = subprocess.run(command, env=environment, check=False, timeout=120)
            if result.returncode:
                failures += 1
                continue
            scenarios = [["startup"], ["normal"]]
            if variant == "advanced":
                scenarios.append(["retry-schedule"])
                scenarios.append(["fan-fault"])
            for kind in ("nan", "posinf", "neginf", "missing"):
                for axis in ("temperature", "humidity"):
                    for recovery in ("band", "high"):
                        scenarios.append(["fault", kind, axis, recovery])
            for scenario in scenarios:
                cases += 1
                print("RUN", variant, *scenario, flush=True)
                # Each process starts all production globals and fake EEPROM fresh.
                result = subprocess.run(
                    [str(executable), *scenario], env=environment, check=False, timeout=15
                )
                if result.returncode:
                    failures += 1

    try:
        if args.build_dir:
            run_in(args.build_dir.resolve())
        else:
            approved_temp = Path(os.environ.get("LOCALAPPDATA", "")) / "Temp/opencode"
            temporary_parent = approved_temp if os.name == "nt" and approved_temp.is_dir() else None
            with tempfile.TemporaryDirectory(
                prefix="smarthatch-uno-failsafe-", dir=temporary_parent
            ) as directory:
                run_in(Path(directory))
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    print(f"RESULT: {cases} scenarios, {failures} failures", flush=True)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
