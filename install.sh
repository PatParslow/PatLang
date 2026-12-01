#!/bin/sh
# Installs PatLang on Linux (and WSL): the compiler and the interpreter, in a
# shallow clone of a release's tag. Read it before running it:
#
#   sh install.sh [--version vX.Y.Z] [--remote github|csgitlab|URL]
#                 [--route auto|download|compile|check] [--dir DIR]
#                 [--release-url URL|DIR] [--bin-dir DIR] [--path]
#
# --version     the release's tag; the newest vX.Y.Z tag on the remote by default
# --remote      where to clone from: github (the default), csgitlab, or a git URL
# --route       how to get the tools:
#                 download  the release's binaries, each checked against the
#                           release's SHA256SUMS;
#                 compile   built from the clone: bootstrap/ir_wasm.py makes the
#                           compiler as WebAssembly, which builds the compiler
#                           for Linux under Node, which builds the interpreter;
#                 check     both, and the downloaded binaries must be the bytes
#                           the clone builds: they are the tagged source's;
#                 auto      download when the release has binaries, else compile
#                           (the default)
# --dir         the clone's directory, made new; ./patlang by default
# --release-url where the release's files are: a URL, or a directory holding
#               them; by default the remote's release of the tag
# --bin-dir     writes a `patlang` command there (`patlang run FILE [ARGS]`,
#               `patlang build FILE OUT [FLAGS]`)
# --path        --bin-dir ~/.local/bin, unless --bin-dir is given
#
# Before anything is built, when the clone's own install.sh differs from this
# one, that one runs instead: each release installs with its own script.
# Needs git; download needs curl (for a URL) and sha256sum; compile needs
# python3 and node. Exits 0 when the tools are installed and each built and ran
# a program; 1 otherwise, saying why; 2 for a usage error.
set -u

GITHUB=https://github.com/PatParslow/PatLang
CSGITLAB=https://csgitlab.reading.ac.uk/patparslow/patlang

version=""
remote=github
route=auto
dir=patlang
release=""
bin=""
onpath=0
use_clone=0

usage() {
  sed -n '2,33p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'
  exit 2
}

fail() {
  echo "install.sh: $*" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  case "$1" in
    --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
    --remote) [ $# -ge 2 ] || usage; remote=$2; shift 2 ;;
    --route) [ $# -ge 2 ] || usage; route=$2; shift 2 ;;
    --dir) [ $# -ge 2 ] || usage; dir=$2; shift 2 ;;
    --release-url) [ $# -ge 2 ] || usage; release=$2; shift 2 ;;
    --bin-dir) [ $# -ge 2 ] || usage; bin=$2; shift 2 ;;
    --path) onpath=1; shift ;;
    --use-clone) use_clone=1; shift ;;
    -h|--help) usage ;;
    *) echo "install.sh: unknown argument $1" >&2; usage ;;
  esac
done

case "$route" in
  auto|download|compile|check) ;;
  *) echo "install.sh: --route is auto, download, compile or check" >&2; usage ;;
esac

case "$remote" in
  github) url=$GITHUB.git; site=github ;;
  csgitlab) url=$CSGITLAB.git; site=csgitlab ;;
  *) url=$remote; site="" ;;
esac

if [ "$onpath" = 1 ] && [ -z "$bin" ]; then
  bin=$HOME/.local/bin
fi

need() {
  command -v "$1" > /dev/null 2>&1 || fail "$1 is needed ($2) and is not on the PATH"
}

need git "to clone the release"

# ---- the version ----

if [ -z "$version" ]; then
  echo "install.sh: asking $url for its newest release"
  version=$(git ls-remote --tags --refs "$url" 'v*' 2>/dev/null \
    | sed 's|.*refs/tags/||' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n 1)
  [ -n "$version" ] || fail "no vX.Y.Z tag found at $url"
fi
echo "install.sh: PatLang $version"

# ---- the clone ----

if [ "$use_clone" = 0 ]; then
  if [ -e "$dir" ] && [ -n "$(ls -A "$dir" 2>/dev/null)" ]; then
    fail "$dir is there and not empty: give a new directory with --dir"
  fi
  echo "install.sh: cloning $version from $url into $dir"
  git -c advice.detachedHead=false clone -q --depth 1 --branch "$version" "$url" "$dir" || fail "git clone of $version from $url failed"
fi
[ -d "$dir/self_hosting/v2" ] || fail "$dir does not hold PatLang's sources"

# each release installs with its own script
if [ "$use_clone" = 0 ] && [ -f "$dir/install.sh" ] && ! cmp -s "$0" "$dir/install.sh"; then
  echo "install.sh: $version's own install.sh differs from this one; running it"
  set -- --version "$version" --remote "$remote" --route "$route" --dir "$dir" --use-clone
  [ -n "$release" ] && set -- "$@" --release-url "$release"
  [ -n "$bin" ] && set -- "$@" --bin-dir "$bin"
  exec sh "$dir/install.sh" "$@"
fi

root=$(cd "$dir" && pwd)
build=$root/self_hosting/build
mkdir -p "$build" || fail "cannot make $build"
tools="v2_linux v2_linux.key v2_interp_linux"

# ---- download ----

if [ -z "$release" ]; then
  case "$site" in
    github) release=$GITHUB/releases/download/$version ;;
    csgitlab) release=$CSGITLAB/-/releases/$version/downloads ;;
  esac
fi

# fetch NAME INTO: the release's file NAME into the directory INTO
fetch() {
  if [ -d "$release" ]; then
    cp "$release/$1" "$2/$1" 2> /dev/null
  else
    curl -fsSL -o "$2/$1" "$release/$1" 2> /dev/null
  fi
}

