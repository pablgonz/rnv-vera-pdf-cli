# rnv and vera-pdf cli tools

This repository provides installation scripts and precompiled binaries for Tagged-PDF validation tools for TL2026.

## What we offer

We compile and distribute `rnv` (Relax NG Validator, v1.7.11), built directly from the official maintained repository (`hartwork/rnv`) using GNU Autotools: statically linked for Linux x86_64 and Windows, and as one universal binary (Apple silicon and Intel) for macOS 11 or later, linked only against system libraries. We package it alongside our custom Lua wrapper (`rnv-wrapp`), which simplifies the validation of XML structures against specific PDF schemas.

We also provide automated installers for `veraPDF` (command-line interface) to test PDF/UA compliance. veraPDF is always installed from its latest development build, which is what checking PDFs tagged with LaTeX (`tagpdf`) needs.

## Requirements

| | Linux x86_64 | macOS 11+ (Apple silicon or Intel) | Windows x64 |
|---|---|---|---|
| `rnv-wrapp` | TeX Live with `texlua` | TeX Live with `texlua` | TeX Live with `texlua` |
| `install-rnv` | `curl`, `unzip`, `gpg`, `sha256sum` | `curl`, `unzip`, `shasum` (built in) and `gpg` (`brew install gnupg`) | PowerShell; `gpg` optional, see [Security](#security--code-signing) |
| veraPDF | Java | Java | Java |

`rnv-wrapp` reads the RelaxNG schemas from the documentation tree of `show-pdf-tags`, which TeX Live does not always install:

```bash
tlmgr install --with-doc show-pdf-tags
```

## Installation

`--unattended` installs to the default location and adds it to PATH, without asking anything. Run any installer with no arguments to see all its options. To install somewhere else, see [Custom install location](#custom-install-location).

### Linux

`rnv-wrapp` goes to `~/.local/bin/rnv-wrapp`; veraPDF to `~/verapdf`, with a symlink in `~/.local/bin`.

```bash
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-rnv.sh | bash -s -- --unattended
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-verapdf.sh | bash -s -- --unattended
```

The PATH line is added to `~/.bashrc` (or `~/.zshrc` if zsh is your shell). Open a new terminal, or `source` that file, to use `rnv-wrapp` right away.

### macOS

Same locations and commands as on Linux. Install GnuPG first, so the installer can verify the signature of the download:

```bash
brew install gnupg
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-rnv.sh | bash -s -- --unattended
curl -sSL https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-verapdf.sh | bash -s -- --unattended
```

The installer picks the macOS zip by itself: one universal `rnv` for Apple silicon and Intel. The PATH line is added to `~/.zshrc` (the default shell on macOS) or, for bash, to `~/.bash_profile`. Open a new terminal, or `source` that file, to use `rnv-wrapp` right away.

### Windows

`rnv-wrapp` goes to `%USERPROFILE%\rnv-wrapp`; veraPDF to `%USERPROFILE%\verapdf`. Both are added to your user PATH.

Download the scripts and run them from PowerShell. `Set-ExecutionPolicy -Scope Process` only allows scripts in that PowerShell window, so nothing else on your system changes:

```powershell
Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-rnv.ps1" -OutFile install-rnv.ps1
Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main/install-verapdf.ps1" -OutFile install-verapdf.ps1
Set-ExecutionPolicy -Scope Process Bypass
.\install-rnv.ps1 --unattended
.\install-verapdf.ps1 --unattended
```

Open a new terminal afterwards, so it sees the new PATH. Install paths with spaces or accents (such as `C:\Users\José Pérez`) are supported.

## Updating

Run the same installer command again (with the same `--install-dir`, if you used one). This is also how you get a newer veraPDF development build.

* Only the files of the package are overwritten; anything else in the install folder is left alone.
* The PATH entry is never added twice: the shell rc file (Linux, macOS) and the user PATH (Windows) are checked first.
* `--install-dir` is always turned into an absolute path (`~`, relative paths and `..` included), so an update run from another directory lands in the same place.

## Custom install location

Without `--unattended`, an installer never touches PATH on its own: it prints the exact line (Linux, macOS) or command (Windows) to run yourself.

`--install-dir=<path>` picks a different install location. Combine it with `--unattended` for a fully automatic install elsewhere; on its own, it installs there but leaves PATH alone. `--install-dir` with no path prompts for one interactively, which only works when run from a real terminal, not through a pipe.

Linux and macOS:

```bash
# Custom location, still automatic
./install-rnv.sh --unattended --install-dir=/opt/rnv

# Custom location, PATH left for you to configure
./install-rnv.sh --install-dir=/opt/rnv

# Prompts for a location (terminal only)
./install-rnv.sh --install-dir
```

Windows:

```powershell
.\install-rnv.ps1 --unattended --install-dir=C:\Tools\rnv
.\install-rnv.ps1 --install-dir=C:\Tools\rnv
.\install-rnv.ps1 --install-dir
```

The same three forms work for `install-verapdf.sh` and `install-verapdf.ps1`. On Linux and macOS, `install-verapdf.sh` also takes `--no-symlink`, to skip the `~/.local/bin` symlink even under `--unattended`.

## Uninstalling

There is no uninstaller: delete the install folder and its PATH entry.

* **Linux / macOS:** remove `~/.local/bin/rnv-wrapp` (and `~/verapdf` plus the `~/.local/bin/verapdf` symlink), then delete the `export PATH="$PATH:..."` line the installer added to `~/.bashrc`, `~/.zshrc` or `~/.bash_profile`.
* **Windows:** remove `%USERPROFILE%\rnv-wrapp` (and `%USERPROFILE%\verapdf`), then delete their entries from your user PATH (*Settings → System → About → Advanced system settings → Environment Variables*).

## Usage

```
show-pdf-tags --xml document.pdf | rnv-wrapp [--schema=<alias>] [--path=<dir>] [--strict] [rnv options] [document.xml ...]
```

The same commands work in a Linux or macOS shell and in PowerShell on Windows.

Use `--path=<dir>` to read the schemas from another directory instead of the `show-pdf-tags` documentation, e.g. the `RelaxNG` folder of a clone of [latex3/pdf_structure](https://github.com/latex3/pdf_structure).

`--schema` takes the same aliases as [texlive.net/showtags](https://texlive.net/showtags):

| Alias | Schema file |
|---|---|
| `auto` (default) | `latex-document-switch.rnc` |
| `pdfua2` | `document-pdf-ua2.rnc` |
| `pdfua1` | `document-pdf-ua1.rnc` |
| `latexua2` | `latex-document.rnc` |
| `latexua1` | `latex-document17.rnc` |
| `none` | none: nothing is validated, `rnv-wrapp` prints `SKIP` and exits with code 0 |

Output and exit codes:

* `PASS` (plus any output of `rnv`): exit code 0.
* `FAIL:` followed by the messages of `rnv`: exit code 0 by default, so a pipeline keeps going; with `--strict`, the non-zero exit code of `rnv`.
* `SKIP: no validation (--schema=none)`: nothing is validated; exit code 0, even with `--strict`.
* An unknown option, an invalid alias or a missing value: an error message and exit code 1.
* The `rnv` options `-q`, `-n <num>`, `-p`, `-c`, `-s`, `-v` and `-h` are passed through. `-v` and `-h` print the version or usage of `rnv` and exit with code 1, as `rnv` itself does; `--version` and `--help` are the wrapper's own.

```bash
show-pdf-tags --xml test.pdf | rnv-wrapp
show-pdf-tags --xml test.pdf | rnv-wrapp --schema=latexua2 --strict
show-pdf-tags --xml test.pdf | rnv-wrapp -q --path=pdf_structure/RelaxNG
verapdf --flavour ua2 --format text test.pdf
```

## Security & Code Signing

All zips are signed with **GPG** (detached, armored signature) during our GitHub Actions pipeline, using the project signing key:

```
AD53 90BD 4DC5 E42F 3700  DF91 1CDF 2C65 FC0E FCFF
Pablo González Luengo <pablgonz@yahoo.com>
```

* **Linux / macOS:** `install-rnv.sh` verifies the SHA-256 checksum and the GPG signature before extracting anything, and requires the signature to come from the key above (its fingerprint is pinned in the script, so a replaced `pubkey.asc` is rejected). If verification fails, installation is aborted.
* **Windows:** `install-rnv.ps1` verifies the SHA-256 checksum before extracting anything. When `gpgv` or `gpg` is available, from [Gpg4win](https://www.gpg4win.org/) or from Git for Windows, it also verifies the GPG signature against the pinned fingerprint, and aborts if the signature is bad or not ours; otherwise it warns that only the checksum was checked. Code signing of `rnv.exe` itself (Authenticode) is planned via Certum.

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

The `rnv` binaries are built from the `1.7.11` tag of [hartwork/rnv](https://github.com/hartwork/rnv), pinned to commit `6d3a5a2d271892e13a353b722ed0b0505a3f0b46`.

`veraPDF` is downloaded directly from the official upstream project and is not re-signed by us; we don't compile it ourselves.

## Building (maintainers)

RNV is frozen upstream, so its binaries are frozen too. The *Build rnv-wrapp zips* workflow runs when `rnv-wrapp.lua`, the licenses or the workflow itself change on `main`: it repackages the committed binaries with the new wrapper, signs the zips, commits them and runs the tests on Linux, macOS and Windows. It recompiles RNV only for a platform whose zip is missing, or when run by hand with *rebuild* set to `linux`, `windows`, `macos` or `all`.

## Repository Structure

* `install-*.sh` / `.ps1`: Standalone installation scripts.
* `rnv-wrapp.lua`: The main Lua wrapper logic. `rnv-wrapp` (Linux/macOS) and `rnv-wrapp.cmd` (Windows) are thin launchers generated at build time.
* `pubkey.asc`: Public GPG key used to verify releases.
* `x64_linux/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for Linux.
* `x64_windows/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for Windows.
* `macOS/`: Precompiled ZIP archive, SHA-256 checksum, and GPG signature for macOS.
