# Engine isolation

Cuttle processes files locally. FFmpeg and LibreOffice work with input copies in a temporary job directory. Their sandbox profile blocks network access and limits writes to that directory. Engines can read their own files and required system resources. LibreOffice uses a temporary profile with macros disabled and a local Unix socket inside the job directory.

The launcher uses `sandbox-exec`. Conversion stops if isolation cannot start. This API is deprecated and requires verification on each supported macOS version. ImageIO and PDFKit run inside the Cuttle process.

## Checks

- `bash Scripts/check-runtime.sh /path/to/Cuttle.app` verifies architectures, signatures, FFmpeg links, and bundle symlinks. Check the build and a copy extracted from its ZIP.
- `python3 Scripts/check-runtime-advisories.py` queries OSV by pinned source commit. The inventory is in `Scripts/runtime-dependencies.cdx.json`. Also review upstream [FFmpeg](https://ffmpeg.org/security.html) and [LibreOffice](https://www.libreoffice.org/security/) advisories.
- GitHub Actions includes [CodeQL for Swift](https://github.com/github/codeql-action). Results are available after the workflow runs.
- OSV has reported OSV-2022-608 and OSV-2022-725 against the pinned libjxl revision. Those reports require review. The bundled FFmpeg enables libjxl encoding only, while JPEG XL input uses the system decoder. [OSS-Fuzz indexing discussion](https://github.com/google/oss-fuzz-vulns/issues/51)

Developer ID signing, notarization, and Gatekeeper verification are part of the [notarized release process](releasing.md). Ad hoc alpha archives have a different distribution status, stated in their release notes.
