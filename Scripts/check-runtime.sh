#!/bin/bash
set -euo pipefail

app=$(cd "$1" && pwd)
helpers="$app/Contents/Helpers"
read -r -a arches <<< "$(lipo -archs "$app/Contents/MacOS/Cuttle")"
media_arches=" $(lipo -archs "$helpers/ffmpeg") "
for arch in "${arches[@]}"; do
  case "$arch" in arm64|x86_64) ;; *) printf 'Unsupported app architecture: %s\n' "$arch" >&2; exit 1 ;; esac
  case "$media_arches" in
    *" $arch "*) ;;
    *) printf 'FFmpeg is missing %s.\n' "$arch" >&2; exit 1 ;;
  esac
  [[ "$(lipo -archs "$helpers/OfficeEngine-$arch.app/Contents/MacOS/soffice")" == "$arch" ]]
done
if otool -arch all -L "$helpers/ffmpeg" | awk '/^[[:space:]]/ && $1 !~ /^\/(System\/Library\/|usr\/lib\/)/ { print; invalid=1 } END { exit !invalid }'; then
  printf 'FFmpeg unexpectedly links outside the system libraries.\n' >&2
  exit 1
fi
python3 - "$app" <<'PY'
from pathlib import Path
import sys

app = Path(sys.argv[1]).resolve()
for path in app.rglob("*"):
    if path.suffix in {".appex", ".mdimporter", ".qlgenerator"}:
        sys.exit(f"Unexpected system extension in Cuttle.app: {path}")
    if path.is_symlink() and app not in path.resolve(strict=True).parents:
        sys.exit(f"Bundle link points outside Cuttle.app: {path}")
PY
codesign --verify --deep --strict --all-architectures "$app"
