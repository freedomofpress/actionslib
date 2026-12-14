#!/usr/bin/env bash
# Fetch this runner's Nix tarball from a nix-quick-install-action release and
# verify it against nix-archives.sha256; upstream installs it unchecked. Drop
# this script once upstream verifies archives itself.
#
# Usage:
#   fetch-nix.sh update <tag>  # regenerate digests for a new pin, e.g. v36
#   fetch-nix.sh               # CI only: fetch and verify, emit archives-url;
#                              # needs NIX_VERSION, RUNNER_TEMP, GITHUB_OUTPUT
set -euo pipefail

repo=nixbuild/nix-quick-install-action
sums="${BASH_SOURCE[0]%/*}/nix-archives.sha256"

# Print the Usage block above, then exit with status $1.
usage() {
  sed -n '/^# Usage:/,/^[^#]/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2
  exit "$1"
}

update() {
  local tag="$1" digests
  [[ -n "$tag" ]] || usage 2
  digests="$(curl -fsS "https://api.github.com/repos/$repo/releases/tags/$tag" \
    | jq -r '.assets[] | select(.digest) | "\(.digest | ltrimstr("sha256:"))  \(.name)"' \
    | sort -k2)" || {
    echo "can't read release '$tag' of $repo; tags look like v36" >&2
    exit 1
  }
  if [[ -z "$digests" ]]; then
    echo "$tag publishes no asset digests" >&2
    exit 1
  fi
  printf '%s\n' \
    "# SHA-256 of nix-quick-install-action Nix archives; see fetch-nix.sh." \
    "# release: $tag" \
    "$digests" > "$sums"
}

platform() {
  local arch os
  arch="$(uname -m)"
  case "$OSTYPE" in darwin*) os=darwin ;; *) os=linux ;; esac
  echo "${arch/arm64/aarch64}-$os"
}

fetch() {
  local v release name digest dir
  for v in NIX_VERSION RUNNER_TEMP GITHUB_OUTPUT; do
    [[ -n "${!v:-}" ]] || { echo "$v is unset; fetch runs in CI" >&2; usage 2; }
  done
  release="$(sed -n 's/^# release: //p' "$sums")"
  name="nix-$NIX_VERSION-$(platform).tar.zstd"
  digest="${NIX_SHA256:-$(awk -v n="$name" '$2 == n { print $1 }' "$sums")}"
  if [[ -z "$digest" ]]; then
    echo "::error::$release ships no $name; set nix-sha256"
    exit 1
  fi

  dir="$RUNNER_TEMP/nix-archives"
  mkdir -p "$dir"
  curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' \
    -o "$dir/$name" "https://github.com/$repo/releases/download/$release/$name"
  (cd "$dir" && shasum -a 256 -c - <<<"$digest  $name")
  echo "archives-url=file://$dir" >> "$GITHUB_OUTPUT"
}

case "${1:-}" in
  update) update "${2:-}" ;;
  '') fetch ;;
  -h | --help) usage 0 2>&1 ;;
  *) usage 2 ;;
esac
