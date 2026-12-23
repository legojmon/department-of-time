<#
.SYNOPSIS
    Development commands for Department of Time.

.DESCRIPTION
    Commands:
      import   Import assets and build the script class cache (needed after a fresh clone;
               the other commands run it themselves when files changed since the last import).
      check    Compile every script with warnings as errors, validate res://data, and check
               that every scene and resource has a UID.
      test     gdUnit4 suites under game/tests/unit and game/tests/integration. Headless by
               default; -Windowed runs them in a window so input-event tests run as well.
      smoke    Headless smoke scene res://tests/smoke/skeleton_smoke.tscn.
      capture  Screenshot of the game (title screen, or -Start <stage id>) or of a single
               scene (-Scene <res path>) through the capture harness. Needs a GPU. Fails
               unless the image is exactly -Resolution: a window larger than the screen's
               work area is shrunk by the system, so use -Fullscreen for 1920x1080 on a
               1080p screen.
      bake     Lightmap bake through tools/bake/bake.ps1 (provided by the rendering module).
      export   Windows build into build/windows/: -Mode release or debug (needs export
               templates, see tools/setup.ps1 -Templates) or -Mode pack (.pck only).
      lint     gdformat --check and gdlint on game/ (tools from tools/setup.ps1).
      all      lint, import, check, smoke, test; stops at the first failure.

    Every Godot run has a timeout; on expiry the process tree is killed and the command
    fails with exit code 124. Godot exits 0 even after script errors, so each command
    decides from its own exit-code contract and, where there is none, from the log.
    Logs: build/logs/<step>.log. Test reports: build/reports/. Captures: build/captures/.
    The Godot binary is $env:GODOT_BIN when set, else .tools/godot (tools/setup.ps1).
    Exit code 0 on success, otherwise the failing step's exit code (1 when it had none).

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\dev.ps1 all

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\dev.ps1 capture -Start edu_01
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('import', 'check', 'test', 'smoke', 'capture', 'bake', 'export', 'lint', 'all')]
    [string] $Command,

    # test: run in a window so simulated input events are delivered.
    [switch] $Windowed,

    # capture: res:// scene rendered by the capture harness. Empty captures the game.
    [string] $Scene = '',

    # capture: stage id passed to the game as --start. Empty captures the title screen.
    [string] $Start = '',

    # capture: output PNG. Default build/captures/<scene, stage or "title">.png.
    [string] $Out = '',

    # capture: frames to wait before the screenshot (at a fixed 60 frames per second).
    [ValidateRange(1, 6000)]
    [int] $Frames = 30,

    # capture: image size. The default fits the work area of a 1080p screen.
    [ValidatePattern('^\d+x\d+$')]
    [string] $Resolution = '1600x900',

    # capture: render fullscreen (the screen must have exactly -Resolution pixels).
    [switch] $Fullscreen,

    # export: release or debug executable, or the data pack alone.
    [ValidateSet('release', 'debug', 'pack')]
    [string] $Mode = 'release',

    # bake: arguments passed through to tools/bake/bake.ps1.
    [string[]] $BakeArgs = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$GameDir = Join-Path $RepoRoot 'game'
$BuildDir = Join-Path $RepoRoot 'build'
$LogDir = Join-Path $BuildDir 'logs'
$ReportDir = Join-Path $BuildDir 'reports'
$CaptureDir = Join-Path $BuildDir 'captures'
$ExportDir = Join-Path $BuildDir 'windows'
$ImportStamp = Join-Path $GameDir '.godot\dev_import.stamp'
$VenvScripts = Join-Path $RepoRoot '.tools\venv\Scripts'
$TemplatesDir = Join-Path $env:APPDATA 'Godot\export_templates\4.8.stable'
$ExportPreset = 'Windows Desktop'
$GodotExe = $env:GODOT_BIN
if ([string]::IsNullOrEmpty($GodotExe)) {
    $GodotExe = Join-Path $RepoRoot '.tools\godot\Godot_v4.8-stable_win64_console.exe'
}

