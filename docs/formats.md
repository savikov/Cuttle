# Formats

Available actions depend on the selected files. For a mixed batch, Cuttle offers actions shared by all accepted files.

| Files | Input extensions | Available results |
| --- | --- | --- |
| Images | JPG, JPEG, PNG, HEIC, HEIF, HEICS, AVIF, GIF, TIF, TIFF, BMP, WebP, JP2, JXL, ICO, ICNS, PSD, TGA, DNG, QOI | JPEG, PNG, HEIC, AVIF, TIFF, GIF, BMP, WebP, JPEG XL, PDF |
| PDF | PDF | Merged PDF, one PDF per page, PNG or JPEG pages, embedded text as TXT |
| Video | MP4, MOV, M4V, 3GP, MKV, WebM, AVI, WMV, FLV, MPG, MPEG, MTS, M2TS, TS | MP4, MOV, WebM, MKV. Audio can be extracted to any audio output below. |
| Audio | M4A, WMA, MP3, MP2, WAV, FLAC, AAC, OGG, OGA, Opus, AIFF, AIF, CAF, AC3, AMR | MP3, M4A, WAV, FLAC, Opus |
| Documents | DOC, DOCX, RTF, ODT | PDF, DOCX, ODT |
| Spreadsheets | XLS, XLSX, ODS | PDF, XLSX, ODS |
| Presentations | PPT, PPTX, ODP | PDF, PPTX, ODP |
| Any local files | Any extension | ZIP, TAR.GZ, or copies with a filename prefix |

- **Images.** Some inputs, including JPEG XL and DNG, depend on system decoders. AVIF output requires an ImageIO encoder. Each output contains one still image. Creating a PDF requires all selected images to be readable by ImageIO. [Image size and metadata](../README.md#image-size-and-metadata)
- **PDF.** Select multiple PDFs to merge them. **Extract PDF Text** reads embedded text. Scanned pages require OCR in another tool.
- **Video and audio.** Conversion depends on the codecs inside the container. Video conversion uses the first video track and up to one audio track. Audio export uses the first audio track.
- **Office files.** Batch conversion requires files from the same family. Complex document layouts may change.
- **Archives.** Cuttle creates archives from selected files. Archive extraction is outside the current feature set.

Engines validate content during conversion. Protected, damaged, or unsupported files can fail. Results from files already processed are retained.
