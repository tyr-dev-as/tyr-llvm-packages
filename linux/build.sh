#!/usr/bin/env bash
set -euo pipefail

version=${1:?usage: linux/build.sh <LLVM version>, as root in an ubuntu:22.04 container}
# shellcheck source=/dev/null
. /etc/os-release
[ "$ID-$VERSION_ID-$(uname -m)" = ubuntu-22.04-x86_64 ] || { echo "Build in an x86_64 ubuntu:22.04 container: its glibc is the oldest the package runs on." >&2; exit 1; }

root="$(cd "$(dirname "$0")/.." && pwd)"
source="$root/build/llvm-project-$version.src"
build="$root/build/linux"
prefix="$root/build/LLVM-$version-linux-x64"
package="$root/dist/LLVM-$version-linux-x64.tar.xz"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq g++ ninja-build python3 python3-pip curl ca-certificates xz-utils > /dev/null
pip3 install -q cmake==3.31.6

rm -rf "$source" "$build" "$prefix"
mkdir -p "$root/build" "$root/dist"
curl -fsSL --retry 5 "https://github.com/llvm/llvm-project/releases/download/llvmorg-$version/llvm-project-$version.src.tar.xz" \
  | tar -xJ -C "$root/build"

cmake -S "$source/llvm" -B "$build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
  -DLLVM_ENABLE_PROJECTS="clang;lld" -DLLVM_ENABLE_RUNTIMES=compiler-rt \
  -DLLVM_TARGETS_TO_BUILD="X86;AArch64;WebAssembly;SPIRV" \
  -DLLVM_BUILD_LLVM_DYLIB=ON -DLLVM_LINK_LLVM_DYLIB=ON -DCLANG_LINK_CLANG_DYLIB=ON \
  -DLLVM_ENABLE_ASSERTIONS=OFF \
  -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF \
  -DLLVM_ENABLE_LIBEDIT=OFF -DLLVM_ENABLE_FFI=OFF -DLLVM_ENABLE_Z3_SOLVER=OFF \
  -DLLVM_ENABLE_CURL=OFF -DLLVM_ENABLE_HTTPLIB=OFF -DLLVM_ENABLE_LIBPFM=OFF \
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF \
  -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
  -DLLVM_PARALLEL_LINK_JOBS=2 \
  -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DCLANG_ENABLE_OBJC_REWRITER=OFF \
  -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF \
  -DCOMPILER_RT_BUILD_BUILTINS=ON \
  -DCOMPILER_RT_BUILD_SANITIZERS=ON -DCOMPILER_RT_SANITIZERS_TO_BUILD=asan \
  -DCOMPILER_RT_BUILD_XRAY=OFF -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
  -DCOMPILER_RT_BUILD_PROFILE=OFF -DCOMPILER_RT_BUILD_MEMPROF=OFF \
  -DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
  -DCOMPILER_RT_INCLUDE_TESTS=OFF
ninja -C "$build" install

system='^(ld-linux-x86-64\.so\.2|lib(c|m|dl|rt|pthread)\.so\.[0-9]+|libgcc_s\.so\.1|libstdc\+\+\.so\.6)$'
foreign=0
while read -r binary; do
  while read -r needed; do
    if [[ ! $needed =~ $system ]] && [ ! -e "$prefix/lib/$needed" ]; then
      echo "$binary needs $needed, which neither the package nor a bare system holds." >&2
      foreign=1
    fi
  done < <(objdump -p "$binary" 2> /dev/null | awk '$1 == "NEEDED" { print $2 }')
done < <(find "$prefix/bin" "$prefix/lib" -type f \( -perm -u+x -o -name '*.so*' \))
[ "$foreign" = 0 ] || exit 1

for project in llvm clang lld compiler-rt; do
  install -D -m 644 "$source/$project/LICENSE.TXT" "$prefix/share/licenses/$project/LICENSE.TXT"
done
tar -C "$prefix" -c bin include lib share | xz -T0 > "$package"
(cd "$root/dist" && sha256sum "$(basename "$package")")