# Whether a fetched SHA256SUMS is a list of checksums: a site that wants a
# sign-in (an internal GitLab project) answers with a page instead.
is_sums() {
  grep -qE '^[0-9a-fA-F]{64} [ *]?[^ ]' "$1" 2> /dev/null
}

# Whether the release has binaries: its SHA256SUMS can be fetched.
has_binaries() {
  [ -n "$release" ] || return 1
  if [ ! -d "$release" ]; then
    command -v curl > /dev/null 2>&1 || return 1
  fi
  mkdir -p "$build/release"
  fetch SHA256SUMS "$build/release" && is_sums "$build/release/SHA256SUMS"
}

if [ "$route" = auto ]; then
  if has_binaries; then
    route=download
  else
    echo "install.sh: $version's release has no binaries${release:+ at $release}: building them"
    route=compile
  fi
fi

# Fetches the release's binaries into build/release and checks each against
# SHA256SUMS: a file missing, unlisted or different stops the install there.
download() {
  [ -n "$release" ] || fail "no release to download from: give --release-url"
  [ -d "$release" ] || need curl "to download the release"
  need sha256sum "to check the release's files"
  rm -rf "$build/release"
  mkdir -p "$build/release" || fail "cannot make $build/release"
  echo "install.sh: downloading from $release"
  fetch SHA256SUMS "$build/release" || fail "$release has no SHA256SUMS: try --route compile"
  is_sums "$build/release/SHA256SUMS" || fail "$release/SHA256SUMS is not a list of checksums (a site asking you to sign in sends a page instead): try --route compile"
  for f in $tools; do
    fetch "$f" "$build/release" || fail "$release has no $f"
    want=$(awk -v n="$f" '$2 == n || $2 == "*" n { print $1 }' "$build/release/SHA256SUMS")
    [ -n "$want" ] || fail "SHA256SUMS does not list $f"
    got=$(sha256sum "$build/release/$f" | cut -d ' ' -f 1)
    [ "$got" = "$want" ] || fail "$f does not match SHA256SUMS (it gives $want, the file $got): nothing installed"
    echo "install.sh: $f matches SHA256SUMS"
  done
}

# Builds the tools from the clone into build/.
compile() {
  need python3 "to build the first compiler from bootstrap/v2_compiler.ir"
  need node "to run that compiler, which is WebAssembly"
  workers=$(nproc 2> /dev/null || echo 2)
  cd "$root" || fail "cannot enter $root"
  echo "install.sh: the compiler as WebAssembly, from bootstrap/v2_compiler.ir"
  python3 -I bootstrap/ir_wasm.py bootstrap/v2_compiler.ir self_hosting/build/v2.wasm || fail "bootstrap/ir_wasm.py failed"
  echo "install.sh: that compiler builds the compiler for Linux (several minutes)"
  node self_hosting/v2/wasm/run_node.mjs --real-files self_hosting/build/v2.wasm \
    self_hosting/v2/compile.patlang self_hosting/build/v2_linux --linux --workers "$workers" < /dev/null \
    || fail "the WebAssembly compiler could not build the compiler"
  # the WebAssembly host has no execute bit to set
  chmod +x self_hosting/build/v2_linux
  echo "install.sh: the compiler builds the interpreter (a few minutes)"
  ./self_hosting/build/v2_linux self_hosting/v2/interp.patlang self_hosting/build/v2_interp_linux --workers "$workers" < /dev/null \
    || fail "the compiler could not build the interpreter"
  # a release from before file_make_executable writes it without one
  chmod +x self_hosting/build/v2_interp_linux
}

case "$route" in
  download)
    download
    for f in $tools; do
      cp "$build/release/$f" "$build/$f" || fail "cannot copy $f into $build"
    done
    chmod +x "$build/v2_linux" "$build/v2_interp_linux"
    ;;
  compile)
    compile
    ;;
  check)
    download
    compile
    for f in $tools; do
      if cmp -s "$build/release/$f" "$build/$f"; then
        echo "install.sh: $f: the release's and the one built from $version are the same bytes"
      else
        fail "$f: the release's differs from the one built from $version's source"
      fi
    done
    ;;
esac

# ---- each tool builds or runs a program ----

cd "$root" || fail "cannot enter $root"
hello=$build/install_hello.patlang
printf 'print("PatLang %s runs: " + (6 * 7))\n' "$version" > "$hello"
out=$("$build/v2_interp_linux" "$hello" < /dev/null) || fail "the interpreter could not run a program"
echo "interpreted: $out"
echo "install.sh: the compiler builds a program; the first build fills its cache (minutes)"
"$build/v2_linux" "$hello" "$build/install_hello" < /dev/null > /dev/null || fail "the compiler could not build a program"
chmod +x "$build/install_hello"
out=$("$build/install_hello" < /dev/null) || fail "the compiled program did not run"
echo "compiled:    $out"

# ---- the patlang command ----

if [ -n "$bin" ]; then
  mkdir -p "$bin" || fail "cannot make $bin"
  cat > "$bin/patlang" <<EOF
#!/bin/sh
# PatLang $version, installed in $root by install.sh
case "\${1:-}" in
  run) shift; exec "$build/v2_interp_linux" "\$@" ;;
  build) shift; exec "$build/v2_linux" "\$@" ;;
  *) echo "usage: patlang run FILE [ARGS...] | patlang build FILE OUT [FLAGS...]" >&2; exit 2 ;;
esac
EOF
  chmod +x "$bin/patlang"
  echo "install.sh: wrote $bin/patlang"
  case ":$PATH:" in
    *":$bin:"*) ;;
    *) echo "install.sh: $bin is not on your PATH; add it to use patlang by name" ;;
  esac
fi

echo "install.sh: PatLang $version is installed in $root"
