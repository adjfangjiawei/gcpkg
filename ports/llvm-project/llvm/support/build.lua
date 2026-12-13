-- Atomic build for `ports/llvm-project/llvm/support` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMSupport",
    cmake_package = "LLVMSupport",
    cmake_target = "LLVM::Support",
    pc_name = "llvm_support",
    description = "LLVM Support & ADT foundational C++ library",
    src_dir = "llvm/lib/Support",
    extra_sources = {
        "llvm/lib/Support/BLAKE3/blake3.c",
        "llvm/lib/Support/BLAKE3/blake3_dispatch.c",
        "llvm/lib/Support/BLAKE3/blake3_portable.c",
    },
    exclude_sources = {
        "Z3Solver.cpp",
        "AutoConvert.cpp",
        "rpmalloc.c",
    },
    include_dirs = { "llvm/include", "llvm/lib/Support/BLAKE3" },
    defines = {
        "BLAKE3_NO_SSE2",
        "BLAKE3_NO_SSE41",
        "BLAKE3_NO_AVX2",
        "BLAKE3_NO_AVX512",
        "BLAKE3_USE_NEON=0",
    },
    install_headers = {
        { src = "llvm/include/llvm/ADT", dst = "llvm/ADT" },
        { src = "llvm/include/llvm/Support", dst = "llvm/Support" },
        { src = "llvm/include/llvm-c", dst = "llvm-c" },
    },
}
