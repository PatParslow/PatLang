#!/bin/bash
# Attaches the gated binaries to a release on GitHub and on csgitlab, the files
# install.ps1 and install.sh download (#287). Run it on Windows from the
# repository root, after tagging the release and pushing the tag to both
# remotes:
#
#   bash tools/release.sh TAG [--notes-file FILE] [--remote github|csgitlab|both]
#                             [--dry-run]
#
# TAG           the release's tag; it must name the checked-out commit
# --notes-file  the release's notes, for a remote that has no release for TAG
#               yet; csgitlab otherwise takes GitHub's release notes
# --remote      which remotes to attach to; both by default
# --dry-run     every check, and the files written, but nothing uploaded
#
# Before uploading it checks, and stops saying why when one fails:
#   1. TAG names HEAD, and the tracked files are HEAD's (line endings aside);
#   2. the gates have nothing to run: every unit passed for this tree;
#   3. the gated compiler builds itself, the interpreter, and both for Linux,
#      to exactly the bytes in self_hosting/build (a warm cache makes this
#      quick).
# The files and their SHA256SUMS are written to self_hosting/build/release/TAG.
# A release that already has any of these files is left alone: delete them
# first to replace them. Needs gh and glab, signed in. Exits 0 when the files
# are attached and GitHub's SHA256SUMS reads back the same; 1 otherwise; 2 for
# a usage error.
set -u

GITHUB_REPO=PatParslow/PatLang
GITLAB_HOST_NAME=csgitlab.reading.ac.uk
GITLAB_REPO=patparslow/patlang
FILES="v2.exe v2.exe.key v2_interp.exe v2_linux v2_linux.key v2_interp_linux"

tag=""
notes=""
remotes=both
dry=0

usage() {
  sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

fail() {
  echo "release.sh: $*" >&2
  exit 1
}

say() {
  echo "release.sh: $*"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --notes-file) [ $# -ge 2 ] || usage; notes=$2; shift 2 ;;
    --remote) [ $# -ge 2 ] || usage; remotes=$2; shift 2 ;;
    --dry-run) dry=1; shift ;;
    -h|--help) usage ;;
    -*) usage ;;
    *) [ -z "$tag" ] || usage; tag=$1; shift ;;
  esac
done
[ -n "$tag" ] || usage
case "$remotes" in github|csgitlab|both) ;; *) usage ;; esac
[ -z "$notes" ] || [ -f "$notes" ] || fail "no notes file $notes"
[ -d self_hosting/v2/runtime ] || fail "run it from the repository root"

# 1. the tag, the commit and the tree
tagged=$(git rev-parse -q --verify "refs/tags/$tag^{commit}") || fail "no tag $tag here"
head=$(git rev-parse HEAD)
[ "$tagged" = "$head" ] || fail "$tag is ${tagged:0:8}, but HEAD is ${head:0:8}: check out $tag"
git diff --ignore-cr-at-eol --quiet HEAD || fail "tracked files differ from HEAD (git diff HEAD): the binaries would not be $tag's"
untracked=$(git ls-files --others --exclude-standard)
[ -z "$untracked" ] || say "untracked files, not part of $tag: $(echo $untracked)"
say "$tag is HEAD (${head:0:8}), and the tracked files are its own"

# 2. the gates
plan=$(bash self_hosting/v2/tools/gates.sh --plan < /dev/null 2>&1) || fail "gates.sh --plan failed: $plan"
counts=$(echo "$plan" | grep -E '^gates: [a-z]+: [0-9]+ of [0-9]+ units to run$')
[ -n "$counts" ] || fail "gates.sh --plan said no counts: $plan"
if echo "$counts" | grep -qvE ': 0 of [0-9]+ units'; then
  fail "the gates have units to run, so not everything passed for this tree: $(echo $counts); run the gates first"
fi
say "the gates passed for this tree ($(echo $counts | sed 's/gates: //g'))"

# 3. the binaries are what this tree's gated compiler builds
b=self_hosting/build
for f in $FILES; do
  [ -f "$b/$f" ] || fail "no $b/$f: the gates' compiler, interpreter, compiler_linux and interpreter_linux units write them"
