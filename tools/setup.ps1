<#
.SYNOPSIS
    Installs the pinned development tools into .tools/ (outside the Godot project).

.DESCRIPTION
    1. Godot 4.8-stable (standard build, win64) from the official GitHub release into
       .tools/godot/. The archive's SHA-256 is checked before anything is extracted.
    2. With -Templates, the 4.8-stable export templates (1.3 GB) into
       %APPDATA%\Godot\export_templates\4.8.stable\, also checked by SHA-256.
    3. A Python virtual environment in .tools/venv with tools/requirements-dev.txt
       (gdformat and gdlint).
    Steps whose result is already in place are skipped unless -Force is given.
    Exit code 0 on success, 1 on any failure.

.PARAMETER Templates
    Also install the export templates (needed for tools/dev.ps1 export -Mode release|debug).

.PARAMETER GodotArchive
    Install Godot from a local copy of Godot_v4.8-stable_win64.exe.zip instead of downloading
    it. The SHA-256 is checked all the same.

.PARAMETER TemplatesArchive
    Install the templates from a local copy of Godot_v4.8-stable_export_templates.tpz.

.PARAMETER SkipPython
    Do not create or update the Python environment.

.PARAMETER Force
    Reinstall even when the tool is already present.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup.ps1 -Templates
#>
[CmdletBinding()]
param(
    [switch] $Templates,
    [string] $GodotArchive = '',
    [string] $TemplatesArchive = '',
    [switch] $SkipPython,
    [switch] $Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# The progress bar makes Invoke-WebRequest many times slower in Windows PowerShell 5.1.
$ProgressPreference = 'SilentlyContinue'

$ReleaseUrl = 'https://github.com/godotengine/godot/releases/download/4.8-stable'
$GodotBuild = '4.8.stable.official.6b1d9928d'
$GodotZipName = 'Godot_v4.8-stable_win64.exe.zip'
$GodotZipSha256 = 'a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001'
$TemplatesName = 'Godot_v4.8-stable_export_templates.tpz'
$TemplatesSha256 = 'b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78'
$TemplatesVersionDir = '4.8.stable'
$MinimumPython = [Version] '3.11'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$ToolsDir = Join-Path $RepoRoot '.tools'
$GodotDir = Join-Path $ToolsDir 'godot'
$GodotConsole = Join-Path $GodotDir 'Godot_v4.8-stable_win64_console.exe'
$VenvDir = Join-Path $ToolsDir 'venv'
$VenvPython = Join-Path $VenvDir 'Scripts\python.exe'
$Requirements = Join-Path $PSScriptRoot 'requirements-dev.txt'


function Write-Step([string] $Message) {
    Write-Host "== $Message" -ForegroundColor Cyan
}


# Runs a native program and returns its exit code and output lines. Windows PowerShell 5.1
# turns stderr lines of native programs into errors when $ErrorActionPreference is Stop.
function Invoke-Native([string] $FilePath, [string[]] $Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $FilePath @Arguments 2>&1 | ForEach-Object { "$_" }
        return [pscustomobject] @{ ExitCode = $LASTEXITCODE; Output = @($output) }
    }
    finally {
        $ErrorActionPreference = $previous
    }
}


function Get-Sha256([string] $Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}


function Assert-Sha256([string] $Path, [string] $Expected) {
    $actual = Get-Sha256 $Path
    if ($actual -ne $Expected) {
        throw "SHA-256 mismatch for ${Path}: expected $Expected, got $actual"
    }
    Write-Host "   sha256 ok: $actual"
}


function Save-Download([string] $Url, [string] $Destination) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
    $partial = "$Destination.part"
    Write-Host "   downloading $Url"
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if ($null -ne $curl) {
        $result = Invoke-Native $curl.Source @('--fail', '--location', '--silent', '--show-error', '--output', $partial, $Url)
        if ($result.ExitCode -ne 0) {
            throw "download failed (curl exit $($result.ExitCode)): $($result.Output -join ' ')"
        }
    }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing
    }
    Move-Item -LiteralPath $partial -Destination $Destination -Force
}


# Extracts the entries of $Archive whose names start with $Prefix into $Destination,
# overwriting existing files. Entries that would land outside $Destination are refused.
function Expand-ZipEntries([string] $Archive, [string] $Destination, [string] $Prefix = '') {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    $root = [IO.Path]::GetFullPath($Destination).TrimEnd('\') + '\'
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $count = 0
        foreach ($entry in $zip.Entries) {
            if (-not $entry.FullName.StartsWith($Prefix) -or $entry.FullName.EndsWith('/')) {
                continue
            }
            $relative = $entry.FullName.Substring($Prefix.Length)
            $target = [IO.Path]::GetFullPath((Join-Path $Destination $relative))
            if (-not $target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
                throw "archive entry escapes the destination: $($entry.FullName)"
            }
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
            $count += 1
        }
        Write-Host "   extracted $count files to $Destination"
    }
    finally {
        $zip.Dispose()
    }
}


