# Build Cuttle

Use Xcode with the macOS 26 SDK or later, including its Metal Toolchain. Install the component in Xcode → Settings → Components or run `xcodebuild -downloadComponent MetalToolchain`.

Building the media engine also requires CMake and pkg-config. Intel builds require NASM. XcodeGen is needed when changing `project.yml` or the project’s file list.

The original DistortionWavesKit and BorderBeamKit packages are included in `Vendor`. Their revisions and MIT licenses are recorded in [third-party notices](../THIRD_PARTY_NOTICES.md). Xcode compiles their Metal resources into the app.

## App with bundled engines

Run these commands from the repository root. Set `arch=x86_64` for Intel or `arch=arm64` for Apple Silicon.

```bash
arch=$(uname -m)
bash Scripts/fetch-runtime-sources.sh build/runtime "$arch"
bash Scripts/build-media-runtime.sh build/runtime "$arch"
xcodebuild -project Converter.xcodeproj -scheme Converter -configuration Release \
  -derivedDataPath "build/$arch" ONLY_ACTIVE_ARCH=NO ARCHS="$arch" build
app="build/$arch/Build/Products/Release/Cuttle.app"
bash Scripts/package-runtime.sh build/runtime "$app"
bash Scripts/check-runtime.sh "$app"
```

Preparation downloads the engines. At runtime, they are loaded from inside `Cuttle.app`. The packaging script applies an ad hoc signature for testing. See the [release process](releasing.md) for distribution signing.

## Tests

```bash
mkdir -p build
swiftc -swift-version 6 Core/*.swift Engines/*.swift Tests/ConversionTests.swift -o build/conversion-tests
build/conversion-tests
```

To test packaged engines, place the test executable in a separate test `.app`, give it the release app’s `Contents/Helpers`, and run it with `--require-bundled-runtime`. Keep the test app separate from the user’s app.
