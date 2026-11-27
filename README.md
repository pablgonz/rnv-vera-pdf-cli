# rnv and vera-pdf cli tools

This repository provides installation scripts and precompiled binaries for Tagged-PDF validation tools for TL2026.

## What we offer

We compile and distribute `rnv` (Relax NG Validator, v1.7.11), built directly from the official maintained repository (`hartwork/rnv`) using GNU Autotools: statically linked for Linux x86_64 and Windows, and as one universal binary (Apple silicon and Intel) for macOS 11 or later, linked only against system libraries. We package it alongside our custom Lua wrapper (`rnv-wrapp`), which simplifies the validation of XML structures against specific PDF schemas.

We also provide automated installers for `veraPDF` (command-line interface) to test PDF/UA compliance.

## Quick Installation

Run the command for your operating system. `--unattended` installs to a default location and adds it to PATH automatically, without asking anything — restart your terminal afterwards (or, on Linux/macOS, `source` the file the installer names, such as `~/.bashrc` or `~/.zshrc`) to use the new command right away.

Run any installer with no arguments to see its full set of options, including how to pick a different install location or skip touching PATH.

**Updating:** run the same command again (with the same `--install-dir`, if you used one). It overwrites only the files of the package and never adds a second PATH entry. A relative `--install-dir` (or one starting with `~`) is turned into an absolute path from the directory you run the installer in.

### 1. Install rnv-wrapp

**Linux x86_64 / macOS (Bash):** installs to `~/.local/bin/rnv-wrapp`. Needs `curl`, `unzip` and `gpg` (on macOS: `brew install gnupg`).
```bash
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-rnv.sh | bash -s -- --unattended
```

**Windows (PowerShell):** installs to `%USERPROFILE%\rnv-wrapp`. The one-liner below can't pass `--unattended` through the pipe — download the script and run it with the flag instead.
```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-rnv.ps1" -OutFile install-rnv.ps1
.\install-rnv.ps1 --unattended
```

### 2. Install veraPDF (CLI)

*Note: Java must be installed on your system to run veraPDF.*

**Linux / macOS (Bash):** installs to `~/verapdf`, with a symlink in `~/.local/bin`.
```bash
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-verapdf.sh | bash -s -- --unattended
```

**Windows (PowerShell):** installs to `%USERPROFILE%\verapdf`.
```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-verapdf.ps1" -OutFile install-verapdf.ps1
.\install-verapdf.ps1 --unattended
```

## Custom Install Location

Without `--unattended`, an installer never touches PATH on its own — it prints the exact line (Linux/macOS) or command (Windows) to run yourself.

`--install-dir=<path>` picks a different install location. Combine it with `--unattended` for a fully automatic install elsewhere; on its own, it installs there but leaves PATH alone. `--install-dir` with no path prompts for one interactively — only works when run from a real terminal, not through a pipe.

```bash
# Custom location, still automatic
./install-rnv.sh --unattended --install-dir=/opt/rnv

# Custom location, PATH left for you to configure
./install-rnv.sh --install-dir=/opt/rnv

# Prompts for a location (terminal only)
./install-rnv.sh --install-dir
```

```powershell
.\install-rnv.ps1 --unattended --install-dir=C:\Tools\rnv
.\install-rnv.ps1 --install-dir=C:\Tools\rnv
.\install-rnv.ps1 --install-dir
```

The same three forms work for `install-verapdf.sh`/`.ps1`. On Linux/macOS, `install-verapdf.sh` also takes `--no-symlink`, to skip the `~/.local/bin` symlink even under `--unattended`.

## Usage

```
show-pdf-tags --xml document.pdf | rnv-wrapp [--schema=<alias>] [--path=<dir>] [--strict] [rnv options] [document.xml ...]
```

`rnv-wrapp` needs TeX Live with `texlua`, and the RelaxNG schemas shipped in the documentation tree of `show-pdf-tags`:

```bash
tlmgr install --with-doc show-pdf-tags
```

