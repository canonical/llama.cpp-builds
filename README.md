# llama.cpp builds

This repository contains a workflow to create builds of llama.cpp from the upstream source at https://github.com/ggml-org/llama.cpp

## Build

To trigger a new build, the maintainers should create a new [release](https://github.com/canonical/llama.cpp-builds/releases) with a tag matching exactly a tag from the llama.cpp [releases](https://github.com/ggml-org/llama.cpp/releases).
This triggers a Github Workflow which builds and adds the artifacts one-by-one to the corresponding release.

## Usage

1. Install the dependency:
   ```
   sudo apt install libgomp1
   ```
   libgomp is required for detecting and loading a backend.
   
3. Download an artifact from [releases](https://github.com/ggml-org/llama.cpp/releases)
4. Extract it
5. Run a binary, e.g. `llama-cli` as follows:
   ```shell
   LD_LIBRARY_PATH=$LD_LIBRARY_PATH:lib bin/llama-cli --help
   ```

## Usage in snaps

The [Makefile](Makefile) downloads the backends of a release and lays them out one directory per backend, for snapcraft's `make` plugin:

```yaml
parts:
  llamacpp:
    plugin: make
    source: https://github.com/canonical/llama.cpp-builds.git
    source-tag: v1.1.0          # a release that contains the Makefile
    make-parameters:
      - BACKENDS=cpu,cuda13       # all architectures
      - BACKENDS_AMD64=rocm7      # amd64 only
    build-packages: [wget]
    organize:
      licenses: usr/share/doc/llama.cpp
      cpu: (component/llamacpp)
      cuda13: (component/llamacpp-cuda)
      rocm7: (component/llamacpp-rocm)
```

Each backend directory is self-contained: no other part, `stage-packages` or dependency component is needed. The libraries a backend needs from the Ubuntu archive at runtime (for example `libgomp1`) are bundled into `<backend>/lib`, next to the `libggml-*.so` libraries.

These libraries are downloaded from the Ubuntu archive of the machine that runs `make`, so that machine must run the same Ubuntu release as the snap's base, as snapcraft's build environment does (Ubuntu 24.04 for `core24`). `ARCH` must also match that machine: packages cannot be downloaded for another architecture.

The available backends, and the architectures each is built for, are listed in the asset table in the [Makefile](Makefile) of the release you use. The release is the checked-out `source-tag`. Requesting an unknown backend, or one not built for the target architecture, fails the build.

To try it without snapcraft, check out a release tag first, as snapcraft does, so that the Makefile matches the release's assets:

```shell
git checkout <release-tag>
make install BACKENDS=cpu DESTDIR=/tmp/llamacpp
LD_LIBRARY_PATH=/tmp/llamacpp/cpu/lib /tmp/llamacpp/cpu/bin/llama-server --version
```

When the build matrix changes, update the asset table in the Makefile in the same pull request. After each release, CI checks that the release assets match the table.

## AMD64 architecture variants

Ubuntu supports AMD64 architecture variants as announced in [this](https://ubuntu.com/blog/optimising-ubuntu-performance-on-amd64-architecture) blog post and discussed in [this](https://discourse.ubuntu.com/t/introducing-architecture-variants-amd64v3-now-available-in-ubuntu-25-10/71312) forum post.

Definition of flags that are supported by each variant on the architecture is available [here](https://git.launchpad.net/ubuntu/+source/dpkg/tree/data/varianttable).

Available build flags for CPU builds of llama.cpp is defined [here](https://github.com/ggml-org/llama.cpp/blob/1f5accb8d0056e6099cd5b772b1cb787dd590a13/ggml/CMakeLists.txt#L157).

| Build Flag         | amd64v1 | amd64v2 | amd64v3 | amd64v4 |
|--------------------|---------|---------|---------|---------|
| GGML_SSE42         | OFF     | ON      | ON      | ON      |
| GGML_AVX           | OFF     | OFF     | ON      | ON      |
| GGML_AVX_VNNI      | OFF     | OFF     | OFF     | OFF     |
| GGML_AVX2          | OFF     | OFF     | ON      | ON      |
| GGML_BMI2          | OFF     | OFF     | ON      | ON      |
| GGML_AVX512        | OFF     | OFF     | OFF     | ON      |
| GGML_AVX512_VBMI   | OFF     | OFF     | OFF     | OFF     |
| GGML_AVX512_VNNI   | OFF     | OFF     | OFF     | OFF     |
| GGML_AVX512_BF16   | OFF     | OFF     | OFF     | OFF     |
| GGML_FMA           | OFF     | OFF     | ON      | ON      |
| GGML_F16C          | OFF     | OFF     | ON      | ON      |
| GGML_AMX_TILE      | OFF     | OFF     | OFF     | OFF     |
| GGML_AMX_INT8      | OFF     | OFF     | OFF     | OFF     |
| GGML_AMX_BF16      | OFF     | OFF     | OFF     | OFF     |
