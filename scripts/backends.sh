#!/bin/bash
# Download and install llama.cpp backends from a llama.cpp-builds release.
# Called by the Makefile, which sets the environment; see the Makefile for the
# parameters.
#
#   backends.sh fetch            download the requested backends into CACHE_DIR
#   backends.sh install DESTDIR  unpack them into DESTDIR/<backend>,
#                                with their licences in DESTDIR/licenses
#   backends.sh assets           list every asset in the table, one per line
#
# Environment: ASSETS, BACKENDS, BACKENDS_AMD64, BACKENDS_ARM64, ARCH, RELEASE,
# REPO, CACHE_DIR. ASSETS is the Makefile's table: "<backend>/<arch>=<file>" entries.

set -euo pipefail

die() {
  echo "error: $*" >&2
  exit 1
}

# The asset file for backend $1 on architecture $2, or nothing if not built.
asset_for() {
  local entry
  for entry in $ASSETS; do
    if [ "${entry%%=*}" = "$1/$2" ]; then
      echo "${entry#*=}"
      return
    fi
  done
}

# Every backend name in the table.
all_backends() {
  local entry
  for entry in $ASSETS; do
    echo "${entry%%/*}"
  done | sort -u | paste -sd " "
}

# The requested backends for ARCH: BACKENDS plus BACKENDS_<ARCH>, one per line.
wanted() {
  local arch_var="BACKENDS_${ARCH^^}"
  echo "${BACKENDS:-},${!arch_var:-}" | tr ', ' '\n\n' | sed '/^$/d' | sort -u
}

validate_input() {
  local backend
  [ -n "${RELEASE:-}" ] || die "cannot tell which release to use: not on a git tag; set RELEASE=<tag>"
  [ -n "$(wanted)" ] || die "no backends requested; set BACKENDS and/or BACKENDS_${ARCH^^}"
  for backend in $(wanted); do
    case " $(all_backends) " in
      *" $backend "*) ;;
      *) die "unknown backend '$backend'; known backends: $(all_backends)" ;;
    esac
    [ -n "$(asset_for "$backend" "$ARCH")" ] || die "backend '$backend' is not built for $ARCH"
  done
}

fetch() {
  validate_input
  local cache="$CACHE_DIR/$RELEASE" backend file url
  echo "llama.cpp-builds $RELEASE, $ARCH: $(wanted | paste -sd " ")"
  mkdir -p "$cache"

  for backend in $(wanted); do
    file=$(asset_for "$backend" "$ARCH")
    if [ -f "$cache/$file" ]; then
      continue
    fi
    url="https://github.com/$REPO/releases/download/${RELEASE//+/%2B}/$file"
    echo "downloading $url"
    # Download to .part first, so an interrupted download is never reused
    curl -fsSL --retry 5 --retry-delay 5 -o "$cache/$file.part" "$url"
    mv "$cache/$file.part" "$cache/$file"
  done
}

install() {
  local destdir="$1" backend dest
  [ -n "$destdir" ] || die "DESTDIR is not set"
  fetch
  local cache="$CACHE_DIR/$RELEASE"
  mkdir -p "$destdir/licenses"

  for backend in $(wanted); do
    dest="$destdir/$backend"
    echo "installing $backend into $dest"
    rm -rf "$dest"
    mkdir -p "$dest"
    tar -xzf "$cache/$(asset_for "$backend" "$ARCH")" -C "$dest"

    # All backends are built from the same llama.cpp commit, so their licences
    # are the same: keep one copy, outside the backend directories
    if [ -d "$dest/licenses" ]; then
      cp -r "$dest/licenses/." "$destdir/licenses/"
      rm -rf "$dest/licenses"
    fi
  done
}

assets() {
  local entry
  for entry in $ASSETS; do
    echo "${entry#*=}"
  done
}

case "${1:-}" in
  fetch) fetch ;;
  install) install "${2:-}" ;;
  assets) assets ;;
  *) die "usage: backends.sh fetch | install DESTDIR | assets" ;;
esac
