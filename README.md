# LLVM packages for the Tyr compiler

Prebuilt LLVM for building the [Tyr](https://github.com/tyr-dev-as) compiler, or any project that
embeds LLVM as a shared library, for example through [inkwell](https://crates.io/crates/inkwell).
Each release is one LLVM version, tagged `v<version>`, and holds one archive per system.

| System | Archive | Recipe |
|---|---|---|
| Linux, x86-64 | `LLVM-<version>-linux-x64.tar.xz` | [`linux/build.sh`](linux/build.sh) |
| macOS, Apple silicon | `LLVM-<version>-macos-arm64.tar.xz` | [`macos/build.sh`](macos/build.sh) |
| Windows, x86-64 | `LLVM-<version>-windows-x64.7z` | [`windows/build.ps1`](windows/build.ps1) |

## Using a package

Unpack the archive and name the folder in the variable `llvm-sys` reads, for LLVM 23.1:

```bash
mkdir -p ~/llvm-23.1.7
tar -xJf LLVM-23.1.7-linux-x64.tar.xz -C ~/llvm-23.1.7
export LLVM_SYS_231_PREFIX=~/llvm-23.1.7
```

A package holds LLVM, clang and lld, with the X86, AArch64, WebAssembly and SPIR-V targets and the
AddressSanitizer runtime. inkwell's default features ask for every target, so depend on it with
`default-features = false` and name the targets you need.

## Linux

The package is built on Ubuntu 22.04 and needs glibc 2.34 or newer. LLVM's optional libraries
(libxml2, libedit, Z3, zlib, zstd, libffi, curl) are off, so its programs start on a system where
nothing has been installed. Build it in a container, from the root of this repository:

```bash
docker run --rm -v "$PWD:/work" -w /work ubuntu:22.04 linux/build.sh 23.1.7
```

The archive lands in `dist/`. The build takes about two hours on four cores and 20 GB of disk.

## macOS

The package is built for arm64 and macOS 14.0 or newer, with the same optional libraries off, and
holds MLIR as well. Its libraries are found relative to its programs, so it can be unpacked anywhere.
Building needs Xcode, CMake and Ninja. The recipe reads LLVM's source from beside it and installs
into `macos/LLVM-<version>`:

```bash
curl -fL https://github.com/llvm/llvm-project/releases/download/llvmorg-23.1.7/llvm-project-23.1.7.src.tar.xz | tar -xJ -C macos
macos/build.sh 23.1.7
```

## Windows

The package holds LLVM's static libraries, headers and `llvm-config`, which LLVM's own installer
leaves out, along with `LLVM-C.dll` and MLIR. Unpack it with [7-Zip](https://www.7-zip.org), put its
`bin` on `PATH`, and name the folder in `LLVM_SYS_231_PREFIX`. Linking against it needs Visual Studio
or its Build Tools with the "Desktop development with C++" workload.

Building needs the same workload, CMake, Ninja, Git and 7-Zip. Run the recipe in PowerShell from an
"x64 Native Tools" developer prompt:

```powershell
windows\build.ps1 23.1.7
```

The archive lands in `dist`.
