# Cuttle

A file converter in your Mac’s menu bar. Drop files from Finder, choose an action, and convert. Results are saved beside the originals or in a folder you choose.

Cuttle works offline, with media and office engines included in the app. It supports Apple Silicon and Intel Macs running macOS 15 or later.

<p>
  <img src="docs/screenshots/convert-light.png" alt="Cuttle ready to convert a PNG image to WebP" width="370">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/result-dark.png">
    <img src="docs/screenshots/result-light.png" alt="Conversion complete with Show in Finder and Back actions" width="370">
  </picture>
</p>

## Install

Download the ZIP for your Mac from **Releases → Assets**.

| Mac | Download |
| --- | --- |
| Apple Silicon | `Cuttle-0.1.0-alpha.23-macos-arm64.zip` |
| Intel | `Cuttle-0.1.0-alpha.23-macos-x86_64.zip` |

Unzip it, move `Cuttle.app` to Applications, and launch it. Cuttle appears in the menu bar. These alpha archives are ad hoc signed and have not been notarized by Apple. The release notes describe the checks completed and the remaining compatibility checks.

## Use

- Drag files onto the drop target, or choose **Open Files…** from the menu.
- Choose an action in **Destination**. For a batch, Cuttle offers actions shared by the selected files.
- Convert, then choose **Show in Finder** to reveal the results. **Back** returns to the settings for the current files.
- Drop another file or batch onto the panel to replace the selection, including from the success screen.

Original files are preserved. In Settings, choose where results are saved, position the drop target, enable **Launch at login**, or set the success screen to close automatically after a custom delay. Auto-close is off by default; failed conversions stay open.

## Formats

| Files | Available results |
| --- | --- |
| Images | JPEG, PNG, HEIC, TIFF, GIF, BMP, WebP, JPEG XL, and AVIF when macOS supports encoding it. Compatible images can also be combined into a PDF. |
| PDF | Merge files, split pages, export pages as PNG or JPEG, extract embedded text. |
| Video | MP4, MOV, WebM, and MKV. Audio can also be extracted. |
| Audio | MP3, M4A, WAV, FLAC, and Opus. |
| Office files | PDF, DOCX or ODT for documents, XLSX or ODS for spreadsheets, PPTX or ODP for presentations. |
| Any local files | Create ZIP or TAR.GZ archives, or copy files with a filename prefix. |

Mixed extensions are supported when the files share an action. See the [format table](docs/formats.md) for input extensions and limitations.

## Image size and metadata

- **Quality** defaults to 100% and can be adjusted from 10 to 100% for JPEG, HEIC, WebP, and AVIF. To reduce an existing JPEG, choose **Convert to JPG** and lower its quality. File size depends on the image and output format.
- **Maximum edge** limits the longest side in pixels while preserving proportions. Smaller images keep their size. Leave it empty to retain the original dimensions.
- **Remove metadata** creates the output without copying source metadata, including EXIF and GPS. The original file is preserved.

[Build from source](docs/build.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md)

## Feedback

Found a bug, need a format, or have an idea? Send a message with your Cuttle version, macOS version, input format, and steps to reproduce the issue. [Contact on Telegram](https://t.me/savikov)

## License

Cuttle is released under the [MIT license](LICENSE). Bundled components have their own [licenses and notices](THIRD_PARTY_NOTICES.md).

Developed by [Smokin'SexyDrew](https://t.co/w948AYxyPh).
