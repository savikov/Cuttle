#!/bin/bash
# Build relocatable macOS helpers from the verified archives in the runtime cache.
set -euo pipefail

runtime=$(cd "$1" && pwd)
arch=$2
case "$arch" in
  arm64) host=aarch64-apple-darwin; vpx_target=arm64-darwin24-gcc ;;
  x86_64) host=x86_64-apple-darwin; vpx_target=x86_64-darwin24-gcc ;;
  *) printf 'Unsupported architecture: %s\n' "$arch" >&2; exit 1 ;;
esac
jobs=${CUTTLE_BUILD_JOBS:-6}
sdk=$(xcrun --sdk macosx --show-sdk-path)
root="$runtime/media-$arch"
prefix="$root/install"
mkdir -p "$prefix"
export MACOSX_DEPLOYMENT_TARGET=15.0
export CC=/usr/bin/clang CXX=/usr/bin/clang++ AR=/usr/bin/ar RANLIB=/usr/bin/ranlib
flags="-arch $arch -isysroot $sdk -mmacosx-version-min=15.0"
export CFLAGS="$flags -O2" CXXFLAGS="$flags -O2" LDFLAGS="$flags"
export PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" PKG_CONFIG_PATH=""
unset CPATH LIBRARY_PATH SDKROOT

source_dir() {
  if [[ ! -d "$root/$1" ]]; then tar -xf "$runtime/downloads/$2" -C "$root"; fi
  cd "$root/$1"
}

if [[ ! -s "$prefix/lib/libopus.a" ]]; then
  source_dir opus-1.6.1 opus-1.6.1.tar.gz
  ./configure --host="$host" --prefix="$prefix" --disable-shared --enable-static --disable-extra-programs --disable-doc
  make -j"$jobs" && make install
fi
if [[ ! -s "$prefix/lib/libwebp.a" ]]; then
  source_dir libwebp-1.6.0 libwebp-1.6.0.tar.gz
  ./configure --host="$host" --prefix="$prefix" --disable-shared --enable-static \
    --disable-gl --disable-sdl --disable-png --disable-jpeg --disable-tiff --disable-gif
  make -j"$jobs" && make install
fi
if [[ ! -s "$prefix/lib/libmp3lame.a" ]]; then
  source_dir lame-3.100 lame-3.100.tar.gz
  cp "$root/libwebp-1.6.0/config.guess" "$root/libwebp-1.6.0/config.sub" .
  ./configure --host="$host" --prefix="$prefix" --disable-shared --enable-static --disable-frontend --disable-decoder --disable-gtktest
  make -j"$jobs" && make install
fi
if [[ "$(pkg-config --modversion vpx 2>/dev/null || true)" != 1.17.0 ]]; then
  source_dir libvpx-1.17.0 libvpx-1.17.0.tar.gz
  ./configure --target="$vpx_target" --prefix="$prefix" --disable-examples --disable-vp8-decoder --disable-vp9-decoder \
    --disable-tools --disable-unit-tests --disable-docs --extra-cflags="$flags"
  make -j"$jobs" && make install
fi

if [[ ! -s "$prefix/lib/libjxl.a" ]]; then
  cmake -S "$runtime/source/libjxl" -B "$root/jxl-build" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DCMAKE_INSTALL_PREFIX="$prefix" \
    -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DJPEGXL_ENABLE_TOOLS=OFF -DJPEGXL_ENABLE_DEVTOOLS=OFF \
    -DJPEGXL_ENABLE_DOXYGEN=OFF -DJPEGXL_ENABLE_MANPAGES=OFF -DJPEGXL_ENABLE_BENCHMARK=OFF \
    -DJPEGXL_ENABLE_EXAMPLES=OFF -DJPEGXL_ENABLE_JNI=OFF -DJPEGXL_ENABLE_SJPEG=OFF -DJPEGXL_ENABLE_OPENEXR=OFF \
    -DJPEGXL_ENABLE_TCMALLOC=OFF -DJPEGXL_ENABLE_SKCMS=ON -DJPEGXL_BUNDLE_LIBPNG=OFF -DJPEGXL_ENABLE_TRANSCODE_JPEG=OFF
  cmake --build "$root/jxl-build" -j "$jobs"
  cmake --install "$root/jxl-build"
fi

source_dir ffmpeg-9.1 ffmpeg-9.1.tar.xz
# Keep the decoders for streams found in the supported containers. Limit inputs and outputs to Cuttle's actions.
demuxers=mov,matroska,avi,asf,flv,mpegps,mpegts,mp3,wav,flac,aac,ogg,aiff,caf,ac3,amr,image_webp_pipe,image_qoi_pipe,image2,ico,image_psd_pipe,image_png_pipe
muxers=mov,mp4,ipod,webm,matroska,mp3,wav,flac,opus,webp,image2,null
encoders=h264_videotoolbox,aac,libvpx_vp9,libopus,libmp3lame,pcm_s16le,flac,libwebp,libjxl,png,wrapped_avframe
./configure --prefix="$prefix" --arch="$arch" --target-os=darwin --enable-cross-compile --sysroot="$sdk" \
  --cc="$CC" --cxx="$CXX" --extra-cflags="$flags -I$prefix/include" --extra-ldflags="$flags -L$prefix/lib" \
  --pkg-config-flags=--static --disable-autodetect --disable-network --disable-doc --disable-debug \
  --disable-ffplay --disable-ffprobe --enable-zlib --disable-gpl --disable-nonfree --enable-static --disable-shared \
  --disable-protocols --enable-protocol=file,pipe --disable-demuxers --enable-demuxer="$demuxers" \
  --disable-muxers --enable-muxer="$muxers" --disable-encoders --enable-encoder="$encoders" \
  --disable-indevs --enable-indev=lavfi --disable-outdevs \
  --enable-libopus --enable-libvpx --enable-libwebp --enable-libmp3lame --enable-libjxl \
  --disable-decoder=libjxl,libjxl_anim,libvpx_vp8,libvpx_vp9 --extra-libs=-lc++ --enable-videotoolbox --enable-audiotoolbox
for kind in demuxer muxer encoder; do
  case "$kind" in demuxer) components=$demuxers ;; muxer) components=$muxers ;; encoder) components=$encoders ;; esac
  for component in ${components//,/ }; do
    symbol=$(printf 'CONFIG_%s_%s' "$component" "$kind" | tr '[:lower:]' '[:upper:]')
    if ! grep -Fxq "#define $symbol 1" config_components.h; then
      printf 'FFmpeg did not enable %s %s.\n' "$kind" "$component" >&2
      exit 1
    fi
  done
done
make -j"$jobs" ffmpeg
mkdir -p "$runtime/helpers/$arch"
cp ffmpeg "$runtime/helpers/$arch/ffmpeg"
strip -x "$runtime/helpers/$arch/ffmpeg"
if otool -L "$runtime/helpers/$arch/ffmpeg" | tail -n +2 | grep -Ev '^([[:space:]]+(/System/Library/|/usr/lib/)|[[:space:]]*$)'; then
  printf 'FFmpeg unexpectedly requires a non-system dynamic library.\n' >&2
  exit 1
fi