function Test-GodotInstalled {
    if (-not (Test-Path -LiteralPath $GodotConsole)) {
        return $false
    }
    $result = Invoke-Native $GodotConsole @('--version')
    return ($result.ExitCode -eq 0) -and (($result.Output -join "`n").Contains($GodotBuild))
}


function Install-Godot {
    Write-Step "Godot $GodotBuild"
    if (-not $Force -and (Test-GodotInstalled)) {
        Write-Host "   already installed: $GodotConsole"
        return
    }
    $archive = $GodotArchive
    if ($archive -eq '') {
        $archive = Join-Path $GodotDir $GodotZipName
        if ($Force -or -not (Test-Path -LiteralPath $archive) -or (Get-Sha256 $archive) -ne $GodotZipSha256) {
            Save-Download "$ReleaseUrl/$GodotZipName" $archive
        }
    }
    Assert-Sha256 $archive $GodotZipSha256
    Expand-ZipEntries $archive $GodotDir
    if (-not (Test-GodotInstalled)) {
        throw "Godot was extracted but '$GodotConsole --version' does not report $GodotBuild"
    }
    Write-Host "   installed: $GodotConsole"
}


function Install-Templates {
    $destination = Join-Path $env:APPDATA "Godot\export_templates\$TemplatesVersionDir"
    Write-Step "Export templates $TemplatesVersionDir"
    $marker = Join-Path $destination 'windows_release_x86_64.exe'
    if (-not $Force -and (Test-Path -LiteralPath $marker)) {
        Write-Host "   already installed: $destination"
        return
    }
    $archive = $TemplatesArchive
    if ($archive -eq '') {
        $archive = Join-Path $ToolsDir $TemplatesName
        if ($Force -or -not (Test-Path -LiteralPath $archive) -or (Get-Sha256 $archive) -ne $TemplatesSha256) {
            Save-Download "$ReleaseUrl/$TemplatesName" $archive
        }
    }
    Assert-Sha256 $archive $TemplatesSha256
    Expand-ZipEntries $archive $destination 'templates/'
    if (-not (Test-Path -LiteralPath $marker)) {
        throw "templates were extracted but $marker is missing"
    }
}


# Returns the command and leading arguments of a Python 3.11+ interpreter on PATH.
function Find-Python {
    $candidates = @(
        [pscustomobject] @{ Command = 'python'; Prefix = @() },
        [pscustomobject] @{ Command = 'py'; Prefix = @('-3') }
    )
    # No double quotes in the code: Windows PowerShell 5.1 drops them from native arguments.
    $probe = "import sys; print('.'.join(map(str, sys.version_info[:2])))"
    foreach ($candidate in $candidates) {
        if ($null -eq (Get-Command $candidate.Command -ErrorAction SilentlyContinue)) {
            continue
        }
        $result = Invoke-Native $candidate.Command ($candidate.Prefix + @('-c', $probe))
        if ($result.ExitCode -eq 0 -and [Version] ($result.Output | Select-Object -Last 1) -ge $MinimumPython) {
            return $candidate
        }
    }
    throw "Python $MinimumPython or newer was not found on PATH"
}


function Install-PythonTools {
    Write-Step 'Python environment (.tools/venv)'
    if ($Force -or -not (Test-Path -LiteralPath $VenvPython)) {
        $python = Find-Python
        $result = Invoke-Native $python.Command ($python.Prefix + @('-m', 'venv', '--clear', $VenvDir))
        if ($result.ExitCode -ne 0) {
            throw "creating the virtual environment failed: $($result.Output -join ' ')"
        }
    }
    $result = Invoke-Native $VenvPython @('-m', 'pip', 'install', '--disable-pip-version-check', '--quiet', '-r', $Requirements)
    if ($result.ExitCode -ne 0) {
        throw "pip install failed: $($result.Output -join "`n")"
    }
    $result = Invoke-Native (Join-Path $VenvDir 'Scripts\gdformat.exe') @('--version')
    Write-Host "   gdformat $($result.Output -join ' ')"
}


function Test-GitLfs {
    Write-Step 'Git LFS'
    $git = Get-Command 'git' -ErrorAction SilentlyContinue
    $result = if ($null -ne $git) { Invoke-Native $git.Source @('lfs', 'version') } else { $null }
    if ($null -eq $result -or $result.ExitCode -ne 0) {
        Write-Warning 'git-lfs is not installed. Binary assets are stored with Git LFS: install it, then run "git lfs install" and "git lfs pull".'
        return
    }
    Write-Host "   $($result.Output -join ' ')"
}


try {
    Install-Godot
    if ($Templates) {
        Install-Templates
    }
    if (-not $SkipPython) {
        Install-PythonTools
    }
    Test-GitLfs
    Write-Host ''
    Write-Host 'Setup complete. Next: powershell -NoProfile -ExecutionPolicy Bypass -File tools\dev.ps1 all' -ForegroundColor Green
    exit 0
}
catch {
    Write-Host "setup.ps1: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
