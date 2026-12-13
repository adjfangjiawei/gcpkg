-- Atomic build for `ports/llvm-project/llvm/transforms/scalar` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMScalarOpts",
    cmake_package = "LLVMScalarOpts",
    cmake_target = "LLVM::ScalarOpts",
    pc_name = "llvmscalaropts",
    src_dir = "llvm/lib/Transforms/Scalar",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Transforms/Scalar", dst = "llvm/Transforms/Scalar" },
    },
}