$TimeoutExit = 124
$GdUnitExitCodes = @{
    100 = 'test failures'
    101 = 'passed with warnings (for example orphan nodes)'
    103 = 'headless mode refused'
    104 = 'Godot version not supported'
    105 = 'script errors in test suites'
    124 = 'timed out'
}


function Write-Step([string] $Message) {
    Write-Host "== $Message" -ForegroundColor Cyan
}


function Write-Failure([string] $Message) {
    Write-Host "FAIL $Message" -ForegroundColor Red
}


# Quotes one argument for the Windows command line (CommandLineToArgvW rules).
function ConvertTo-ProcessArgument([string] $Value) {
    if ($Value -ne '' -and $Value -notmatch '[\s"]') {
        return $Value
    }
    $escaped = $Value -replace '(\\*)"', '$1$1\"'
    $escaped = $escaped -replace '(\\+)$', '$1$1'
    return '"' + $escaped + '"'
}


function ConvertTo-GodotPath([string] $Path) {
    return $Path.Replace('\', '/')
}


# Kills a process and every process it started (the console wrapper starts the editor binary).
function Stop-ProcessTree([int] $ProcessId) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & taskkill.exe /PID $ProcessId /T /F 2>&1 | Out-Null
    $ErrorActionPreference = $previous
}


# Runs Godot with a timeout. Output streams to the console and is written to
# build/logs/<Name>.log. Returns the exit code, or 124 when the run timed out.
function Invoke-Godot([string] $Name, [string[]] $Arguments, [int] $TimeoutSeconds) {
    if (-not (Test-Path -LiteralPath $GodotExe)) {
        throw "Godot not found at $GodotExe. Run tools\setup.ps1 or set GODOT_BIN."
    }
    New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
    $log = Join-Path $LogDir "$Name.log"
    Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    $all = @('--log-file', (ConvertTo-GodotPath $log)) + $Arguments
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $GodotExe
    $info.Arguments = ($all | ForEach-Object { ConvertTo-ProcessArgument $_ }) -join ' '
    $info.WorkingDirectory = $RepoRoot
    $info.UseShellExecute = $false
    Write-Host "> godot $($info.Arguments)" -ForegroundColor DarkGray
    if ($all -notcontains '--headless') {
        # On a desktop of its own: no window, no focus, no task bar button on the owner's screen.
        . (Join-Path $PSScriptRoot 'hidden.ps1')
        $code = Invoke-Hidden $GodotExe $all $TimeoutSeconds
        if ($code -eq $TimeoutExit) {
            Write-Failure "$Name timed out after $TimeoutSeconds s"
        }
        return $code
    }
    $process = [System.Diagnostics.Process]::Start($info)
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Failure "$Name timed out after $TimeoutSeconds s; killing the process tree"
        Stop-ProcessTree $process.Id
        $process.WaitForExit()
        return $TimeoutExit
    }
    return $process.ExitCode
}


# Returns the pixel size of a PNG file as 'WIDTHxHEIGHT' (from its IHDR chunk).
function Get-PngSize([string] $Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $header = New-Object byte[] 24
        [void] $stream.Read($header, 0, 24)
    }
    finally {
        $stream.Dispose()
    }
    $width = ([int] $header[16] -shl 24) -bor ([int] $header[17] -shl 16) -bor ([int] $header[18] -shl 8) -bor [int] $header[19]
    $height = ([int] $header[20] -shl 24) -bor ([int] $header[21] -shl 16) -bor ([int] $header[22] -shl 8) -bor [int] $header[23]
    return "${width}x${height}"
}


# Returns the engine and script error lines of a Godot log.
function Get-LoggedErrors([string] $Name) {
    $log = Join-Path $LogDir "$Name.log"
    if (-not (Test-Path -LiteralPath $log)) {
        return @("log file $log was not written")
    }
    return @(Get-Content -LiteralPath $log -Encoding UTF8 | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR):' })
}


