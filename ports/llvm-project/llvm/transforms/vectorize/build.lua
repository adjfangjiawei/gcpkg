-- Atomic build for `ports/llvm-project/llvm/transforms/vectorize` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMVectorize",
    cmake_package = "LLVMVectorize",
    cmake_target = "LLVM::Vectorize",
    pc_name = "llvmvectorize",
    src_dir = "llvm/lib/Transforms/Vectorize",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Transforms/Vectorize", dst = "llvm/Transforms/Vectorize" },
    },
}
