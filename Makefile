# Download llama.cpp backends from this repository's releases, for snapcraft's
# make plugin. See "Usage in snaps" in README.md
#
# Parameters:
#   BACKENDS         comma-separated backends for every architecture
#   BACKENDS_AMD64   additional backends for amd64 only (likewise BACKENDS_ARM64)
#   ARCH             amd64 or arm64; defaults to $CRAFT_ARCH_BUILD_FOR, then the host
#   RELEASE          release to download from; defaults to the checked-out tag

BACKENDS       ?=
BACKENDS_AMD64 ?=
BACKENDS_ARM64 ?=
ARCH           ?= $(or $(CRAFT_ARCH_BUILD_FOR),$(shell dpkg --print-architecture))
RELEASE        ?= $(shell git describe --tags --exact-match 2>/dev/null)
REPO           ?= canonical/llama.cpp-builds
CACHE_DIR      ?= $(CURDIR)/.cache

# Release asset for each backend and architecture: <backend>/<arch>=<file>.
# Keep in sync with the build matrix in .github/workflows/build-tag.yaml;
# CI checks that every asset listed here was uploaded to the release.
ASSETS := \
  cpu/amd64=llamacpp-amd64.tar.gz \
  cpu/arm64=llamacpp-arm64.tar.gz \
  cuda12/amd64=llamacpp-amd64+cuda12.9.tar.gz \
  cuda12/arm64=llamacpp-arm64+cuda12.9.tar.gz \
  cuda13/amd64=llamacpp-amd64+cuda13.4.tar.gz \
  cuda13/arm64=llamacpp-arm64+cuda13.4.tar.gz \
  rocm7/amd64=llamacpp-amd64+rocm.tar.gz \
  onemkl/amd64=llamacpp-amd64+onemkl.tar.gz

export BACKENDS BACKENDS_AMD64 BACKENDS_ARM64 ARCH RELEASE REPO CACHE_DIR ASSETS

.PHONY: all fetch install assets clean

all: fetch

fetch:
	@scripts/backends.sh fetch

install:
	@scripts/backends.sh install "$(DESTDIR)"

# Every asset in the table, one per line (used by CI)
assets:
	@scripts/backends.sh assets

clean:
	rm -rf "$(CACHE_DIR)"
