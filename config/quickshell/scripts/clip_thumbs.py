#!/usr/bin/env python3
import json
import os
import re
import shutil
import subprocess
import sys

BASE_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/qs-runtime-{os.getuid()}"
THUMB_DIR = os.path.join(BASE_DIR, "qs-clip-thumbs")
IMG_RE = re.compile(r"\[\[\s*binary data.*\b(png|jpg|jpeg|webp|bmp|gif)\b", re.IGNORECASE)


def clear_thumbs():
    shutil.rmtree(THUMB_DIR, ignore_errors=True)
    print("{}")


def sync_thumbs():
    os.makedirs(THUMB_DIR, exist_ok=True)
    if "--stdin" in sys.argv[1:] and not sys.stdin.isatty():
        raw = sys.stdin.read()
    else:
        raw = ""
    if not raw.strip():
        res = subprocess.run(["cliphist", "list"], capture_output=True, text=True, timeout=5)
        if res.returncode != 0:
            print("{}")
            return
        raw = res.stdout

    thumb_map = {}
    keep_files = set()
    count = 0

    for line in raw.splitlines():
        if "\t" not in line:
            continue
        clip_id, preview = line.split("\t", 1)
        clip_id = clip_id.strip()
        if not clip_id.isdigit():
            continue
        m = IMG_RE.search(preview)
        if not m:
            continue
        ext = m.group(1).lower()
        filename = f"{clip_id}.{ext}"
        path = os.path.join(THUMB_DIR, filename)
        keep_files.add(filename)

        if not os.path.exists(path) or os.path.getsize(path) == 0:
            try:
                dec = subprocess.run(
                    ["cliphist", "decode", clip_id],
                    capture_output=True,
                    timeout=5,
                )
                if dec.returncode == 0 and dec.stdout:
                    with open(path, "wb") as f:
                        f.write(dec.stdout)
                else:
                    continue
            except Exception:
                continue

        thumb_map[clip_id] = path
        count += 1
        if count >= 15:
            break

    try:
        for fname in os.listdir(THUMB_DIR):
            if fname not in keep_files:
                os.remove(os.path.join(THUMB_DIR, fname))
    except Exception:
        pass

    print(json.dumps(thumb_map))


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else "--sync"
    if arg == "--clear":
        clear_thumbs()
    else:
        sync_thumbs()


if __name__ == "__main__":
    main()
