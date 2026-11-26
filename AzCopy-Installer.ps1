<#
=============================================================================
Install AzCopy on Windows (PowerShell) — TUI Edition
https://learn.microsoft.com/en-us/azure/storage/common/storage-use-azcopy-v10
https://github.com/Azure/azure-storage-azcopy
-----------------------------------------------------------------------------
Author..........: Randall Cabezas
					(https://www.linkedin.com/in/randallcabezas)
					(https://github.com/randycabezas)
				  AI: Google Gemini Assisted in Code Clean Up
Based On........: Original script by Andre Essing
					(https://github.com/aessing)

-----------------------------------------------------------------------------
THIS CODE AND INFORMATION ARE PROVIDED "AS IS" WITHOUT WARRANTY OF ANY KIND,
EITHER EXPRESSED OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND/OR FITNESS FOR A PARTICULAR PURPOSE.
=============================================================================

.SYNOPSIS
    Downloads, installs, and configures AzCopy v10 for the current user.
	This script can be setup a scheduled task to update binaries.

.DESCRIPTION
    Downloads the latest AzCopy v10 Windows binary, extracts it to the user's
    LocalAppData Programs folder, configures the HKCU User PATH environment
    variable, and verifies the installation with a clean TUI progress interface.

.PARAMETER ForceEnv
    Forces a rewrite of the HKCU:\Environment Path registry entry even if AzCopy
    is already present.

.NOTES
    Author   : Randall Cabezas (i3 Technology)
    Based On : Original script by Andre Essing (https://gist.github.com/aessing/236ef7bba66d724c6de4992ac77b7b60)
#>
[CmdletBinding()]
param (
    [switch]$ForceEnv
)

# ============================================================================
# CONFIGURATION & TUI HELPERS
# ============================================================================
$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue' # Prevents built-in progress bar from breaking TUI

$DownloadUrl = "https://aka.ms/downloadazcopy-v10-windows"
$InstallDir  = Join-Path $env:USERPROFILE "AppData\Local\Programs\AZCopy"
$TempDir     = Join-Path $env:TEMP ("AzCopyInstall_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$ZipPath     = Join-Path $TempDir "AzCopy.zip"
$ExtractDir  = Join-Path $TempDir "Extracted"

function Write-Banner {
    Clear-Host
    Write-Host ""
    Write-Host "  ╔══════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "  ║             AZCOPY v10 — USER INSTALLER                  ║" -ForegroundColor Cyan
    Write-Host "  ╚══════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
    Write-Host ""
}

function Write-Step {
    param (
        [int]$Step,
        [int]$Total,
        [string]$Title
    )
    $filled  = [math]::Round(($Step / $Total) * 20)
    $empty   = 20 - $filled
    $bar     = ("█" * $filled) + ("░" * $empty)
    $percent = [math]::Round(($Step / $Total) * 100)

    Write-Host "  [$bar] " -NoNewline -ForegroundColor DarkCyan
    Write-Host ("{0,3}% " -f $percent) -NoNewline -ForegroundColor Cyan
    Write-Host "│ " -NoNewline -ForegroundColor DarkGray
    Write-Host "Step $Step/$Total : $Title" -ForegroundColor White
}

function Write-Status {
    param (
        [ValidateSet('OK', 'INFO', 'SKIP', 'WARN', 'FAIL')]
        [string]$Type,
        [string]$Message
    )
    $color = switch ($Type) {
        'OK'   { 'Green' }
        'INFO' { 'Cyan' }
        'SKIP' { 'DarkYellow' }
        'WARN' { 'Yellow' }
        'FAIL' { 'Red' }
    }
    Write-Host "      " -NoNewline
    Write-Host ("[{0,-4}]" -f $Type) -NoNewline -ForegroundColor $color
    Write-Host " $Message" -ForegroundColor Gray
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================
Write-Banner
$totalSteps = 5

try {
    # ------------------------------------------------------------------------
    # STEP 1: Download
    # ------------------------------------------------------------------------
    Write-Step -Step 1 -Total $totalSteps -Title "Downloading AzCopy Archive"
    New-Item -Path $TempDir -ItemType Directory -Force | Out-Null
    Write-Status -Type INFO -Message "Source : $DownloadUrl"
    
    Invoke-WebRequest -Uri $DownloadUrl -OutFile $ZipPath -UseBasicParsing
    $fileSizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
    Write-Status -Type OK -Message "Downloaded AzCopy.zip ($fileSizeMB MB)"
    Write-Host ""

    # ------------------------------------------------------------------------
    # STEP 2: Extract
    # ------------------------------------------------------------------------
    Write-Step -Step 2 -Total $totalSteps -Title "Extracting Package"
    Expand-Archive -Path $ZipPath -DestinationPath $ExtractDir -Force
    $exeSource = Get-ChildItem -Path $ExtractDir -Filter "azcopy.exe" -Recurse | Select-Object -First 1

    if (-not $exeSource) {
        throw "Could not locate azcopy.exe inside the downloaded archive."
    }
    Write-Status -Type OK -Message "Located binary: $($exeSource.Name)"
    Write-Host ""

    # ------------------------------------------------------------------------
    # STEP 3: Install Binary
    # ------------------------------------------------------------------------
    Write-Step -Step 3 -Total $totalSteps -Title "Installing Binary"
    if (-not (Test-Path $InstallDir)) {
        New-Item -Path $InstallDir -ItemType Directory -Force | Out-Null
        Write-Status -Type INFO -Message "Created directory: $InstallDir"
    }

    $destExe = Join-Path $InstallDir "azcopy.exe"
    Move-Item -Path $exeSource.FullName -Destination $destExe -Force
    Write-Status -Type OK -Message "Installed to: $destExe"
    Write-Host ""

    # ------------------------------------------------------------------------
    # STEP 4: Configure User PATH
    # ------------------------------------------------------------------------
    Write-Step -Step 4 -Total $totalSteps -Title "Configuring User Environment PATH"
    $regPath       = 'HKCU:\Environment'
    $userEnvPath   = Get-ItemPropertyValue -Path $regPath -Name 'Path' -ErrorAction SilentlyContinue
    $alreadyInPath = $userEnvPath -like "*AppData\Local\Programs\AZCopy*"

    if (-not $alreadyInPath) {
        $cleanBase = if ($userEnvPath) { $userEnvPath.TrimEnd(';') + ';' } else { '' }
        $newPath   = "$cleanBase%USERPROFILE%\AppData\Local\Programs\AZCopy"

        New-ItemProperty -Path $regPath -Name 'Path' -Value $newPath -PropertyType ExpandString -Force | Out-Null
        Write-Status -Type OK -Message "Added %USERPROFILE%\AppData\Local\Programs\AZCopy to User PATH"
    }
    elseif ($ForceEnv) {
        New-ItemProperty -Path $regPath -Name 'Path' -Value $userEnvPath -PropertyType ExpandString -Force | Out-Null
        Write-Status -Type WARN -Message "Path already exists; re-wrote registry value (-ForceEnv)"
    }
    else {
        Write-Status -Type SKIP -Message "Already present in User PATH (no changes needed)"
    }
    Write-Host ""

    # ------------------------------------------------------------------------
    # STEP 5: Cleanup & Verification
    # ------------------------------------------------------------------------
    Write-Step -Step 5 -Total $totalSteps -Title "Cleanup & Verification"
    Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Status -Type OK -Message "Removed temporary installation files"

    $installedVersion = (& $destExe --version 2>$null) -replace 'azcopy version ', ''
    if (-not $installedVersion) { $installedVersion = "Unknown" }
    Write-Status -Type OK -Message "Verified executable (Version: $installedVersion)"

    # ------------------------------------------------------------------------
    # SUMMARY BOX
    # ------------------------------------------------------------------------
    Write-Host ""
    Write-Host "  ┌──────────────────────────────────────────────────────────┐" -ForegroundColor Green
    Write-Host "  │  ✔ INSTALLATION COMPLETE                                 │" -ForegroundColor Green
    Write-Host "  ├──────────────────────────────────────────────────────────┤" -ForegroundColor Green
    Write-Host ("  │  Version  : {0,-44} │" -f $installedVersion) -ForegroundColor Gray
    Write-Host ("  │  Location : {0,-44} │" -f $InstallDir) -ForegroundColor Gray
    Write-Host "  │  Note     : Restart open terminals to use 'azcopy'       │" -ForegroundColor DarkYellow
    Write-Host "  └──────────────────────────────────────────────────────────┘" -ForegroundColor Green
}
catch {
    Write-Host ""
    Write-Status -Type FAIL -Message $_.Exception.Message
    Write-Host ""
    Write-Host "  ┌──────────────────────────────────────────────────────────┐" -ForegroundColor Red
    Write-Host "  │  ✖ INSTALLATION FAILED                                   │" -ForegroundColor Red
    Write-Host "  └──────────────────────────────────────────────────────────┘" -ForegroundColor Red
}
finally {
    # Guarantee temp cleanup even if an error occurred mid-script
    if (Test-Path $TempDir) {
        Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ""
Write-Host "  Press [Enter] to exit..." -NoNewline -ForegroundColor DarkGray
$null = Read-Host