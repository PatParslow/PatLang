#!/usr/bin/env bash
# Tests install.sh (on Linux, under WSL) or install.ps1 (on Windows) against a
# local remote and a local release (GitHub #287 step 3). From the repository
# root, in Git Bash:
#
#   bash tools/test_install.sh linux|windows
#
# Given a git remote holding the working tree (git stash create: its tracked
# files as they are now) under the tags v9.9.9, v10.0.0 and v2.0.0, and a
# release folder holding the gated binaries with their SHA256SUMS:
# 1. an older copy of the script, given no version, installs v10.0.0 (the
#    newest by version, not by spelling), runs the clone's own script for it,
#    downloads and checks the binaries, builds and runs a program with each,
#    and writes a patlang command that runs a program;
# 2. a release whose interpreter has one byte changed stops the install,
#    saying it does not match SHA256SUMS, with no interpreter put in place;
# 3. the check route downloads the binaries, builds them from the tag, and
#    finds them the same bytes.
# Prints "tests: N passed, M failed", and exits 1 when any failed.
set -u
cd "$(dirname "$0")/.."
platform=${1:-}
case "$platform" in
  linux) tools="v2_linux v2_linux.key v2_interp_linux" ;;
  windows) tools="v2.exe v2.exe.key v2_interp.exe" ;;
  *) echo "usage: bash tools/test_install.sh linux|windows" >&2; exit 2 ;;
esac
repo=$(pwd)
base=${PATLANG_SPEC_OUT:-$repo/self_hosting/build}
t=$(cd "$base" && pwd)/install_$platform
rm -rf "$t"
mkdir -p "$t"
passed=0
failed=0

check() {
  if [ "$2" = yes ]; then
    echo "pass: $1"
    passed=$((passed + 1))
  else
    echo "FAIL: $1"
    failed=$((failed + 1))
  fi
}

# has TEXT FILE: yes when the file holds the text
has() {
  if grep -qF -- "$1" "$2"; then echo yes; else echo no; fi
}

# ---- the remote and the release ----

commit=$(git stash create)
[ -n "$commit" ] || commit=$(git rev-parse HEAD)
git init -q --bare "$t/remote.git"
for tag in v9.9.9 v10.0.0 v2.0.0; do
  git push -q "$t/remote.git" "$commit:refs/tags/$tag" || { echo "FAIL: cannot make the remote"; exit 1; }
done

mkdir -p "$t/release"
: > "$t/release/SHA256SUMS"
for f in $tools; do
  [ -f "self_hosting/build/$f" ] || { echo "FAIL: self_hosting/build/$f is not built"; exit 1; }
  cp "self_hosting/build/$f" "$t/release/$f"
  printf '%s  %s\n' "$(sha256sum "$t/release/$f" | cut -d ' ' -f 1)" "$f" >> "$t/release/SHA256SUMS"
done
# the same release with the interpreter's last byte changed
cp -r "$t/release" "$t/release_bad"
interp=$(echo $tools | cut -d ' ' -f 3)
python_cmd="py -3"
command -v py > /dev/null 2>&1 || python_cmd=python3
$python_cmd -I -c "import sys; p = sys.argv[1]; b = bytearray(open(p, 'rb').read()); b[-1] ^= 1; open(p, 'wb').write(b)" "$t/release_bad/$interp"

# an older copy of the script: the clone's own differs from it
script=install.sh
[ "$platform" = windows ] && script=install.ps1
cp "$script" "$t/older_$script"
echo "# an older copy" >> "$t/older_$script"

# ---- running the script ----

# install LOG ARGS...: runs the script with these arguments, its output in LOG;
# the exit code. The programs it starts record no reads (PATLANG_READS): the
# unit's inputs are declared in the gates.
if [ "$platform" = linux ]; then
  w=$(MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -e mktemp -d /tmp/patlang_install.XXXXXX)
  wpath() { MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -e wslpath -a "$(cygpath -w "$1")"; }
  remote=file://$(wpath "$t/remote.git")
  release=$(wpath "$t/release")
  release_bad=$(wpath "$t/release_bad")
  older=$(wpath "$t/older_install.sh")
  here=$(wpath "$repo/install.sh")
  install() {
    local log=$1
    shift
    # a login shell, as a terminal gives: its PATH (node may be in ~/.local/bin)
    MSYS_NO_PATHCONV=1 WSLENV= wsl -d Ubuntu-24.04 -e bash -lc 'exec env -u PATLANG_READS sh "$@"' sh "$@" > "$log" 2>&1
  }
  run_patlang() { MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -e sh -c "cd $w && $w/bin/patlang run $w/a/self_hosting/build/install_hello.patlang"; }
  exists() { MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -e test -e "$1" && echo yes || echo no; }
  cleanup() { MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -e rm -rf "$w"; }
  flag() { echo "--$1"; }