# Succeeds when the exit code is 0 and, with -CleanLog, the log has no error lines.
function Test-GodotStep([string] $Name, [int] $ExitCode, [switch] $CleanLog) {
    if ($ExitCode -ne 0) {
        Write-Failure "$Name exited with $ExitCode"
        return $false
    }
    if ($CleanLog) {
        # @() because PowerShell returns an empty array from a function as $null.
        $errors = @(Get-LoggedErrors $Name)
        if ($errors.Count -gt 0) {
            Write-Failure "$Name logged $($errors.Count) error line(s):"
            $errors | ForEach-Object { Write-Host "   $_" -ForegroundColor Red }
            return $false
        }
    }
    Write-Host "ok   $Name" -ForegroundColor Green
    return $true
}


# True when every game/loc/*.csv has the <name>.<locale>.translation the import generates
# for each locale column of its header. The files are gitignored, so a clean tree, a
# checkout that adds a CSV or a deleted file leaves some missing.
function Test-TranslationsBuilt {
    $locDir = Join-Path $GameDir 'loc'
    $tables = @(Get-ChildItem -LiteralPath $locDir -Filter '*.csv' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -eq '.csv' })
    foreach ($table in $tables) {
        $header = Get-Content -LiteralPath $table.FullName -TotalCount 1 -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($header)) {
            continue
        }
        # The first column holds the keys; columns starting with "_" are not imported.
        $locales = @($header.Split(',') | Select-Object -Skip 1 |
            ForEach-Object { $_.Trim().Trim('"') } |
            Where-Object { $_ -ne '' -and -not $_.StartsWith('_') })
        foreach ($locale in $locales) {
            $translation = Join-Path $locDir ('{0}.{1}.translation' -f $table.BaseName, $locale)
            if (-not (Test-Path -LiteralPath $translation)) {
                return $false
            }
        }
    }
    return $true
}


function Invoke-Import {
    Write-Step 'import'
    $arguments = @('--headless', '--path', $GameDir, '--import')
    $hasCache = Test-Path -LiteralPath (Join-Path $GameDir '.godot')
    $hasTranslations = Test-TranslationsBuilt
    if (-not ($hasCache -and $hasTranslations)) {
        # First import of a fresh clone (or of a tree without the generated translations):
        # project settings name the .translation files that this import generates from
        # loc/*.csv, so this pass logs load errors for them. A second pass starts from a built
        # cache and must be clean (architecture.md section 18.1, step 2).
        $code = Invoke-Godot 'import_first' $arguments 600
        if (-not (Test-GodotStep 'import_first' $code)) {
            return $code
        }
    }
    $code = Invoke-Godot 'import' $arguments 600
    if (-not (Test-GodotStep 'import' $code -CleanLog)) {
        return [Math]::Max($code, 1)
    }
    Set-Content -LiteralPath $ImportStamp -Value (Get-Date -Format o) -Encoding ASCII
    return 0
}


# Imports when no import has run yet, any project file changed since the last one, or a
# generated translation (game/loc/*.translation, gitignored) is missing.
function Update-Import {
    if ((Test-Path -LiteralPath $ImportStamp) -and (Test-TranslationsBuilt)) {
        $stamp = (Get-Item -LiteralPath $ImportStamp).LastWriteTimeUtc
        $godotDir = Join-Path $GameDir '.godot'
        $changed = Get-ChildItem -LiteralPath $GameDir -Recurse -File |
            Where-Object { -not $_.FullName.StartsWith($godotDir) -and $_.LastWriteTimeUtc -gt $stamp } |
            Select-Object -First 1
        if ($null -eq $changed) {
            return 0
        }
    }
    return Invoke-Import
}


function Invoke-Check {
    $code = Update-Import
    if ($code -ne 0) {
        return $code
    }
    $steps = @(
        @{ Name = 'check_scripts'; Arguments = @('-s', 'res://tools/ci/check_scripts.gd') },
        @{ Name = 'validate_data'; Arguments = @('-s', 'res://tools/ci/validate_data.gd') },
        @{ Name = 'assign_uids'; Arguments = @('-s', 'res://tools/ci/assign_uids.gd', '--', '--check') }
    )
    foreach ($step in $steps) {
        Write-Step $step.Name
        $code = Invoke-Godot $step.Name (@('--headless', '--path', $GameDir) + $step.Arguments) 300
        if (-not (Test-GodotStep $step.Name $code -CleanLog)) {
            return [Math]::Max($code, 1)
        }
    }
    return 0
}


