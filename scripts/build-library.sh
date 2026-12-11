#!/usr/bin/env bash
# Xcode build phase "Build library": builds library-build and writes library.bin into the app's resources
# (doc 08, 9). Fails the build when the library has a hard issue.
set -euo pipefail

: "${SRCROOT:?run from Xcode or set SRCROOT}"
: "${BUILT_PRODUCTS_DIR:?run from Xcode or set BUILT_PRODUCTS_DIR}"
: "${UNLOCALIZED_RESOURCES_FOLDER_PATH:?run from Xcode or set UNLOCALIZED_RESOURCES_FOLDER_PATH}"

# Xcode's build settings (architectures, SDK, deployment target) are meant for the app, not for this host tool.
TOOL_ENV=(env -u ARCHS -u SDKROOT -u MACOSX_DEPLOYMENT_TARGET -u SWIFT_VERSION -u CC -u CXX -u LD)

"${TOOL_ENV[@]}" swift build -c release --package-path "$SRCROOT/Tools" --product library-build
BIN_DIR="$("${TOOL_ENV[@]}" swift build -c release --package-path "$SRCROOT/Tools" --show-bin-path)"

"$BIN_DIR/library-build" "$SRCROOT" "$BUILT_PRODUCTS_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/library.bin"
