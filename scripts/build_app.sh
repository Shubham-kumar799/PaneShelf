#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_NAME="PaneShelf"
BUILD_CONFIG="release"
DO_INSTALL=false
DO_DMG=false
DO_RUN=false
DO_UNIVERSAL=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --debug      Build debug configuration instead of release
  --universal  Build a universal binary (arm64 + x86_64)
  --install    Install PaneShelf.app into /Applications
  --dmg        Create dist/PaneShelf.dmg with Applications symlink
  --run        Launch the built app after packaging
  -h, --help   Show this help message
EOF
}

for arg in "$@"; do
    case "$arg" in
        --debug)
            BUILD_CONFIG="debug"
            ;;
        --universal)
            DO_UNIVERSAL=true
            ;;
        --install)
            DO_INSTALL=true
            ;;
        --dmg)
            DO_DMG=true
            ;;
        --run)
            DO_RUN=true
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Error: PaneShelf must be built on macOS (Darwin)." >&2
    exit 1
fi

cd "${PROJECT_ROOT}"

if [[ "${DO_UNIVERSAL}" == true ]]; then
    echo "==> Building ${APP_NAME} (${BUILD_CONFIG}, universal arm64 + x86_64)..."
    swift build -c "${BUILD_CONFIG}" --arch arm64 --arch x86_64
    BIN_DIR="$(swift build -c "${BUILD_CONFIG}" --arch arm64 --arch x86_64 --show-bin-path)"
else
    echo "==> Building ${APP_NAME} (${BUILD_CONFIG})..."
    swift build -c "${BUILD_CONFIG}"
    BIN_DIR="$(swift build -c "${BUILD_CONFIG}" --show-bin-path)"
fi
EXECUTABLE="${BIN_DIR}/${APP_NAME}"
if [[ ! -f "${EXECUTABLE}" ]]; then
    echo "Error: built binary not found at ${EXECUTABLE}" >&2
    exit 1
fi

DIST_DIR="${PROJECT_ROOT}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "==> Assembling app bundle at ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${EXECUTABLE}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"
lipo -info "${MACOS_DIR}/${APP_NAME}" || file "${MACOS_DIR}/${APP_NAME}"
cp "${PROJECT_ROOT}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

echo "==> Generating AppIcon.icns..."
swift "${SCRIPT_DIR}/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

echo "==> Ad-hoc code signing ${APP_BUNDLE}..."
codesign --force --deep --sign - "${APP_BUNDLE}"

if [[ "${DO_DMG}" == true ]]; then
    DMG_PATH="${DIST_DIR}/${APP_NAME}.dmg"
    DMG_STAGING="$(mktemp -d)"
    trap 'rm -rf "${DMG_STAGING}"' EXIT

    echo "==> Packaging ${DMG_PATH}..."
    rm -f "${DMG_PATH}"
    cp -R "${APP_BUNDLE}" "${DMG_STAGING}/${APP_NAME}.app"
    ln -s /Applications "${DMG_STAGING}/Applications"

    hdiutil create \
        -volname "${APP_NAME}" \
        -srcfolder "${DMG_STAGING}" \
        -ov \
        -format UDZO \
        "${DMG_PATH}"

    echo "==> Created ${DMG_PATH}"
fi

LAUNCH_TARGET="${APP_BUNDLE}"
if [[ "${DO_INSTALL}" == true ]]; then
    INSTALL_PATH="/Applications/${APP_NAME}.app"
    echo "==> Installing to ${INSTALL_PATH}..."
    pkill -x "${APP_NAME}" >/dev/null 2>&1 || true
    rm -rf "${INSTALL_PATH}"
    cp -R "${APP_BUNDLE}" "${INSTALL_PATH}"
    LAUNCH_TARGET="${INSTALL_PATH}"
    echo "==> Installed ${INSTALL_PATH}"
fi

if [[ "${DO_RUN}" == true ]]; then
    echo "==> Launching ${LAUNCH_TARGET}..."
    open "${LAUNCH_TARGET}"
fi

echo "==> Done!"
