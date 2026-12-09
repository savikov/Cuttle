# Third-party notices

Cuttle’s source code is released under the MIT license. Bundled engines have their own license terms. Media notices are included in `Contents/Resources/RuntimeLicenses`. LibreOffice includes The Document Foundation’s original notices.

Packaging verifies official LibreOffice disk-image signatures before removing editor integrations, Spotlight and Quick Look extensions, file associations, and unused help resources. The packaged engine is signed within Cuttle.

| Component | Version | Sources and licenses |
| --- | --- | --- |
| FFmpeg CLI | 9.1 | [Source](https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz), [LGPL terms](https://ffmpeg.org/legal.html). Built without GPL and nonfree components. |
| Opus | 1.6.1 | [Source and license](https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz) |
| libvpx | 1.17.0 | [Source and license](https://github.com/webmproject/libvpx/tree/v1.17.0) |
| libwebp | 1.6.0 | [Source and license](https://github.com/webmproject/libwebp/tree/v1.6.0) |
| LAME | 3.100 | [Source and license](https://distfiles.macports.org/lame/lame-3.100.tar.gz) |
| libjxl | 0.13.0 | [Source and license](https://github.com/libjxl/libjxl/tree/5a7da83447212fe4900fc29ce97430b881caa67e) |
| Brotli | db24a98aed38a16de78cc05ca15cdd8dc2a0d92d | [Source and license](https://github.com/google/brotli/tree/db24a98aed38a16de78cc05ca15cdd8dc2a0d92d) |
| Highway | 457c891775a7397bdb0376bb1031e6e027af1c48 | [Source and license](https://github.com/google/highway/tree/457c891775a7397bdb0376bb1031e6e027af1c48) |
| skcms | 96d9171c94b937a1b5f0293de7309ac16311b722 | [Source and license](https://github.com/google/skcms/tree/96d9171c94b937a1b5f0293de7309ac16311b722) |
| LibreOffice | 26.8.3 | [Official sources](https://download.documentfoundation.org/libreoffice/src/26.8.3/), [Licenses](https://www.libreoffice.org/about-us/licenses/) |
| BorderBeamKit | a1b5bde2fb00fcecc4143f0f1d516f3bb5e5759a | [Source and MIT license](https://github.com/Jakubantalik/Libraries.dev/tree/a1b5bde2fb00fcecc4143f0f1d516f3bb5e5759a/packages/border-beam) |
| DistortionWavesKit | a1b5bde2fb00fcecc4143f0f1d516f3bb5e5759a | [Source and MIT license](https://github.com/Jakubantalik/Libraries.dev/tree/a1b5bde2fb00fcecc4143f0f1d516f3bb5e5759a/packages/distortion-waves) |

Exact archives and SHA-256 checksums are recorded in `Scripts/runtime-sources.tsv`, with commit pins in `Scripts/runtime-commits.tsv`. Media build options are in `Scripts/build-media-runtime.sh`. The runtime-source archive attached to the release includes these sources, build scripts, and license texts.

## BorderBeamKit

The original SwiftUI border effect is included under MIT. Source is pinned to Libraries.dev commit `a1b5bde2fb00fcecc4143f0f1d516f3bb5e5759a`; the package license is included in `Vendor/BorderBeamKit/LICENSE`.

## DistortionWavesKit

MIT License

Copyright (c) 2026 Jakub Antalik

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
