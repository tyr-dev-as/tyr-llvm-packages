param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'

function Invoke-Tool([scriptblock]$Command) {
  & $Command
  if ($LASTEXITCODE -ne 0) { throw "$Command exited with $LASTEXITCODE" }
}

if (-not (Get-Command cl -ErrorAction SilentlyContinue)) {
  throw 'cl is not on PATH. Run this from an "x64 Native Tools" developer prompt.'
}

$root = Split-Path $PSScriptRoot
$source = "$root\build\llvm-project-$Version"
$build = "$root\build\windows"
$install = "$root\build\LLVM-$Version-windows-x64"
$package = "$root\dist\LLVM-$Version-windows-x64.7z"

New-Item -ItemType Directory -Force "$root\build", "$root\dist" | Out-Null
foreach ($stale in $build, $install, $package) {
  if (Test-Path $stale) { Remove-Item -Recurse -Force $stale }
}
if (-not (Test-Path $source)) {
  Invoke-Tool { git clone --quiet --depth 1 --branch "llvmorg-$Version" https://github.com/llvm/llvm-project.git $source }
}

Invoke-Tool {
  cmake -S "$source\llvm" -B $build -G Ninja `
    -DCMAKE_BUILD_TYPE=Release "-DCMAKE_INSTALL_PREFIX=$install" `
    -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl `
    "-DLLVM_ENABLE_PROJECTS=clang;lld;mlir" -DLLVM_ENABLE_RUNTIMES=compiler-rt `
    "-DLLVM_TARGETS_TO_BUILD=X86;AArch64;WebAssembly;SPIRV" `
    -DLLVM_BUILD_LLVM_C_DYLIB=ON `
    -DLLVM_ENABLE_ASSERTIONS=OFF -DLLVM_ENABLE_DUMP=ON `
    -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF `
    -DLLVM_ENABLE_CURL=OFF -DLLVM_ENABLE_HTTPLIB=OFF -DLLVM_ENABLE_DIA_SDK=OFF `
    -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF `
    -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF `
    -DLLVM_PARALLEL_LINK_JOBS=2 `
    -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DCLANG_ENABLE_OBJC_REWRITER=OFF `
    -DMLIR_ENABLE_BINDINGS_PYTHON=OFF -DMLIR_BUILD_MLIR_C_DYLIB=ON `
    -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF `
    -DCOMPILER_RT_BUILD_BUILTINS=ON `
    -DCOMPILER_RT_BUILD_SANITIZERS=ON -DCOMPILER_RT_SANITIZERS_TO_BUILD=asan `
    -DCOMPILER_RT_BUILD_XRAY=OFF -DCOMPILER_RT_BUILD_LIBFUZZER=OFF `
    -DCOMPILER_RT_BUILD_PROFILE=OFF -DCOMPILER_RT_BUILD_MEMPROF=OFF `
    -DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF `
    -DCOMPILER_RT_INCLUDE_TESTS=OFF
}
Invoke-Tool { ninja -C $build install }

$runtimes = Get-ChildItem "$install\lib\clang\*\lib\windows" | Select-Object -First 1
Copy-Item "$($runtimes.FullName)\clang_rt.asan_dynamic-x86_64.dll" "$install\bin\"

$system = 'KERNEL32', 'ntdll', 'ADVAPI32', 'SHELL32', 'ole32', 'OLEAUT32', 'bcrypt', 'bcryptprimitives',
  'ws2_32', 'USER32', 'VERSION', 'WINHTTP', 'CRYPT32', 'ucrtbase', 'VCRUNTIME140', 'VCRUNTIME140_1', 'MSVCP140'
$shipped = Get-ChildItem "$install\bin" -Filter *.dll | ForEach-Object { $_.BaseName }
$foreign = foreach ($file in Get-ChildItem "$install\bin\*" -Include *.exe, *.dll) {
  & "$install\bin\llvm-readobj.exe" --coff-imports $file.FullName |
    Select-String '^\s*Name:\s*(\S+)' | ForEach-Object { $_.Matches[0].Groups[1].Value } |
    Where-Object {
      $name = [IO.Path]::GetFileNameWithoutExtension($_)
      $name -notlike 'api-ms-win-*' -and $system -notcontains $name -and $shipped -notcontains $name
    } | ForEach-Object { "$($file.Name) imports $_" }
}
if ($foreign) { throw "Neither the package nor Windows holds:`n$($foreign -join "`n")" }

foreach ($project in 'llvm', 'clang', 'lld', 'mlir', 'compiler-rt') {
  $licenses = New-Item -ItemType Directory -Force "$install\share\licenses\$project"
  Copy-Item "$source\$project\LICENSE.TXT" $licenses.FullName
}
Invoke-Tool { 7z a -mx7 -mmt=on $package "$install\*" }
(Get-FileHash $package -Algorithm SHA256).Hash.ToLower() + "  $(Split-Path -Leaf $package)"
