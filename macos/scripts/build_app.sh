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
SIGN_IDENTITY=""
FORCE_ADHOC=false
APP_VERSION=""
APP_BUILD=""

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --debug            Build debug configuration instead of release
  --universal        Build a universal binary (arm64 + x86_64)
  --version <ver>    Stamp CFBundleShortVersionString (e.g. 1.0.0)
  --build <num>      Stamp CFBundleVersion (e.g. 42)
  --sign <identity>  Sign with a specific codesigning identity (name or SHA-1)
  --adhoc            Force ad-hoc signing (-)
  --install          Install PaneShelf.app into /Applications
  --dmg              Create dist/PaneShelf.dmg with Applications symlink
  --run              Launch the built app after packaging
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --debug)
            BUILD_CONFIG="debug"
            shift
            ;;
        --universal)
            DO_UNIVERSAL=true
            shift
            ;;
        --version)
            if [[ $# -lt 2 ]]; then
                echo "Error: --version requires a version string." >&2
                exit 1
            fi
            APP_VERSION="$2"
            shift 2
            ;;
        --build)
            if [[ $# -lt 2 ]]; then
                echo "Error: --build requires a build number." >&2
                exit 1
            fi
            APP_BUILD="$2"
            shift 2
            ;;
        --sign)
            if [[ $# -lt 2 ]]; then
                echo "Error: --sign requires a signing identity argument." >&2
                exit 1
            fi
            SIGN_IDENTITY="$2"
            shift 2
            ;;
        --adhoc)
            FORCE_ADHOC=true
            shift
            ;;
        --install)
            DO_INSTALL=true
            shift
            ;;
        --dmg)
            DO_DMG=true
            shift
            ;;
        --run)
            DO_RUN=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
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
if [[ -n "${APP_VERSION}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${APP_VERSION}" "${CONTENTS_DIR}/Info.plist"
fi
if [[ -n "${APP_BUILD}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${APP_BUILD}" "${CONTENTS_DIR}/Info.plist"
fi

# Bundle Sparkle.framework and add Frameworks rpath
SPARKLE_SRC=""
if [[ -d "${BIN_DIR}/Sparkle.framework" ]]; then
    SPARKLE_SRC="${BIN_DIR}/Sparkle.framework"
else
    SPARKLE_SRC="$(find "${PROJECT_ROOT}/.build/artifacts" -type d -path "*macos*/Sparkle.framework" 2>/dev/null | head -n 1 || true)"
fi
if [[ -n "${SPARKLE_SRC}" && -d "${SPARKLE_SRC}" ]]; then
    echo "==> Embedding Sparkle.framework from ${SPARKLE_SRC}..."
    mkdir -p "${CONTENTS_DIR}/Frameworks"
    ditto "${SPARKLE_SRC}" "${CONTENTS_DIR}/Frameworks/Sparkle.framework"
    install_name_tool -add_rpath "@executable_path/../Frameworks" "${MACOS_DIR}/${APP_NAME}" 2>/dev/null || true
else
    echo "Warning: Sparkle.framework not found in build outputs; skipping embed." >&2
fi

echo "==> Generating AppIcon.icns..."
swift "${SCRIPT_DIR}/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

RESOLVED_IDENTITY="-"
if [[ "${FORCE_ADHOC}" == true ]]; then
    RESOLVED_IDENTITY="-"
elif [[ -n "${SIGN_IDENTITY}" ]]; then
    RESOLVED_IDENTITY="${SIGN_IDENTITY}"
elif [[ -z "${CI:-}" ]] && command -v security >/dev/null 2>&1; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    DETECTED="$(printf '%s\n' "${IDENTITIES}" | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1 || true)"
    if [[ -z "${DETECTED}" ]]; then
        DETECTED="$(printf '%s\n' "${IDENTITIES}" | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n 1 || true)"
    fi
    if [[ -n "${DETECTED}" ]]; then
        RESOLVED_IDENTITY="${DETECTED}"
    fi
fi

if [[ "${RESOLVED_IDENTITY}" == "-" ]]; then
    echo "==> Ad-hoc code signing ${APP_BUNDLE}..."
else
    echo "==> Code signing ${APP_BUNDLE} with '${RESOLVED_IDENTITY}'..."
fi
codesign --force --deep --sign "${RESOLVED_IDENTITY}" "${APP_BUNDLE}"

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
    xattr -cr "${INSTALL_PATH}" >/dev/null 2>&1 || true
    LAUNCH_TARGET="${INSTALL_PATH}"
    echo "==> Installed ${INSTALL_PATH}"
fi

if [[ "${DO_RUN}" == true ]]; then
    echo "==> Launching ${LAUNCH_TARGET}..."
    open "${LAUNCH_TARGET}"
fi

echo "==> Done!"
