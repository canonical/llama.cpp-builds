#!/bin/bash
# Download and install llama.cpp backends from a llama.cpp-builds release.
# Called by the Makefile, which sets the environment; see the Makefile for the
# parameters.
#
#   backends.sh fetch            download the requested backends into CACHE_DIR
#   backends.sh install DESTDIR  unpack them into DESTDIR/<backend>, with the
#                                libraries of their PACKAGES in DESTDIR/<backend>/lib
#                                and all licences in DESTDIR/licenses
#   backends.sh assets           list every asset in the table, one per line
#
# Environment: ASSETS, PACKAGES, BACKENDS, BACKENDS_AMD64, BACKENDS_ARM64, ARCH,
# RELEASE, REPO, CACHE_DIR. ASSETS and PACKAGES are the Makefile's tables:
# "<backend>/<arch>=<file>" and "<backend>=<pkg>[,<pkg>...]" entries.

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
  local backend entry
  [ -n "${RELEASE:-}" ] || die "cannot tell which release to use: not on a git tag; set RELEASE=<tag>"
  [ -n "$(wanted)" ] || die "no backends requested; set BACKENDS and/or BACKENDS_${ARCH^^}"
  for entry in ${PACKAGES:-}; do
    case " $(all_backends) " in
      *" ${entry%%=*} "*) ;;
      *) die "PACKAGES lists unknown backend '${entry%%=*}'" ;;
    esac
  done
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
    wget -nv --tries=5 --waitretry=5 --retry-connrefused -O "$cache/$file.part" "$url"
    mv "$cache/$file.part" "$cache/$file"
  done
}

# The archive packages backend $1 needs at runtime, one per line.
packages_for() {
  local entry
  for entry in ${PACKAGES:-}; do
    if [ "${entry%%=*}" = "$1" ]; then
      echo "${entry#*=}" | tr ',' '\n' | sed '/^$/d'
      return
    fi
  done
}

triplet() {
  case "$ARCH" in
    amd64) echo x86_64-linux-gnu ;;
    arm64) echo aarch64-linux-gnu ;;
    *) die "unsupported architecture '$ARCH'" ;;
  esac
}

# Download package $1 for ARCH, unpack it into a fresh directory under $work,
# and print that directory.
unpack_package() {
  local pkg="$1" dir
  dir=$(mktemp -d -p "$work")
  mkdir "$dir/deb" "$dir/root"
  (cd "$dir/deb" && apt-get download -q=2 "$pkg:$ARCH" >&2) ||
    die "cannot download package '$pkg' for $ARCH from the Ubuntu archive"
  dpkg-deb -x "$dir/deb/"*.deb "$dir/root"
  echo "$dir/root"
}

# Copy the libraries of package $1 into $2/lib and its copyright into
# $3/licenses/<package>.
bundle_package() {
  local pkg="$1" dest="$2" destdir="$3" root libdir doc base
  root=$(unpack_package "$pkg")
  libdir="$root/usr/lib/$(triplet)"
  compgen -G "$libdir/lib*.so*" >/dev/null ||
    die "package '$pkg' has no libraries in /usr/lib/$(triplet)"
  mkdir -p "$dest/lib" "$destdir/licenses/$pkg"
  cp -a "$libdir"/lib*.so* "$dest/lib/"

  # gcc's runtime packages (libgomp1, libatomic1) have no copyright of their
  # own: their doc directory is a symlink to that of gcc-<version>-base
  doc="$root/usr/share/doc/$pkg"
  if [ -L "$doc" ]; then
    base=$(basename "$(readlink "$doc")")
    doc="$(unpack_package "$base")/usr/share/doc/$base"
  fi
  [ -f "$doc/copyright" ] || die "package '$pkg' has no copyright file"
  cp "$doc/copyright" "$destdir/licenses/$pkg/copyright"
}

install() {
  local destdir="$1" backend dest pkg
  [ -n "$destdir" ] || die "DESTDIR is not set"
  fetch
  local cache="$CACHE_DIR/$RELEASE"
  mkdir -p "$destdir/licenses"

  for backend in $(wanted); do
    if [ -n "$(packages_for "$backend")" ] && [ "$ARCH" != "$(dpkg --print-architecture)" ]; then
      die "backend '$backend' needs packages from the archive, which can only be downloaded for the build machine's architecture ($(dpkg --print-architecture)), not $ARCH"
    fi
  done
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT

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

    for pkg in $(packages_for "$backend"); do
      echo "bundling $pkg into $dest/lib"
      bundle_package "$pkg" "$dest" "$destdir"
    done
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
