# Download llama.cpp backends from this repository's releases and lay them out
# per backend, for snapcraft's make plugin (or any directory):
#
#   llamacpp:
#     plugin: make
#     source: https://github.com/canonical/llama.cpp-builds.git
#     source-tag: v1.0.0
#     make-parameters:
#       - BACKENDS=cpu,cuda13
#       - BACKENDS_AMD64=rocm7
#     build-packages: [curl]
#     organize:
#       licenses: usr/share/doc/llama.cpp
#       cpu: (component/llamacpp)
#       cuda13: (component/llamacpp-cuda)
#       rocm7: (component/llamacpp-rocm)
#
# `make` downloads the requested backends, `make install DESTDIR=...` writes
# $(DESTDIR)/<backend>/{bin,lib} for each and a shared $(DESTDIR)/licenses.
#
# Parameters:
#   BACKENDS         comma-separated backends for every architecture
#   BACKENDS_AMD64   additional backends for amd64 only (likewise BACKENDS_ARM64)
#   ARCH             amd64 or arm64; defaults to $CRAFT_ARCH_BUILD_FOR, then the host
#   RELEASE          release to download from; defaults to the checked-out tag
#
# Requesting an unknown backend, or one not built for ARCH, is an error.

BACKENDS       ?=
BACKENDS_AMD64 ?=
BACKENDS_ARM64 ?=
ARCH           ?= $(or $(CRAFT_ARCH_BUILD_FOR),$(shell dpkg --print-architecture))
RELEASE        ?= $(shell git describe --tags --exact-match 2>/dev/null)
REPO           ?= canonical/llama.cpp-builds
CACHE_DIR      ?= $(CURDIR)/.cache

# Release asset for each backend and architecture.
# Keep in sync with the build matrix in .github/workflows/build-tag.yaml;
# CI checks that every asset listed here was uploaded to the release.
asset.cpu.amd64    := llamacpp-amd64.tar.gz
asset.cpu.arm64    := llamacpp-arm64.tar.gz
asset.cuda12.amd64 := llamacpp-amd64+cuda12.9.tar.gz
asset.cuda12.arm64 := llamacpp-arm64+cuda12.9.tar.gz
asset.cuda13.amd64 := llamacpp-amd64+cuda13.4.tar.gz
asset.cuda13.arm64 := llamacpp-arm64+cuda13.4.tar.gz
asset.rocm7.amd64  := llamacpp-amd64+rocm.tar.gz
asset.onemkl.amd64 := llamacpp-amd64+onemkl.tar.gz

ALL_BACKENDS := cpu cuda12 cuda13 rocm7 onemkl
ALL_ARCHES   := amd64 arm64

comma   := ,
wanted  := $(sort $(subst $(comma), ,$(BACKENDS) $(BACKENDS_$(shell echo '$(ARCH)' | tr a-z A-Z))))
cache   := $(CACHE_DIR)/$(RELEASE)
url      = https://github.com/$(REPO)/releases/download/$(subst +,%2B,$(RELEASE))/$(asset.$(1).$(ARCH))

# Fail on anything that would make the build download the wrong thing.
# Only expanded inside recipes, so `make assets` and `make clean` always work.
check = $(if $(RELEASE),,$(error cannot tell which release to use: not on a git tag; set RELEASE=<tag>)) \
        $(if $(wanted),,$(error no backends requested; set BACKENDS and/or BACKENDS_$(shell echo '$(ARCH)' | tr a-z A-Z))) \
        $(foreach b,$(wanted), \
          $(if $(filter $(b),$(ALL_BACKENDS)),,$(error unknown backend '$(b)'; known backends: $(ALL_BACKENDS))) \
          $(if $(asset.$(b).$(ARCH)),,$(error backend '$(b)' is not built for $(ARCH))))

.PHONY: all fetch install assets clean

all: fetch

fetch:
	$(check)
	@echo "llama.cpp-builds $(RELEASE), $(ARCH): $(wanted)"
	@mkdir -p '$(cache)'
	@set -e; $(foreach b,$(wanted), \
	  f='$(cache)/$(asset.$(b).$(ARCH))'; \
	  if [ ! -f "$$f" ]; then \
	    echo "downloading $(call url,$(b))"; \
	    curl -fsSL --retry 5 --retry-delay 5 -o "$$f.part" '$(call url,$(b))'; \
	    mv "$$f.part" "$$f"; \
	  fi;)

install: fetch
	@set -e; mkdir -p '$(DESTDIR)/licenses'; $(foreach b,$(wanted), \
	  d='$(DESTDIR)/$(b)'; \
	  echo "installing $(b) into $$d"; \
	  rm -rf "$$d"; mkdir -p "$$d"; \
	  tar -xzf '$(cache)/$(asset.$(b).$(ARCH))' -C "$$d"; \
	  find "$$d" -xtype l -delete; \
	  if [ -d "$$d/licenses" ]; then cp -r "$$d/licenses/." '$(DESTDIR)/licenses/'; rm -rf "$$d/licenses"; fi;)

# Every asset in the table above, one per line (used by CI).
assets:
	@$(foreach b,$(ALL_BACKENDS),$(foreach a,$(ALL_ARCHES),$(if $(asset.$(b).$(a)),echo '$(asset.$(b).$(a))';)))

clean:
	rm -rf '$(CACHE_DIR)'
