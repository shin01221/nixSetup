#!/usr/bin/env python3
"""Repack the pinned zh-tts release with local patches from plugin/."""

import sys
import zipfile
from pathlib import Path


def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit("usage: apply_patch.py SRC_ZIP OUT_ZIP OVERLAY_DIR")

    src_zip, out_zip, overlay_dir = map(Path, sys.argv[1:])
    replacements = {
        str(path.relative_to(overlay_dir)): path
        for path in overlay_dir.rglob("*")
        if path.is_file()
    }

    with zipfile.ZipFile(src_zip) as src, zipfile.ZipFile(
        out_zip, "w", zipfile.ZIP_DEFLATED
    ) as dst:
        seen = set()
        for info in src.infolist():
            seen.add(info.filename)
            data = (
                replacements[info.filename].read_bytes()
                if info.filename in replacements
                else src.read(info)
            )
            fixed = zipfile.ZipInfo(info.filename, date_time=(1980, 1, 1, 0, 0, 0))
            fixed.compress_type = zipfile.ZIP_DEFLATED
            fixed.external_attr = info.external_attr
            fixed.internal_attr = info.internal_attr
            fixed.create_system = info.create_system
            dst.writestr(fixed, data)

        for name in sorted(set(replacements) - seen):
            fixed = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            fixed.compress_type = zipfile.ZIP_DEFLATED
            fixed.create_system = 3
            fixed.external_attr = 0o644 << 16
            dst.writestr(fixed, replacements[name].read_bytes())


if __name__ == "__main__":
    main()
