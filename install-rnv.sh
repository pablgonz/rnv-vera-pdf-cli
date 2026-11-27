#!/bin/bash
set -e

show_help() {
    echo "Usage: install-rnv.sh --unattended | --install-dir[=<path>]"
    echo ""
    echo "  --unattended          Install to $HOME/.local/bin/rnv-wrapp"
    echo "                        (or --install-dir's value, if also given)"
    echo "                        and add it to PATH automatically, without"
    echo "                        asking anything."
    echo "  --install-dir=<path>  Install to <path> instead of the default."
    echo "                        Never touches PATH on its own -- prints"
    echo "                        the line to add yourself, unless combined"
    echo "                        with --unattended."
    echo "  --install-dir         Same, but without a path: prompts for one"
    echo "                        interactively (only works when run from a"
    echo "                        real terminal, not through a pipe)."
}

# Default install location follows the systemd File Hierarchy
# Specification for per-user executables:
# "~/.local/bin/ -- Executables that shall appear in the user's $PATH
# search path." (freedesktop.org, file-hierarchy.html, Home Directory)
INSTALL_DIR="$HOME/.local/bin/rnv-wrapp"
UNATTENDED=false
PROMPT_FOR_INSTALL_DIR=false

if [ $# -eq 0 ]; then
    show_help
    exit 0
fi

for arg in "$@"; do
    case "$arg" in
        --unattended)
            UNATTENDED=true
            ;;
        --install-dir=*)
            INSTALL_DIR="${arg#--install-dir=}"
            ;;
        --install-dir)
            PROMPT_FOR_INSTALL_DIR=true
            ;;
        --help|-h)
            show_help
            exit 0
            ;;
        *)
            echo "Error: unrecognized option '$arg'" >&2
            exit 1
            ;;
    esac
done

if [ "$PROMPT_FOR_INSTALL_DIR" = true ]; then
    if [ -t 0 ]; then
        read -r -p "Install directory [$INSTALL_DIR]: " user_dir
        INSTALL_DIR="${user_dir:-$INSTALL_DIR}"
    else
        echo "Error: '--install-dir' with no value needs a real terminal to ask for one." >&2
        echo "Pass '--install-dir=<path>' instead when running non-interactively." >&2
        exit 1
    fi
fi

