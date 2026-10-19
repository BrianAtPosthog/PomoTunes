#!/bin/zsh
# Assembles the downloadable part of the music library (every non-bundled track) into
# dist/library-release/ as flat files, then (if `gh` is signed in) publishes them as the
# GitHub release `library-v1` that the apps download from. Re-run after changing the catalog.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=dist/library-release
rm -rf "$OUT"; mkdir -p "$OUT"
python3 - "$OUT" <<'PY'
import json, shutil, sys, pathlib
out = pathlib.Path(sys.argv[1])
for t in json.load(open("music-sources/library.json")):
    if not t["starter"]:
        shutil.copy(pathlib.Path("music-sources", t["genre"], t["file"]), out / t["file"])
print(f"{len(list(out.glob('*.m4a')))} files, {sum(p.stat().st_size for p in out.glob('*.m4a'))/1e6:.0f} MB")
PY
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh release view library-v1 >/dev/null 2>&1 || gh release create library-v1 --title "Music library v1" --notes "Downloadable tracks for the built-in music library. See CREDITS.md for performers and licenses."
  gh release upload library-v1 "$OUT"/*.m4a --clobber
  echo "Uploaded to release library-v1."
else
  echo "gh is not signed in. Run 'gh auth login', then re-run this script to upload."
fi
