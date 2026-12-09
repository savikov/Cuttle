#!/bin/bash
# Add the checked engines to a fresh Xcode build, then sign the outer app.
set -euo pipefail

runtime=$(cd "$1" && pwd)
app=$(cd "$2" && pwd)
scripts=$(cd "$(dirname "$0")" && pwd)
helpers="$app/Contents/Helpers"
resources="$app/Contents/Resources"
read -r -a arches <<< "$(lipo -archs "$app/Contents/MacOS/Cuttle")"
source_arch=${arches[0]}
[[ ! -e "$helpers" ]]
mkdir "$helpers" "$resources/RuntimeLicenses"

for arch in "${arches[@]}"; do
  case "$arch" in
    arm64) suffix=aarch64 ;;
    x86_64) suffix=x86-64 ;;
    *) printf 'Unsupported app architecture: %s\n' "$arch" >&2; exit 1 ;;
  esac
  archive="LibreOffice_26.8.3_MacOS_$suffix.dmg"
  (cd "$runtime/downloads" && awk -F '\t' -v archive="$archive" '$2 == archive {print $1 "  " $2}' \
      "$scripts/runtime-sources.tsv" | shasum -a 256 -c -)
  mount=$(mktemp -d)
  hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$runtime/downloads/$archive"
  trap 'hdiutil detach "$mount"; rmdir "$mount"' EXIT
  office="$helpers/OfficeEngine-$arch.app"
  ditto "$mount/LibreOffice.app" "$office"
  codesign --verify --deep --strict --all-architectures "$office"
  codesign -v -R='anchor apple generic and certificate leaf[subject.OU] = "7P5S3ZLCN7"' "$office"

  # The headless engine should not register file associations or OS extensions.
  rm -rf "$office/Contents/Library/Spotlight" "$office/Contents/PlugIns/QuickLookPreview.appex" \
    "$office/Contents/PlugIns/QuickLookThumbnail.appex" "$office/Contents/Resources/help"
  config="$office/Contents/Resources/config"
  rm -f "$config"/images_{breeze,elementary,helpimg,karasa_jaga,sifr}*.zip
  info="$office/Contents/Info.plist"
  for key in CFBundleDocumentTypes CFBundleURLTypes UTExportedTypeDeclarations UTImportedTypeDeclarations; do
    plutil -remove "$key" "$info"
  done
  plutil -replace CFBundleIdentifier -string "dev.dropconvert.app.office.${arch//_/-}" "$info"
  plutil -insert LSUIElement -bool YES "$info"
  codesign --force --sign - --timestamp=none "$office"
  hdiutil detach "$mount"
  rmdir "$mount"
  trap - EXIT
done

if [[ "${#arches[@]}" == 1 ]]; then
  cp "$runtime/helpers/$source_arch/ffmpeg" "$helpers/ffmpeg"
else
  lipo -create "$runtime/helpers/arm64/ffmpeg" "$runtime/helpers/x86_64/ffmpeg" -output "$helpers/ffmpeg"
fi
codesign --force --sign - --timestamp=none "$helpers/ffmpeg"
cp "$scripts"/runtime-{sources.tsv,commits.tsv,dependencies.cdx.json} "$resources/"
cp "$runtime/media-$source_arch/ffmpeg-9.1/COPYING.LGPLv2.1" "$resources/RuntimeLicenses/FFmpeg.txt"
cp "$runtime/media-$source_arch/opus-1.6.1/COPYING" "$resources/RuntimeLicenses/Opus.txt"
cp "$runtime/media-$source_arch/lame-3.100/COPYING" "$resources/RuntimeLicenses/LAME.txt"
cp "$runtime/media-$source_arch/libvpx-1.17.0/LICENSE" "$resources/RuntimeLicenses/libvpx.txt"
cp "$runtime/media-$source_arch/libvpx-1.17.0/PATENTS" "$resources/RuntimeLicenses/libvpx-Patents.txt"
cp "$runtime/media-$source_arch/libwebp-1.6.0/COPYING" "$resources/RuntimeLicenses/libwebp.txt"
cp "$runtime/media-$source_arch/libwebp-1.6.0/PATENTS" "$resources/RuntimeLicenses/libwebp-Patents.txt"
jxl="$runtime/source/libjxl"
cp "$jxl/LICENSE" "$resources/RuntimeLicenses/JPEGXL.txt"
cp "$jxl/PATENTS" "$resources/RuntimeLicenses/JPEGXL-Patents.txt"
cp "$jxl/third_party/brotli/LICENSE" "$resources/RuntimeLicenses/Brotli.txt"
cp "$jxl/third_party/highway/LICENSE" "$resources/RuntimeLicenses/Highway.txt"
cp "$jxl/third_party/skcms/LICENSE" "$resources/RuntimeLicenses/skcms.txt"
codesign --force --sign - --options runtime --timestamp=none "$app"
bash "$scripts/check-runtime.sh" "$app"