function Invoke-Test {
    $code = Update-Import
    if ($code -ne 0) {
        return $code
    }
    $name = if ($Windowed) { 'test_windowed' } else { 'test' }
    Write-Step "gdUnit4 ($name)"
    $arguments = @('--path', $GameDir)
    if ($Windowed) {
        $arguments += @('--rendering-driver', 'vulkan')
    }
    else {
        $arguments += @('--headless')
    }
    # --remote-debug to a closed port keeps a parse error from opening the interactive debugger.
    $arguments += @(
        '-s', '-d', '--remote-debug', 'tcp://127.0.0.1:0', 'res://addons/gdUnit4/bin/GdUnitCmdTool.gd',
        '-c', '-a', 'res://tests/unit', '-a', 'res://tests/integration',
        '-rd', (ConvertTo-GodotPath (Join-Path $ReportDir $name)), '-rc', '5'
    )
    if (-not $Windowed) {
        $arguments += @('--ignoreHeadlessMode')
    }
    $code = Invoke-Godot $name $arguments 900
    if ($code -ne 0 -and $GdUnitExitCodes.ContainsKey($code)) {
        Write-Failure "gdUnit4: $($GdUnitExitCodes[$code])"
    }
    if (-not (Test-GodotStep $name $code)) {
        return $code
    }
    return 0
}


function Invoke-Smoke {
    $code = Update-Import
    if ($code -ne 0) {
        return $code
    }
    Write-Step 'smoke'
    $code = Invoke-Godot 'smoke' @('--headless', '--fixed-fps', '60', '--path', $GameDir, 'res://tests/smoke/skeleton_smoke.tscn') 300
    if (-not (Test-GodotStep 'smoke' $code)) {
        return $code
    }
    return 0
}


