#!/usr/bin/env python3
#
# Tevorix VNC
# Copyright (c) 2026 Tevorix Labs
# SPDX-License-Identifier: GPL-2.0-or-later
#
# See LICENSE for licensing details.
#

"""Copy a Mach-O binary's non-system dylib dependency closure into a macOS app."""
import os
import pathlib
import shutil
import subprocess
import sys

app = pathlib.Path(sys.argv[1]).resolve()
exe = app / "Contents/MacOS/TevorixRemote"
frameworks = app / "Contents/Frameworks"
frameworks.mkdir(parents=True, exist_ok=True)
brew = pathlib.Path(sys.argv[2]).resolve()

def run(*args):
    return subprocess.check_output([str(a) for a in args], text=True)

def dependencies(file):
    for line in run("otool", "-L", file).splitlines()[1:]:
        line = line.strip()
        if " (compatibility version " in line:
            yield line.split(" (compatibility version ", 1)[0]

def rpaths(file):
    lines = run("otool", "-l", file).splitlines()
    for i, line in enumerate(lines):
        if line.strip() == "cmd LC_RPATH":
            for path_line in lines[i+1:i+5]:
                if path_line.strip().startswith("path "):
                    yield path_line.strip()[5:].rsplit(" (offset ", 1)[0]
                    break

def expand(path, origin):
    return path.replace("@loader_path", str(origin.parent)).replace("@executable_path", str(exe.parent))

def resolve(dep, source):
    if dep.startswith("@rpath/"):
        relative = dep[len("@rpath/"):]
        candidates = [pathlib.Path(expand(x, source)) / relative for x in rpaths(source)]
        candidates += [pathlib.Path(expand(x, exe)) / relative for x in rpaths(exe)]
        candidates += [source.parent / relative, brew / "lib" / relative]
    else:
        candidates = [pathlib.Path(expand(dep, source))]
    return next((x for x in candidates if x.is_file()), None)

def system(dep):
    return dep.startswith(("/usr/lib/", "/System/Library/"))

copied = {}
queue = [(exe, exe)]
done = set()
while queue:
    dest, source = queue.pop(0)
    if dest in done:
        continue
    done.add(dest)
    # otool -L includes the dylib's own ID; exclude it.
    own_id = run("otool", "-D", source).splitlines()
    own_id = own_id[1].strip() if len(own_id) > 1 else None
    for dep in list(dependencies(source)):
        if system(dep) or dep == own_id:
            continue
        path = resolve(dep, source)
        if path is None:
            raise SystemExit(f"Cannot resolve dependency {dep} of {source}")
        real = path.resolve()
        if real.name in copied and copied[real.name] != real:
            raise SystemExit(f"Dependency filename collision: {real.name}")
        target = frameworks / real.name
        if real.name not in copied:
            copied[real.name] = real
            shutil.copy2(real, target)
            target.chmod(0o755)
            subprocess.run(["codesign", "--remove-signature", str(target)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            subprocess.check_call(["install_name_tool", "-id", "@rpath/" + real.name, str(target)])
            queue.append((target, real))
        new_dep = ("@executable_path/../Frameworks/" if dest == exe else "@loader_path/") + real.name
        subprocess.check_call(["install_name_tool", "-change", dep, new_dep, str(dest)])

for target in frameworks.iterdir():
    subprocess.check_call(["codesign", "--force", "--sign", "-", str(target)])
print(f"Bundled {len(copied)} non-system libraries")
