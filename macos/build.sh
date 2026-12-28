#!/bin/bash
set -euo pipefail

version=${1:?usage: macos/build.sh <llvm version, e.g. 22.1.8> [install directory name, default LLVM-<version>]}
root="$(cd "$(dirname "$0")" && pwd)"
source_dir="$root/llvm-project-$version.src"
build_dir="$root/build-$version"
install_dir="$root/${2:-LLVM-$version}"

[ -d "$source_dir" ] || { echo "No source at $source_dir" >&2; exit 1; }

cmake=$(command -v cmake)
ninja=$(command -v ninja)
sdk=$(xcrun --sdk macosx --show-sdk-path)

clean_env=(env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin TMPDIR="${TMPDIR:-/tmp}")

"${clean_env[@]}" "$cmake" -G Ninja -S "$source_dir/llvm" -B "$build_dir" \
  -DCMAKE_MAKE_PROGRAM="$ninja" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$install_dir" \
  -DCMAKE_C_COMPILER=/usr/bin/clang \
  -DCMAKE_CXX_COMPILER=/usr/bin/clang++ \
  -DCMAKE_OSX_SYSROOT="$sdk" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DCMAKE_INSTALL_NAME_DIR=@rpath \
  "-DCMAKE_INSTALL_RPATH=@loader_path/../lib;@loader_path" \
  -DCMAKE_BUILD_WITH_INSTALL_RPATH=OFF \
  -DLLVM_ENABLE_PROJECTS="clang;lld;mlir" \
  -DLLVM_TARGETS_TO_BUILD="X86;AArch64;WebAssembly;SPIRV" \
  -DLLVM_BUILD_LLVM_DYLIB=ON \
  -DLLVM_LINK_LLVM_DYLIB=ON \
  -DCLANG_LINK_CLANG_DYLIB=ON \
  -DLLVM_ENABLE_LTO=OFF \
  -DLLVM_ENABLE_ASSERTIONS=OFF \
  -DLLVM_ENABLE_DUMP=ON \
  -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF \
  -DLLVM_ENABLE_LIBEDIT=OFF -DLLVM_ENABLE_FFI=OFF \
  -DLLVM_ENABLE_CURL=OFF -DLLVM_ENABLE_HTTPLIB=OFF \
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF \
  -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
  -DLLVM_PARALLEL_LINK_JOBS=4 \
  -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DCLANG_ENABLE_OBJC_REWRITER=OFF \
  -DMLIR_ENABLE_BINDINGS_PYTHON=OFF \
  -DMLIR_BUILD_MLIR_C_DYLIB=ON \
  -DLLVM_ENABLE_RUNTIMES="compiler-rt" \
  -DCOMPILER_RT_BUILD_BUILTINS=ON \
  -DCOMPILER_RT_BUILD_SANITIZERS=ON -DCOMPILER_RT_SANITIZERS_TO_BUILD=asan -DCOMPILER_RT_BUILD_XRAY=OFF \
  -DCOMPILER_RT_BUILD_LIBFUZZER=OFF -DCOMPILER_RT_BUILD_PROFILE=OFF \
  -DCOMPILER_RT_BUILD_MEMPROF=OFF -DCOMPILER_RT_BUILD_ORC=OFF \
  -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF -DCOMPILER_RT_INCLUDE_TESTS=OFF

"${clean_env[@]}" "$cmake" --build "$build_dir"
rm -rf "$install_dir"
"${clean_env[@]}" "$cmake" --install "$build_dir"

echo "Installed LLVM $version into $install_dir"