function Invoke-Capture {
    $code = Update-Import
    if ($code -ne 0) {
        return $code
    }
    $name = 'title'
    if ($Scene -ne '') {
        $name = [IO.Path]::GetFileNameWithoutExtension($Scene)
    }
    elseif ($Start -ne '') {
        $name = $Start
    }
    $target = Join-Path $CaptureDir "$name.png"
    if ($Out -ne '') {
        $target = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
    $godotTarget = ConvertTo-GodotPath $target
    $arguments = @(
        '--path', $GameDir, '--rendering-driver', 'vulkan', '--resolution', $Resolution,
        '--fixed-fps', '60', '--disable-vsync'
    )
    if ($Fullscreen) {
        $arguments += @('--fullscreen')
    }
    if ($Scene -ne '') {
        $arguments += @('res://tools/capture/capture.tscn', '--', "--scene=$Scene", "--out=$godotTarget", "--frames=$Frames")
    }
    else {
        $arguments += @('--')
        if ($Start -ne '') {
            $arguments += @("--start=$Start")
        }
        $arguments += @("--capture=$godotTarget", "--capture-frame=$Frames")
    }
    Write-Step "capture $name"
    $code = Invoke-Godot "capture_$name" $arguments 180
    if (-not (Test-GodotStep "capture_$name" $code)) {
        return $code
    }
    if (-not (Test-Path -LiteralPath $target)) {
        Write-Failure "capture reported success but $target does not exist"
        return 1
    }
    $size = Get-PngSize $target
    if ($size -ne $Resolution) {
        Write-Failure "$target is $size, not ${Resolution}: the screen shrank the window. Use a smaller -Resolution, or -Fullscreen on a screen of that size."
        return 1
    }
    Write-Host "saved $target ($size)"
    return 0
}


function Invoke-Bake {
    $driver = Join-Path $PSScriptRoot 'bake\bake.ps1'
    if (-not (Test-Path -LiteralPath $driver)) {
        Write-Failure 'tools\bake\bake.ps1 does not exist yet. The lightmap bake driver is part of the rendering module (docs/tech/CONTRACTS.md section 7).'
        return 1
    }
    Write-Step 'bake'
    & $driver @BakeArgs | Out-Host
    return $LASTEXITCODE
}


function Invoke-Export {
    $code = Update-Import
    if ($code -ne 0) {
        return $code
    }
    New-Item -ItemType Directory -Force -Path $ExportDir | Out-Null
    $started = Get-Date
    if ($Mode -eq 'pack') {
        $outputs = @(Join-Path $ExportDir 'DepartmentOfTime.pck')
        $arguments = @('--headless', '--path', $GameDir, '--export-pack', $ExportPreset, (ConvertTo-GodotPath $outputs[0]))
    }
    else {
        $template = Join-Path $TemplatesDir "windows_$($Mode)_x86_64.exe"
        if (-not (Test-Path -LiteralPath $template)) {
            Write-Failure "export template $template is missing. Install it with: tools\setup.ps1 -Templates"
            return 1
        }
        $exe = Join-Path $ExportDir 'DepartmentOfTime.exe'
        $outputs = @($exe, [IO.Path]::ChangeExtension($exe, '.pck'))
        $arguments = @('--headless', '--path', $GameDir, "--export-$Mode", $ExportPreset, (ConvertTo-GodotPath $exe))
    }
    Write-Step "export ($Mode)"
    $code = Invoke-Godot "export_$Mode" $arguments 1800
    if (-not (Test-GodotStep "export_$Mode" $code -CleanLog)) {
        return [Math]::Max($code, 1)
    }
    foreach ($output in $outputs) {
        if (-not (Test-Path -LiteralPath $output) -or (Get-Item -LiteralPath $output).LastWriteTime -lt $started) {
            Write-Failure "export did not write $output"
            return 1
        }
        Write-Host "wrote $output"
    }
    return 0
}


# Runs a native tool from the repository root and returns its exit code.
function Invoke-Tool([string] $FilePath, [string[]] $Arguments) {
    if (-not (Test-Path -LiteralPath $FilePath)) {
        throw "$FilePath not found. Run tools\setup.ps1 to create the Python environment."
    }
    Write-Host "> $([IO.Path]::GetFileNameWithoutExtension($FilePath)) $($Arguments -join ' ')" -ForegroundColor DarkGray
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    Push-Location $RepoRoot
    try {
        & $FilePath @Arguments | Out-Host
        return $LASTEXITCODE
    }
    finally {
        Pop-Location
        $ErrorActionPreference = $previous
    }
}


function Invoke-Lint {
    Write-Step 'lint'
    $format = Invoke-Tool (Join-Path $VenvScripts 'gdformat.exe') @('--check', 'game')
    $lint = Invoke-Tool (Join-Path $VenvScripts 'gdlint.exe') @('game')
    if ($format -ne 0) {
        Write-Failure "gdformat --check exited with $format (run: .tools\venv\Scripts\gdformat.exe game)"
    }
    if ($lint -ne 0) {
        Write-Failure "gdlint exited with $lint"
    }
    if ($format -ne 0 -or $lint -ne 0) {
        return 1
    }
    Write-Host 'ok   lint' -ForegroundColor Green
    return 0
}


function Invoke-All {
    $steps = [ordered] @{
        lint = { Invoke-Lint }
        import = { Invoke-Import }
        check = { Invoke-Check }
        smoke = { Invoke-Smoke }
        test = { Invoke-Test }
    }
    $passed = @()
    foreach ($name in $steps.Keys) {
        $code = & $steps[$name]
        if ($code -ne 0) {
            Write-Failure "all: '$name' failed (exit $code); passed before it: $($passed -join ', ')"
            return $code
        }
        $passed += $name
    }
    Write-Host "all passed: $($passed -join ', ')" -ForegroundColor Green
    return 0
}


try {
    $exitCode = switch ($Command) {
        'import' { Invoke-Import }
        'check' { Invoke-Check }
        'test' { Invoke-Test }
        'smoke' { Invoke-Smoke }
        'capture' { Invoke-Capture }
        'bake' { Invoke-Bake }
        'export' { Invoke-Export }
        'lint' { Invoke-Lint }
        'all' { Invoke-All }
    }
}
catch {
    Write-Failure "dev.ps1 ${Command}: $($_.Exception.Message)"
    $exitCode = 1
}
exit [int] $exitCode
