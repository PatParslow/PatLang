# Installs PatLang on Windows: the compiler and the interpreter, in a shallow
# clone of a release's tag. Read it before running it:
#
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-Version vX.Y.Z]
#       [-Remote github|csgitlab|URL] [-Route auto|download|compile|check]
#       [-Dir DIR] [-ReleaseUrl URL|DIR] [-BinDir DIR] [-Path]
#
# -Version     the release's tag; the newest vX.Y.Z tag on the remote by default
# -Remote      where to clone from: github (the default), csgitlab, or a git URL
# -Route       how to get the tools:
#                download  the release's binaries, each checked against the
#                          release's SHA256SUMS;
#                compile   built from the clone: bootstrap/ir_reader.py makes the
#                          first compiler from the compiler's IR, which builds the
#                          compiler, which builds the interpreter;
#                check     both, and the downloaded binaries must be the bytes
#                          the clone builds: they are the tagged source's;
#                auto      download when the release has binaries, else compile
#                          (the default)
# -Dir         the clone's directory, made new; .\patlang by default
# -ReleaseUrl  where the release's files are: a URL, or a directory holding
#              them; by default the remote's release of the tag
# -BinDir      writes a `patlang` command there (`patlang run FILE [ARGS]`,
#              `patlang build FILE OUT [FLAGS]`)
# -Path        -BinDir %LOCALAPPDATA%\PatLang\bin unless -BinDir is given, and
#              that directory added to your user PATH
#
# Before anything is built, when the clone's own install.ps1 differs from this
# one, that one runs instead: each release installs with its own script.
# Needs git; compile needs Python 3 (py or python). Exits 0 when the tools are
# installed and each built and ran a program; 1 otherwise, saying why.
param(
  [string]$Version = "",
  [string]$Remote = "github",
  [ValidateSet("auto", "download", "compile", "check")][string]$Route = "auto",
  [string]$Dir = "patlang",
  [string]$ReleaseUrl = "",
  [string]$BinDir = "",
  [switch]$Path,
  [switch]$UseClone
)
# native commands' errors are checked by their exit codes (under "Stop",
# Windows PowerShell 5.1 stops on anything a program writes to stderr)
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"

$GitHub = "https://github.com/PatParslow/PatLang"
$CsGitLab = "https://csgitlab.reading.ac.uk/patparslow/patlang"

function Fail([string]$why) {
  [Console]::Error.WriteLine("install.ps1: $why")
  exit 1
}

function Say([string]$what) {
  Write-Output "install.ps1: $what"
}

function Need([string]$name, [string]$why) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    Fail "$name is needed ($why) and is not on the PATH"
  }
}

# Runs a program, its output shown; whether it exited 0.
function Run([string]$exe, [string[]]$arguments) {
  & $exe @arguments | Out-Host
  return ($LASTEXITCODE -eq 0)
}

switch ($Remote) {
  "github" { $url = "$GitHub.git"; $site = "github" }
  "csgitlab" { $url = "$CsGitLab.git"; $site = "csgitlab" }
  default { $url = $Remote; $site = "" }
}
if ($Path -and $BinDir -eq "") {
  $BinDir = Join-Path $env:LOCALAPPDATA "PatLang\bin"
}

Need git "to clone the release"

# ---- the version ----

if ($Version -eq "") {
  Say "asking $url for its newest release"
  $tags = @(git ls-remote --tags --refs $url "v*" 2> $null | ForEach-Object { ($_ -split "refs/tags/")[1] } |
    Where-Object { $_ -match '^v\d+\.\d+\.\d+$' })
  if ($tags.Count -eq 0) { Fail "no vX.Y.Z tag found at $url" }
  $Version = ($tags | Sort-Object { [version]$_.Substring(1) } | Select-Object -Last 1)
}
Say "PatLang $Version"

# ---- the clone ----

if (-not $UseClone) {
  if ((Test-Path $Dir) -and @(Get-ChildItem -Force $Dir).Count -gt 0) {
    Fail "$Dir is there and not empty: give a new directory with -Dir"
  }
  Say "cloning $Version from $url into $Dir"
  git -c advice.detachedHead=false clone -q --depth 1 --branch $Version $url $Dir
  if ($LASTEXITCODE -ne 0) { Fail "git clone of $Version from $url failed" }
}
if (-not (Test-Path (Join-Path $Dir "self_hosting\v2"))) { Fail "$Dir does not hold PatLang's sources" }