# Always a normalized absolute path, so an update run from another
# directory lands in the same place (and matches the PATH entry).
# Pure string work: nothing is created or resolved on disk.
abs_path() {
    local p="$1" out="" seg
    case "$p" in
        "~") p="$HOME" ;;
        "~/"*) p="$HOME/${p#\~/}" ;;
    esac
    case "$p" in
        /*) ;;
        *) p="$PWD/$p" ;;
    esac
    local -a parts
    IFS=/ read -r -a parts <<< "$p"
    for seg in "${parts[@]}"; do
        case "$seg" in
            ""|.) ;;
            ..) out="${out%/*}" ;;
            *) out="$out/$seg" ;;
        esac
    done
    printf '%s\n' "${out:-/}"
}
INSTALL_DIR="$(abs_path "$INSTALL_DIR")"

# Pick the zip for this system: Linux x86_64, or macOS (one
# universal binary for Apple silicon and Intel).
case "$(uname -s) $(uname -m)" in
    "Linux x86_64")
        PLATFORM_DIR="x64_linux"
        ZIP_NAME="rnv-wrapp-linux.zip"
        ;;
    "Darwin arm64"|"Darwin x86_64")
        PLATFORM_DIR="macOS"
        ZIP_NAME="rnv-wrapp-macos.zip"
        ;;
    *)
        echo "Error: rnv-wrapp is provided for Linux x86_64 and macOS only (this is $(uname -s) $(uname -m))." >&2
        exit 1
        ;;
esac

# === 0. DEPENDENCY CHECK ===
REQUIRED_TOOLS=("curl" "unzip" "gpg")
# sha256sum on Linux, shasum (same output format) on macOS.
if command -v sha256sum &> /dev/null; then
    SHA256_CHECK=(sha256sum -c)
elif command -v shasum &> /dev/null; then
    SHA256_CHECK=(shasum -a 256 -c)
else
    REQUIRED_TOOLS+=("sha256sum")
fi
MISSING_TOOLS=()

for tool in "${REQUIRED_TOOLS[@]}"; do
    if ! command -v "$tool" &> /dev/null; then
        MISSING_TOOLS+=("$tool")
    fi
done

if [ ${#MISSING_TOOLS[@]} -ne 0 ]; then
    echo "Error: The following required tools are missing:"
    echo "  ${MISSING_TOOLS[*]}"
    echo "Please install them using your distribution's package manager and try again."
    exit 1
fi
# ===========================

REPO_URL="https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main"
BASE_URL="$REPO_URL/$PLATFORM_DIR"

# Fingerprint of the project signing key (also in README.md). The
# signature must come from this key, whatever pubkey.asc contains.
SIGNING_KEY_FPR="AD5390BD4DC5E42F3700DF911CDF2C65FC0EFCFF"

# Everything is downloaded and verified in a private temp dir, never
# in the current directory.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# 1. Download ZIP and signature artifacts (CI or Remote Mode)
if [ -n "$LOCAL_ZIP_PATH" ]; then
    echo "CI Mode: Using local files from $(dirname "$LOCAL_ZIP_PATH")"
    BASE_DIR="$(dirname "$LOCAL_ZIP_PATH")"
    cp "$LOCAL_ZIP_PATH" "$WORK_DIR/$ZIP_NAME"
    cp "$BASE_DIR/checksums.sha256" "$WORK_DIR/"
    cp "$BASE_DIR/$ZIP_NAME.sig" "$WORK_DIR/"
    cp "$(dirname "$BASE_DIR")/pubkey.asc" "$WORK_DIR/"
else
    echo "Downloading rnv-wrapp and verification artifacts..."
    curl -fsSL "$BASE_URL/$ZIP_NAME" -o "$WORK_DIR/$ZIP_NAME"
    curl -fsSL "$BASE_URL/checksums.sha256" -o "$WORK_DIR/checksums.sha256"
    curl -fsSL "$BASE_URL/$ZIP_NAME.sig" -o "$WORK_DIR/$ZIP_NAME.sig"
    curl -fsSL "$REPO_URL/pubkey.asc" -o "$WORK_DIR/pubkey.asc"
fi

# === 2. INTEGRITY AND DIGITAL SIGNATURE VERIFICATION ===
echo "Verifying SHA-256 checksum..."
(cd "$WORK_DIR" && "${SHA256_CHECK[@]}" checksums.sha256)

echo "Verifying GPG signature..."
export GNUPGHOME="$WORK_DIR/gnupg"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --import "$WORK_DIR/pubkey.asc" > /dev/null 2>&1

# VALIDSIG's last field is the primary key fingerprint of the signer.
SIGNER_FPR=$(gpg --batch --status-fd 1 \
    --verify "$WORK_DIR/$ZIP_NAME.sig" "$WORK_DIR/$ZIP_NAME" 2>/dev/null \
    | awk '$2 == "VALIDSIG" { print $NF }') || true

if [ "$SIGNER_FPR" = "$SIGNING_KEY_FPR" ]; then
    echo "Signature verification SUCCESSFUL (key $SIGNING_KEY_FPR)."
else
    echo "Error: Digital signature verification FAILED! Aborting installation." >&2
    exit 1
fi
unset GNUPGHOME
# ====================================================

# 3. Extract and install -- never wipe the whole directory: mkdir -p
# is a no-op if it already exists, and "unzip -o" only overwrites the
# files that are part of this package, leaving anything else in
# INSTALL_DIR untouched.
if [ -d "$INSTALL_DIR" ]; then
    echo "Updating existing installation at $INSTALL_DIR..."
else
    echo "Installing to $INSTALL_DIR..."
fi
mkdir -p "$INSTALL_DIR"
unzip -oq "$WORK_DIR/$ZIP_NAME" -d "$INSTALL_DIR"

chmod +x "$INSTALL_DIR/rnv" "$INSTALL_DIR/rnv-wrapp" "$INSTALL_DIR/rnv-wrapp.lua"

# === 4. PATH CONFIGURATION ===
# Only --unattended ever touches PATH on its own; otherwise, the
# exact line to add is printed and left for the user to decide.
NEEDS_SOURCE_HINT=false
if [ -n "$GITHUB_ACTIONS" ]; then
    echo "$INSTALL_DIR" >> "$GITHUB_PATH"
elif [[ ":$PATH:" == *":$INSTALL_DIR:"* ]]; then
    echo "rnv-wrapp installed to $INSTALL_DIR (already in PATH)."
elif [ "$UNATTENDED" = true ]; then
    # $ZSH_VERSION is only set inside an actual zsh session, never
    # inside a script started with #!/bin/bash -- use $SHELL (the
    # user's own default shell) instead.
    SHELL_RC="$HOME/.bashrc"
    # Terminal on macOS opens login shells, which read .bash_profile.
    [ "$(uname -s)" = Darwin ] && SHELL_RC="$HOME/.bash_profile"
    case "$SHELL" in
        */zsh) SHELL_RC="$HOME/.zshrc" ;;
    esac

    # Re-running to update must not add the same line again.
    PATH_LINE="export PATH=\"\$PATH:$INSTALL_DIR\""
    if [ -f "$SHELL_RC" ] && grep -qxF "$PATH_LINE" "$SHELL_RC"; then
        echo "rnv-wrapp installed to $INSTALL_DIR (already added to PATH in $SHELL_RC)."
    else
        printf '\n%s\n' "$PATH_LINE" >> "$SHELL_RC"
        echo "rnv-wrapp installed. Added $INSTALL_DIR to PATH in $SHELL_RC."
    fi
    NEEDS_SOURCE_HINT=true
else
    echo "rnv-wrapp installed to $INSTALL_DIR."
    echo "Add this to your shell's rc file to use it by name:"
    echo "  export PATH=\"\$PATH:$INSTALL_DIR\""
fi
# =================================

if [ "$NEEDS_SOURCE_HINT" = true ]; then
    echo "Installation completed successfully. (Run 'source $SHELL_RC' or restart your terminal to use it now.)"
else
    echo "Installation completed successfully."
fi
