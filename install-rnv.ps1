$ErrorActionPreference = "Stop"

# Windows PowerShell 5.1 on older systems may not offer TLS 1.2, which
# GitHub requires (PowerShell 7 always does).
if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

function Show-Help {
    Write-Host "Usage: install-rnv.ps1 --unattended | --install-dir[=<path>]"
    Write-Host ""
    Write-Host "  --unattended          Install to $env:USERPROFILE\rnv-wrapp"
    Write-Host "                        (or --install-dir's value, if also given)"
    Write-Host "                        and add it to the user PATH automatically,"
    Write-Host "                        without asking anything."
    Write-Host "  --install-dir=<path>  Install to <path> instead of the default."
    Write-Host "                        Never touches PATH on its own -- prints"
    Write-Host "                        the command to run yourself, unless"
    Write-Host "                        combined with --unattended."
    Write-Host "  --install-dir         Same, but without a path: prompts for one"
    Write-Host "                        interactively (only works when run from a"
    Write-Host "                        real terminal, not through a pipe)."
}

$InstallDir = "$env:USERPROFILE\rnv-wrapp"
$Unattended = $false

# The user PATH lives in HKCU\Environment as REG_EXPAND_SZ. Read and
# write it raw, so entries like %USERPROFILE%\bin stay unexpanded
# ([Environment]::SetEnvironmentVariable would flatten them).
function Get-UserPathRaw {
    $Key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment")
    if (-not $Key) { return "" }
    try {
        return [string]$Key.GetValue("Path", "", [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    } finally {
        $Key.Close()
    }
}

function Set-UserPathRaw([string]$Value) {
    $Key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("Environment")
    try {
        $Key.SetValue("Path", $Value, [Microsoft.Win32.RegistryValueKind]::ExpandString)
    } finally {
        $Key.Close()
    }
    # Setting and clearing a dummy variable broadcasts WM_SETTINGCHANGE,
    # so new terminals see the updated PATH without logging out.
    [Environment]::SetEnvironmentVariable("RNV_WRAPP_PATH_REFRESH", "1", "User")
    [Environment]::SetEnvironmentVariable("RNV_WRAPP_PATH_REFRESH", $null, "User")
}
$PromptForInstallDir = $false

if ($args.Count -eq 0) {
    Show-Help
    exit 0
}

# Only direct invocation (not irm | iex) can pass arguments.
foreach ($a in $args) {
    switch -Regex ($a) {
        '^--unattended$' { $Unattended = $true }
        '^--install-dir=(.*)$' { $InstallDir = $Matches[1] }
        '^--install-dir$' { $PromptForInstallDir = $true }
        '^--help$' {
            Show-Help
            exit 0
        }
        default {
            Write-Error "Error: unrecognized option '$a'"
            exit 1
        }
    }
}

if ($PromptForInstallDir) {
    if (-not [Console]::IsInputRedirected) {
        $userDir = Read-Host "Install directory [$InstallDir]"
        if ($userDir) { $InstallDir = $userDir }
    } else {
        Write-Error "'--install-dir' with no value needs a real terminal to ask for one. Pass '--install-dir=<path>' instead when running non-interactively."
        exit 1
    }
}

# Always a normalized absolute path ("~", relative and ".." resolved),
# so an update run from another directory lands in the same place
# and matches the PATH entry.
$InstallDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallDir)
$InstallDir = [IO.Path]::GetFullPath($InstallDir)
if ($InstallDir.Length -gt 3) { $InstallDir = $InstallDir.TrimEnd('\', '/') }

# Everything is downloaded and verified in a private temp dir, never
# in the current directory.
$WorkDir = Join-Path ([IO.Path]::GetTempPath()) ("rnv-wrapp-" + [IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $WorkDir | Out-Null
$ZipFile = Join-Path $WorkDir "rnv-wrapp-windows.zip"
$SumFile = Join-Path $WorkDir "checksums.sha256"
$SigFile = Join-Path $WorkDir "rnv-wrapp-windows.zip.sig"
$PubFile = Join-Path $WorkDir "pubkey.asc"

# Fingerprint of the project signing key (also in README.md). When gpg
# is available, the signature must come from this key, whatever
# pubkey.asc contains.
$SigningKeyFpr = "AD5390BD4DC5E42F3700DF911CDF2C65FC0EFCFF"

try {
    # Download precompiled ZIP and checksum (or use local files in GitHub Actions CI)
    if ($env:LOCAL_ZIP_PATH) {
        Write-Host "CI Mode: Using local file $env:LOCAL_ZIP_PATH"
        $BaseDir = Split-Path -Parent (Resolve-Path $env:LOCAL_ZIP_PATH).Path
        Copy-Item -Path $env:LOCAL_ZIP_PATH -Destination $ZipFile -Force
        Copy-Item -Path (Join-Path $BaseDir "checksums.sha256") -Destination $SumFile -Force
        Copy-Item -Path (Join-Path $BaseDir "rnv-wrapp-windows.zip.sig") -Destination $SigFile -Force
        Copy-Item -Path (Join-Path (Split-Path -Parent $BaseDir) "pubkey.asc") -Destination $PubFile -Force
    } else {
        $RepoUrl = "https://raw.githubusercontent.com/pablgonz/rnv-vera-pdf-cli/main"
        $BaseUrl = "$RepoUrl/x64_windows"
        Write-Host "Downloading rnv-wrapp and verification artifacts..."
        Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/rnv-wrapp-windows.zip" -OutFile $ZipFile
        Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/checksums.sha256" -OutFile $SumFile
        Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/rnv-wrapp-windows.zip.sig" -OutFile $SigFile
        Invoke-WebRequest -UseBasicParsing -Uri "$RepoUrl/pubkey.asc" -OutFile $PubFile
    }

    # === INTEGRITY AND SIGNATURE VERIFICATION ===
    # The checksum detects a corrupt or truncated download; the GPG
    # signature (only when gpg is installed, e.g. Gpg4win) detects a
    # tampered one.
    Write-Host "Verifying SHA-256 checksum..."
    $Expected = ((Get-Content -Path $SumFile -Raw).Trim() -split '\s+')[0]
    $Actual = (Get-FileHash -Path $ZipFile -Algorithm SHA256).Hash
    if ($Actual -ne $Expected) {
        throw "Error: SHA-256 mismatch for rnv-wrapp-windows.zip (expected $Expected, got $Actual). Aborting installation."
    }
    Write-Host "Checksum OK."

    # gpgv only verifies: no keyring directory, no agent, no keyboxd.
    # gpg is the fallback, with an empty homedir (an empty common.conf
    # keeps GnuPG 2.4 from switching to keyboxd).
    $Gpgv = Get-Command gpgv -ErrorAction SilentlyContinue | Select-Object -First 1
    $Gpg = Get-Command gpg -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Gpgv -or $Gpg) {
        $Tool = if ($Gpgv) { $Gpgv.Source } else { $Gpg.Source }
        Write-Host "Verifying GPG signature with $Tool..."

        # Dearmor pubkey.asc into a binary keyring: the base64 body
        # sits between the blank line after the armor headers and the
        # "=CRC" (or END) line.
        $Lines = @(Get-Content -Path $PubFile)
        $i = [Array]::IndexOf($Lines, "-----BEGIN PGP PUBLIC KEY BLOCK-----") + 1
        while ($i -lt $Lines.Count -and $Lines[$i].Trim()) { $i++ }
        $Body = for ($i++; $i -lt $Lines.Count; $i++) {
            if ($Lines[$i] -match '^(=|-----END)') { break }
            $Lines[$i].Trim()
        }
        $KeyRing = Join-Path $WorkDir "pubkey.gpg"
        [IO.File]::WriteAllBytes($KeyRing, [Convert]::FromBase64String(-join $Body))

        # Forward slashes work for both a native gpg (Gpg4win) and the
        # MSYS one that ships with Git for Windows.
        $ToGpg = { param($p) $p -replace '\\', '/' }
        # "gnupg-ring:" marks the keyring as a plain file: without it,
        # the "C:" of "C:/..." is read as a URL scheme and the key is
        # not loaded.
        $KeyRingArg = "gnupg-ring:" + (& $ToGpg $KeyRing)
        $Output = & {
            $ErrorActionPreference = "Continue"
            if ($Gpgv) {
                & $Gpgv.Source --status-fd 1 --keyring $KeyRingArg `
                    (& $ToGpg $SigFile) (& $ToGpg $ZipFile) 2>&1
            } else {
                $GpgHome = Join-Path $WorkDir "gnupg"
                New-Item -ItemType Directory -Path $GpgHome | Out-Null
                Set-Content -Path (Join-Path $GpgHome "common.conf") -Value ""
                & $Gpg.Source --homedir (& $ToGpg $GpgHome) --batch --no-default-keyring `
                    --keyring $KeyRingArg --trust-model always --status-fd 1 `
                    --verify (& $ToGpg $SigFile) (& $ToGpg $ZipFile) 2>&1
            }
        } | ForEach-Object { "$_" }

        # VALIDSIG's last field is the primary key fingerprint of the signer.
        $Signer = @($Output | Where-Object { $_ -match '^\[GNUPG:\] VALIDSIG ' } |
            ForEach-Object { ($_.Trim() -split '\s+')[-1] }) | Select-Object -First 1
        $Verdict = @($Output | Where-Object { $_ -match '^\[GNUPG:\] (GOODSIG|BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|VALIDSIG) ' })

        if ($Signer -eq $SigningKeyFpr) {
            Write-Host "Signature verification SUCCESSFUL (key $SigningKeyFpr)."
        } elseif ($Verdict.Count -gt 0) {
            # gpg checked the signature and it is bad, or not ours.
            $Output | ForEach-Object { Write-Host "  $_" }
            throw "Error: Digital signature verification FAILED! Aborting installation."
        } else {
            # gpg itself did not work: no verdict either way.
            $Output | ForEach-Object { Write-Host "  $_" }
            Write-Warning "$Tool could not check the signature; only the checksum was verified."
        }
    } else {
        Write-Warning "gpg not found: only the checksum was verified. Install Gpg4win to also verify the GPG signature."
    }
    # A failing gpg run must not leave its exit code behind.
    $global:LASTEXITCODE = 0
    # =============================================

    # -Force on Expand-Archive only overwrites files in the package, leaving anything else in InstallDir untouched.
    if (Test-Path $InstallDir) {
        Write-Host "Updating existing installation at $InstallDir..."
    } else {
        Write-Host "Installing to $InstallDir..."
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    }
    Expand-Archive -Path $ZipFile -DestinationPath $InstallDir -Force
} finally {
    Remove-Item -Path $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
}

# === VERIFY EXTRACTION ===
$RnvBin = Join-Path $InstallDir "rnv.exe"
if (-not (Test-Path $RnvBin)) {
    Write-Error "Error: extraction appears to have failed -- $RnvBin not found (check for a nested folder inside the zip)"
    exit 1
}
# ==========================

# === PATH CONFIGURATION ===
# Only --unattended ever touches PATH on its own; otherwise, a ready
# to paste command is printed and left for the user to run.
if ($env:GITHUB_ACTIONS) {
    Add-Content -Path $env:GITHUB_PATH -Value $InstallDir
} else {
    $UserPath = Get-UserPathRaw
    # Exact entry match (case-insensitive, %VAR% expanded, trailing '\'
    # ignored), so re-running to update never adds a duplicate.
    $Entries = @("$UserPath" -split ';' | Where-Object { $_ } |
        ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') })
    if ($Entries -contains $InstallDir) {
        Write-Host "rnv-wrapp installed to $InstallDir (already in PATH)."
    } elseif ($Unattended) {
        $NewPath = if ($UserPath) { "$($UserPath.TrimEnd(';'));$InstallDir" } else { $InstallDir }
        Set-UserPathRaw $NewPath
        Write-Host "rnv-wrapp installed. Added $InstallDir to user PATH."
    } else {
        Write-Host "rnv-wrapp installed to $InstallDir."
        Write-Host "Run this to add it to your user PATH:"
        Write-Host "  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ';$InstallDir', 'User')"
    }
}
# ==========================

Write-Host "Installation completed successfully. (Restart your terminal if running locally.)"