# each release installs with its own script
$theirs = Join-Path $Dir "install.ps1"
if ((-not $UseClone) -and (Test-Path $theirs) -and
    ((Get-FileHash $PSCommandPath).Hash -ne (Get-FileHash $theirs).Hash)) {
  Say "$Version's own install.ps1 differs from this one; running it"
  $again = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $theirs, "-Version", $Version, "-Remote", $Remote,
    "-Route", $Route, "-Dir", $Dir, "-UseClone")
  if ($ReleaseUrl -ne "") { $again += @("-ReleaseUrl", $ReleaseUrl) }
  if ($BinDir -ne "") { $again += @("-BinDir", $BinDir) }
  if ($Path) { $again += "-Path" }
  & (Get-Process -Id $PID).Path @again
  exit $LASTEXITCODE
}

$root = (Resolve-Path $Dir).Path
$build = Join-Path $root "self_hosting\build"
New-Item -ItemType Directory -Force $build | Out-Null
$release = Join-Path $build "release"
$tools = @("v2.exe", "v2.exe.key", "v2_interp.exe")

# ---- download ----

if ($ReleaseUrl -eq "") {
  switch ($site) {
    "github" { $ReleaseUrl = "$GitHub/releases/download/$Version" }
    "csgitlab" { $ReleaseUrl = "$CsGitLab/-/releases/$Version/downloads" }
  }
}

# The release's file NAME into the directory INTO; whether it came.
function Fetch([string]$name, [string]$into) {
  try {
    if (Test-Path -PathType Container $ReleaseUrl) {
      Copy-Item -ErrorAction Stop (Join-Path $ReleaseUrl $name) (Join-Path $into $name)
    } else {
      Invoke-WebRequest -ErrorAction Stop -UseBasicParsing -Uri "$ReleaseUrl/$name" -OutFile (Join-Path $into $name)
    }
    return $true
  } catch {
    return $false
  }
}

# Whether a fetched SHA256SUMS is a list of checksums: a site that wants a
# sign-in (an internal GitLab project) answers with a page instead.
function Is-Sums([string]$file) {
  return [bool](Get-Content $file -ErrorAction SilentlyContinue | Where-Object { $_ -match '^[0-9a-fA-F]{64} [ *]?\S' })
}

if ($Route -eq "auto") {
  New-Item -ItemType Directory -Force $release | Out-Null
  if (($ReleaseUrl -ne "") -and (Fetch "SHA256SUMS" $release) -and (Is-Sums (Join-Path $release "SHA256SUMS"))) {
    $Route = "download"
  } else {
    Say "$Version's release has no binaries$(if ($ReleaseUrl -ne '') { " at $ReleaseUrl" }): building them"
    $Route = "compile"
  }
}

# Fetches the release's binaries into build\release and checks each against
# SHA256SUMS: a file missing, unlisted or different stops the install there.
function Download {
  if ($ReleaseUrl -eq "") { Fail "no release to download from: give -ReleaseUrl" }
  if (Test-Path $release) { Remove-Item -Recurse -Force $release }
  New-Item -ItemType Directory -Force $release | Out-Null
  Say "downloading from $ReleaseUrl"
  if (-not (Fetch "SHA256SUMS" $release)) { Fail "$ReleaseUrl has no SHA256SUMS: try -Route compile" }
  if (-not (Is-Sums (Join-Path $release "SHA256SUMS"))) {
    Fail "$ReleaseUrl/SHA256SUMS is not a list of checksums (a site asking you to sign in sends a page instead): try -Route compile"
  }
  $sums = @{}
  foreach ($line in Get-Content (Join-Path $release "SHA256SUMS")) {
    $parts = $line -split '\s+', 2
    if ($parts.Count -eq 2) { $sums[$parts[1].TrimStart("*")] = $parts[0].ToLower() }
  }
  foreach ($f in $tools) {
    if (-not (Fetch $f $release)) { Fail "$ReleaseUrl has no $f" }
    if (-not $sums.ContainsKey($f)) { Fail "SHA256SUMS does not list $f" }
    $got = (Get-FileHash -Algorithm SHA256 (Join-Path $release $f)).Hash.ToLower()
    if ($got -ne $sums[$f]) { Fail "$f does not match SHA256SUMS (it gives $($sums[$f]), the file $got): nothing installed" }
    Say "$f matches SHA256SUMS"
  }
}

