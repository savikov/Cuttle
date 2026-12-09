#!/bin/bash
set -euo pipefail

scripts=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1/downloads" "$1/source"
runtime=$(cd "$1" && pwd)
arch=${2:-universal}
case "$arch" in arm64|x86_64|universal) ;; *) printf 'Unsupported architecture: %s\n' "$arch" >&2; exit 1 ;; esac
cd "$runtime/downloads"

while IFS=$'\t' read -r checksum archive url; do
  case "$arch:$archive" in arm64:*_x86-64.dmg|x86_64:*_aarch64.dmg) continue ;; esac
  if [[ ! -f "$archive" ]]; then
    curl -fL --connect-timeout 20 --retry 2 -C - "$url" -o "$archive.part"
    printf '%s  %s\n' "$checksum" "$archive.part" | shasum -a 256 -c -
    mv "$archive.part" "$archive"
  fi
  printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 -c -
done < "$scripts/runtime-sources.tsv"

jxl="$runtime/source/libjxl"
if [[ ! -d "$jxl" ]]; then
  git clone --depth 1 --branch v0.13.0 https://github.com/libjxl/libjxl.git "$jxl"
fi
[[ "$(git -C "$jxl" rev-parse HEAD)" == 5a7da83447212fe4900fc29ce97430b881caa67e ]]
git -C "$jxl" submodule update --init --depth 1 third_party/brotli third_party/highway third_party/skcms
git -C "$jxl" diff --quiet HEAD
git -C "$jxl" submodule foreach --quiet 'git diff --quiet HEAD'