Use `--path=<dir>` to read the schemas from another directory instead, e.g. the `RelaxNG` folder of a clone of [latex3/pdf_structure](https://github.com/latex3/pdf_structure).

`--schema` takes the same aliases as [texlive.net/showtags](https://texlive.net/showtags):

| Alias | Schema file |
|---|---|
| `auto` (default) | `latex-document-switch.rnc` |
| `pdfua2` | `document-pdf-ua2.rnc` |
| `pdfua1` | `document-pdf-ua1.rnc` |
| `latexua2` | `latex-document.rnc` |
| `latexua1` | `latex-document17.rnc` |
| `none` | `none.rnc` |

Output and exit codes:

* `PASS` (plus any output of `rnv`): exit code 0.
* `FAIL:` followed by the messages of `rnv`: exit code 0 by default, so a pipeline keeps going; with `--strict`, the non-zero exit code of `rnv`.
* An unknown option, an invalid alias or a missing value: an error message and exit code 1.
* The `rnv` options `-q`, `-n <num>`, `-p`, `-c`, `-s`, `-v` and `-h` are passed through. `-v` and `-h` print the version or usage of `rnv` and exit with code 1, as `rnv` itself does; `--version` and `--help` are the wrapper's own.

```bash
show-pdf-tags --xml test.pdf | rnv-wrapp
show-pdf-tags --xml test.pdf | rnv-wrapp --schema=latexua2 --strict
show-pdf-tags --xml test.pdf | rnv-wrapp -q --path=pdf_structure/RelaxNG
```

## Security & Code Signing

All zips are signed with **GPG** (detached, armored signature) during our GitHub Actions pipeline, using the project signing key:

```
AD53 90BD 4DC5 E42F 3700  DF91 1CDF 2C65 FC0E FCFF
Pablo González Luengo <pablgonz@yahoo.com>
```

* **Linux / macOS:** `install-rnv.sh` verifies the SHA-256 checksum and the GPG signature before extracting anything, and requires the signature to come from the key above (its fingerprint is pinned in the script, so a replaced `pubkey.asc` is rejected). If verification fails, installation is aborted.
* **Windows:** `install-rnv.ps1` verifies the SHA-256 checksum before extracting anything. When `gpg` is installed (e.g. [Gpg4win](https://www.gpg4win.org/)), it also verifies the GPG signature against the pinned fingerprint; otherwise it warns that only the checksum was checked. Code signing of `rnv.exe` itself (Authenticode) is planned via Certum.

To verify a release yourself (use `x64_windows/rnv-wrapp-windows.zip` for Windows, `macOS/rnv-wrapp-macos.zip` for macOS):
```bash
curl -O https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/pubkey.asc
curl -O https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/x64_linux/rnv-wrapp-linux.zip
curl -O https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/x64_linux/rnv-wrapp-linux.zip.sig
gpg --import pubkey.asc
gpg --fingerprint AD5390BD4DC5E42F3700DF911CDF2C65FC0EFCFF
gpg --verify rnv-wrapp-linux.zip.sig rnv-wrapp-linux.zip
```
Check that `gpg --verify` reports a good signature from the fingerprint above.

The `rnv` binaries are built from the `1.7.11` tag of [hartwork/rnv](https://github.com/hartwork/rnv), pinned to commit `6d3a5a2d271892e13a353b722ed0b0505a3f0b46`. Since RNV is frozen upstream, they are built once and only repackaged when the wrapper changes.

`veraPDF` is downloaded directly from the official upstream project and is not re-signed by us; we don't compile it ourselves.

## Repository Structure

* `install-*.sh` / `.ps1`: Standalone installation scripts.
* `rnv-wrapp.lua`: The main Lua wrapper logic. `rnv-wrapp` (Linux/macOS) and `rnv-wrapp.cmd` (Windows) are thin launchers generated at build time.
* `pubkey.asc`: Public GPG key used to verify releases.
* `x64_linux/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for Linux.
* `x64_windows/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for Windows.
* `macOS/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for macOS.
