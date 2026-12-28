"""Make a host compiler visible to PlatformIO's native environment on Windows.

PlatformIO's `native` platform uses the machine's built-in toolchain. On a
Windows box without MinGW on PATH the build fails with "'gcc' is not recognized"
even though PlatformIO ships `toolchain-gccmingw32` in its package directory.
This pre-script prepends that package's bin directory when no host gcc exists.
On Linux/macOS, or on a machine with gcc on PATH, it does nothing.
"""

import os
import shutil

Import("env")

if shutil.which("gcc") is None and shutil.which("g++") is None:
    candidates = []
    core_dir = os.environ.get("PLATFORMIO_CORE_DIR")
    if core_dir:
        candidates.append(
            os.path.join(core_dir, "packages", "toolchain-gccmingw32", "bin")
        )
    candidates.append(
        os.path.join(
            os.path.expanduser("~"),
            ".platformio",
            "packages",
            "toolchain-gccmingw32",
            "bin",
        )
    )
    candidates.append(
        os.path.join(
            os.environ.get("USERPROFILE", ""),
            ".platformio",
            "packages",
            "toolchain-gccmingw32",
            "bin",
        )
    )

    for toolchain_bin in candidates:
        if os.path.isfile(os.path.join(toolchain_bin, "gcc.exe")):
            os.environ["PATH"] = toolchain_bin + os.pathsep + os.environ.get("PATH", "")
            env.PrependENVPath("PATH", toolchain_bin)
            print("native: using PlatformIO MinGW toolchain at %s" % toolchain_bin)
            break
    else:
        print("native: no host gcc found; install MinGW-w64 or put gcc on PATH")