# Builds the tools from the clone into build\.
function Compile {
  if (Get-Command py -ErrorAction SilentlyContinue) { $python = @("py", "-3") }
  elseif (Get-Command python -ErrorAction SilentlyContinue) { $python = @("python") }
  else { Fail "Python 3 is needed (py or python) to build the first compiler from bootstrap\v2_compiler.ir, and is not on the PATH" }
  $workers = "" + [Math]::Max(1, [Environment]::ProcessorCount - 2)
  Push-Location $root
  try {
    Say "the first compiler, from bootstrap\v2_compiler.ir"
    $reader = @($python | Select-Object -Skip 1) + @("-I", "bootstrap/ir_reader.py", "bootstrap/v2_compiler.ir", "self_hosting/build/v2_read.exe")
    if (-not (Run $python[0] $reader)) { Fail "bootstrap\ir_reader.py failed" }
    Say "that compiler builds the compiler (ten minutes or so)"
    if (-not (Run ".\self_hosting\build\v2_read.exe" @("self_hosting/v2/compile.patlang", "self_hosting/build/v2.exe", "--workers", $workers))) {
      Fail "the first compiler could not build the compiler"
    }
    Remove-Item -Force ".\self_hosting\build\v2_read.exe*"
    Say "the compiler builds the interpreter (a few minutes)"
    if (-not (Run ".\self_hosting\build\v2.exe" @("self_hosting/v2/interp.patlang", "self_hosting/build/v2_interp.exe", "--workers", $workers))) {
      Fail "the compiler could not build the interpreter"
    }
  } finally {
    Pop-Location
  }
}

switch ($Route) {
  "download" {
    Download
    foreach ($f in $tools) { Copy-Item -Force (Join-Path $release $f) (Join-Path $build $f) }
  }
  "compile" { Compile }
  "check" {
    Download
    Compile
    foreach ($f in $tools) {
      if ((Get-FileHash (Join-Path $release $f)).Hash -eq (Get-FileHash (Join-Path $build $f)).Hash) {
        Say "${f}: the release's and the one built from $Version are the same bytes"
      } else {
        Fail "${f}: the release's differs from the one built from $Version's source"
      }
    }
  }
}

# ---- each tool builds or runs a program ----

Push-Location $root
try {
  $hello = Join-Path $build "install_hello.patlang"
  [IO.File]::WriteAllText($hello, "print(`"PatLang $Version runs: `" + (6 * 7))`n")
  $out = & (Join-Path $build "v2_interp.exe") $hello
  if ($LASTEXITCODE -ne 0) { Fail "the interpreter could not run a program" }
  Write-Output "interpreted: $out"
  Say "the compiler builds a program; the first build fills its cache (minutes)"
  & (Join-Path $build "v2.exe") $hello (Join-Path $build "install_hello.exe") | Out-Null
  if ($LASTEXITCODE -ne 0) { Fail "the compiler could not build a program" }
  $out = & (Join-Path $build "install_hello.exe")
  if ($LASTEXITCODE -ne 0) { Fail "the compiled program did not run" }
  Write-Output "compiled:    $out"
} finally {
  Pop-Location
}

# ---- the patlang command ----

if ($BinDir -ne "") {
  New-Item -ItemType Directory -Force $BinDir | Out-Null
  $cmd = @"
@echo off
rem PatLang $Version, installed in $root by install.ps1
setlocal
for /f "tokens=1,* delims= " %%a in ("%*") do set "rest=%%b"
if /i "%~1"=="run" goto run
if /i "%~1"=="build" goto build
echo usage: patlang run FILE [ARGS...] ^| patlang build FILE OUT [FLAGS...] 1>&2
exit /b 2
:run
"$build\v2_interp.exe" %rest%
exit /b %errorlevel%
:build
"$build\v2.exe" %rest%
exit /b %errorlevel%
"@
  [IO.File]::WriteAllText((Join-Path $BinDir "patlang.cmd"), $cmd.Replace("`n", "`r`n").Replace("`r`r`n", "`r`n"))
  Say "wrote $(Join-Path $BinDir 'patlang.cmd')"
  if ($Path) {
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if (($userPath -split ";") -notcontains $BinDir) {
      [Environment]::SetEnvironmentVariable("Path", ($userPath.TrimEnd(";") + ";" + $BinDir).TrimStart(";"), "User")
      Say "added $BinDir to your user PATH (new terminals see it)"
    }
  } elseif ((($env:Path -split ";") -notcontains $BinDir)) {
    Say "$BinDir is not on your PATH; add it (or use -Path) to use patlang by name"
  }
}

Say "PatLang $Version is installed in $root"
