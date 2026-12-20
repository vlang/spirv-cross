# SPIRV-Cross for V

[SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross) at commit
[`476f384e`](https://github.com/KhronosGroup/SPIRV-Cross/commit/476f384eb7d9e48613c45179e502a15ab95b6b49)
(C API 0.59), which translates SPIR-V to GLSL and Metal Shading Language, with
precompiled, optimized static libraries for macOS and glibc Linux. The archives contain
the C interface and its GLSL and MSL backends; HLSL, C++ and reflection are not included.

Install with a VPM version supporting `vpm-binaries.json`:

```sh
v install https://github.com/vlang/spirv-cross@v0.59.0
```

```v
import spirv_cross

fn main() {
	words := []u32{} // SPIR-V, for example from glslang
	println(spirv_cross.translate(words, .msl) or { err.msg() })
}
```

The V bindings compile normally with your application, including `v -prod`.
VPM downloads the matching static native archive from this repository's GitHub
release and verifies the SHA256 pinned in `vpm-binaries.json`. Native archives
are not V compiler objects and do not depend on V's internal ABI or GC mode.

The macOS assets support Apple Silicon (`arm64`) and Intel (`amd64`), target
macOS 11 or newer, and use Apple's Clang with `-O2 -DNDEBUG -fPIC`. They link
libc++. The Linux assets support `amd64` and `arm64`, are built with Clang on
Ubuntu 22.04 (`-O2 -DNDEBUG -fPIC`), and link libstdc++. Other systems use
`pkg-config spirv-cross-c-shared`.

`translate()` uses each backend's default options. Applications with their own C
declarations can import the package for its headers and archive with
`import spirv_cross as _`, and call the full C interface in `include/spirv_cross_c.h`.

## Rebuilding release assets

```sh
v -b c run tools/build_release.vsh
```

The builder downloads upstream's checksum-pinned source archive of the commit and builds
the host's targets in `dist/`: both macOS architectures on macOS, the host architecture
on Linux. The `Linux binaries` workflow builds the Linux archives on Ubuntu 22.04 and
uploads them as artifacts. The builder updates the checked-in public headers and the
binary manifest, keeping the other host's targets. Review and commit them together
before tagging a release. Upload the `.a` files, `SHA256SUMS` and the `*-build.json`
provenance files as release assets. Keep archives out of Git history and never replace
the bytes of an existing release asset: issue a new version/tag and update the manifest
instead.

The upstream library and headers retain their original license in
`LICENSE.spirv-cross`; the V bindings and build helper use `LICENSE`.
