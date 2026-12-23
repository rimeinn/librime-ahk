"""Regenerate the embedded Windows x86/x64 callbacks with Python 3 and clang (tested with LLVM 22)."""
# SPDX-License-Identifier: GPL-3.0-or-later

import base64
from pathlib import Path
import struct
import subprocess
import textwrap

TOOLS = Path(__file__).resolve().parent
TARGET = TOOLS.parent / "rime_api.ahk"
ENTRIES = (b".notify", b".logmsg", b".change", b".count", b".pop", b".release")


def compile_code(arch, machine):
    obj = subprocess.check_output([
        "clang", "-target", arch + "-pc-windows-msvc", "-Oz", "-ffreestanding",
        "-fno-stack-protector", "-fno-asynchronous-unwind-tables", "-fno-unwind-tables",
        "-Wall", "-Werror", "-c", str(TOOLS / "callbacks.c"), "-o", "-",
    ])
    # Each named COFF section is one self-contained function starting at offset zero.
    actual, count, optional = struct.unpack_from("<HH12xH", obj)
    if actual != machine or optional:
        raise ValueError("Unexpected COFF header")
    sections = {}
    for name, size, start, relocs in struct.iter_unpack("<8s8xII8xH6x", obj[20:20 + count * 40]):
        name = name.rstrip(b"\0")
        if name in ENTRIES:
            if relocs or not size or start + size > len(obj) or name in sections:
                raise ValueError(f"Invalid or non-relocatable section {name!r}")
            sections[name] = obj[start:start + size]

    code = bytearray()
    offsets = []
    for name in ENTRIES:
        code.extend(bytes(-len(code) % 16))
        offsets.append(f"{name[1:].decode()}: {len(code)}")
        code.extend(sections[name])
    lines = textwrap.wrap(base64.b64encode(code).decode(), 96)
    data = '"\n                . "'.join(lines)
    return '            return {' + ", ".join(offsets) + ',\n                data: "' + data + '"}'


if __name__ == "__main__":
    source = TARGET.read_text(encoding="utf-8")
    before, rest = source.split("        ; BEGIN generated callbacks\n")
    _, after = rest.split("        ; END generated callbacks\n")
    generated = f"""        ; BEGIN generated callbacks
        if A_PtrSize == 8 {{
{compile_code("x86_64", 0x8664)}
        }} else {{
{compile_code("i686", 0x14C)}
        }}
        ; END generated callbacks
"""
    TARGET.write_text(before + generated + after, encoding="utf-8")