done
out=$b/release/$tag
rm -rf "$out"
mkdir -p "$out/rebuild" || fail "cannot make $out"
workers=$(( $(nproc) - 2 ))
[ "$workers" -ge 1 ] || workers=1
rebuild() { # SRC NAME [FLAGS]
  src=$1; name=$2; shift 2
  "$b/v2.exe" "$src" "$out/rebuild/$name" "$@" --workers "$workers" < /dev/null > "$out/rebuild/$name.log" 2>&1 \
    || fail "rebuilding $name failed: see $out/rebuild/$name.log"
}
say "rebuilding the four tools with the gated compiler"
rebuild self_hosting/v2/compile.patlang v2.exe
rebuild self_hosting/v2/interp.patlang v2_interp.exe
rebuild self_hosting/v2/compile.patlang v2_linux --linux
rebuild self_hosting/v2/interp.patlang v2_interp_linux --linux
for f in $FILES; do
  cmp -s "$b/$f" "$out/rebuild/$f" || fail "$b/$f is not what the gated compiler builds from this tree"
done
say "each is the bytes the gated compiler builds, the compiler itself included"

for f in $FILES; do
  cp "$b/$f" "$out/$f" || fail "cannot copy $f"
done
(cd "$out" && sha256sum $FILES > SHA256SUMS) || fail "sha256sum failed"
rm -rf "$out/rebuild"
say "wrote $out with SHA256SUMS"

if [ "$dry" = 1 ]; then
  say "dry run: nothing uploaded"
  exit 0
fi

# 4. the remotes
assets="$out/SHA256SUMS"
for f in $FILES; do assets="$assets $out/$f"; done

github() {
  git ls-remote --exit-code --tags github "refs/tags/$tag" > /dev/null || fail "GitHub has no tag $tag: push it first"
  if gh release view "$tag" -R "$GITHUB_REPO" > /dev/null 2>&1; then
    have=$(gh release view "$tag" -R "$GITHUB_REPO" --json assets -q '.assets[].name') || fail "cannot read GitHub's release $tag"
    for f in SHA256SUMS $FILES; do
      if echo "$have" | grep -qx "$f"; then fail "GitHub's release $tag already has $f"; fi
    done
    gh release upload "$tag" -R "$GITHUB_REPO" $assets || fail "uploading to GitHub failed"
  else
    [ -n "$notes" ] || fail "GitHub has no release $tag: give its notes with --notes-file"
    gh release create "$tag" -R "$GITHUB_REPO" --verify-tag --title "$tag" --notes-file "$notes" $assets \
      || fail "making GitHub's release failed"
  fi
  sums=$(gh release download "$tag" -R "$GITHUB_REPO" -p SHA256SUMS -O - 2>/dev/null) || fail "cannot read back GitHub's SHA256SUMS"
  [ "$sums" = "$(cat "$out/SHA256SUMS")" ] || fail "GitHub's SHA256SUMS differs from $out/SHA256SUMS"
  say "GitHub: attached, and its SHA256SUMS reads back the same"
}

csgitlab() {
  git ls-remote --exit-code --tags csgitlab "refs/tags/$tag" > /dev/null || fail "csgitlab has no tag $tag: push it first"
  export GITLAB_HOST=$GITLAB_HOST_NAME
  links=$(glab api "projects/${GITLAB_REPO/\//%2F}/releases/$tag/assets/links" 2>/dev/null)
  if [ $? = 0 ]; then
    for f in SHA256SUMS $FILES; do
      if echo "$links" | grep -qE "\"name\": *\"$f\""; then fail "csgitlab's release $tag already has $f"; fi
    done
    glab release upload "$tag" -R "$GITLAB_REPO" $assets || fail "uploading to csgitlab failed"
  else
    n=$notes
    if [ -z "$n" ]; then
      n=$out/notes.md
      gh release view "$tag" -R "$GITHUB_REPO" --json body -q .body > "$n" 2>/dev/null \
        || fail "csgitlab has no release $tag, nor GitHub one to take notes from: give --notes-file"
    fi
    glab release create "$tag" -R "$GITLAB_REPO" --name "$tag" --notes-file "$n" $assets \
      || fail "making csgitlab's release failed"
  fi
  links=$(glab api "projects/${GITLAB_REPO/\//%2F}/releases/$tag/assets/links" 2>/dev/null) || fail "cannot read csgitlab's release links"
  for f in SHA256SUMS $FILES; do
    echo "$links" | grep -qE "\"name\": *\"$f\"" || fail "csgitlab's release $tag has no $f"
  done
  say "csgitlab: attached, and its release links all seven files"
}

case "$remotes" in
  github) github ;;
  csgitlab) csgitlab ;;
  both) github; csgitlab ;;
esac
say "$tag's binaries are attached"
