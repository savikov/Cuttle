# Release process

The repository contains source code, documentation, and screenshots. Attach application ZIPs and corresponding runtime sources to **Releases → Assets**.

1. Build separate `arm64` and `x86_64` packages using the [build instructions](build.md). Match the application build number to the release tag.
2. Run conversion, Finder reveal, damaged-file, and repeat-drop checks. Review CodeQL in GitHub Actions and current engine advisories.
3. For notarized distribution, sign nested code and the outer application with **Developer ID Application**. Verify that the office engine starts after signing. [Apple’s signing guidance](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/)
4. Submit each application archive using `notarytool`, wait for **Accepted**, staple the ticket to `Cuttle.app`, and create the final ZIP. Verify the extracted copy with code signing tools and Gatekeeper. [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
5. Generate SHA-256 checksums from the final assets. Enable private vulnerability reporting in repository settings.
6. Create the prerelease `v0.1.0-alpha.23`. Attach both architecture ZIPs, `Cuttle-0.1.0-alpha.23-runtime-sources.zip`, and `SHA256SUMS.txt`.

Ad hoc signed alpha builds must be identified as unnotarized in the release notes. Keep the compatibility checks and security findings with the release. Regenerate checksums after signing or repackaging.

Use the exact versions and license terms in [third-party notices](../THIRD_PARTY_NOTICES.md).