else
  w=$(cygpath -w "$t/work")
  mkdir -p "$t/work"
  remote=file:///$(cygpath -m "$t/remote.git")
  release=$(cygpath -w "$t/release")
  release_bad=$(cygpath -w "$t/release_bad")
  older=$(cygpath -w "$t/older_install.ps1")
  here=$(cygpath -w "$repo/install.ps1")
  w=$(cygpath -m "$w")
  install() {
    local log=$1
    shift
    (unset PATLANG_READS; powershell -NoProfile -ExecutionPolicy Bypass -File "$@" < /dev/null > "$log" 2>&1)
  }
  run_patlang() { cmd //c "$(cygpath -w "$w/bin/patlang.cmd")" run "$(cygpath -w "$w/a/self_hosting/build/install_hello.patlang")"; }
  exists() { [ -e "$1" ] && echo yes || echo no; }
  cleanup() { :; }
  flag() {
    case "$1" in
      remote) echo -Remote ;; dir) echo -Dir ;; release-url) echo -ReleaseUrl ;;
      bin-dir) echo -BinDir ;; route) echo -Route ;; version) echo -Version ;;
    esac
  }
fi

# 1. an older script, no version: the newest, by the clone's own script, downloaded
install "$t/a.log" "$older" "$(flag remote)" "$remote" "$(flag dir)" "$w/a" "$(flag release-url)" "$release" "$(flag bin-dir)" "$w/bin"
code=$?
check "the install by download exits 0 (log: $t/a.log)" "$([ $code = 0 ] && echo yes || echo no)"
check "the newest tag by version is v10.0.0" "$(has "PatLang v10.0.0" "$t/a.log")"
check "the older script runs the clone's own" "$(has "own install" "$t/a.log")"
for f in $tools; do
  check "$f matches SHA256SUMS" "$(has "$f matches SHA256SUMS" "$t/a.log")"
done
check "the interpreter runs a program" "$(has "interpreted: PatLang v10.0.0 runs: 42" "$t/a.log")"
check "the compiler builds a program that runs" "$(has "compiled:    PatLang v10.0.0 runs: 42" "$t/a.log")"
out=$(run_patlang 2>&1 | tr -d '\r')
check "patlang run runs a program (got: $out)" "$([ "$out" = "PatLang v10.0.0 runs: 42" ] && echo yes || echo no)"

# 2. one byte changed: nothing installed
install "$t/c.log" "$here" "$(flag remote)" "$remote" "$(flag version)" v10.0.0 "$(flag dir)" "$w/c" "$(flag release-url)" "$release_bad" "$(flag route)" download
code=$?
check "a changed interpreter stops the install (exit $code, log: $t/c.log)" "$([ $code = 1 ] && echo yes || echo no)"
check "saying it does not match SHA256SUMS" "$(has "$interp does not match SHA256SUMS" "$t/c.log")"
check "with no interpreter put in place" "$([ "$(exists "$w/c/self_hosting/build/$interp")" = no ] && echo yes || echo no)"

# 3. check: the release's binaries are the bytes the tag builds
install "$t/b.log" "$here" "$(flag remote)" "$remote" "$(flag version)" v10.0.0 "$(flag dir)" "$w/b" "$(flag release-url)" "$release" "$(flag route)" check
code=$?
check "the check route exits 0 (log: $t/b.log)" "$([ $code = 0 ] && echo yes || echo no)"
for f in $tools; do
  check "$f built from the tag is the release's" "$(has "$f: the release's and the one built from v10.0.0 are the same bytes" "$t/b.log")"
done
check "the built interpreter runs a program" "$(has "interpreted: PatLang v10.0.0 runs: 42" "$t/b.log")"

cleanup
echo "tests: $passed passed, $failed failed"
[ $failed = 0 ]
