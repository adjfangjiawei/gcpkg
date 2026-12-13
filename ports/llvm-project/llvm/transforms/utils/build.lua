-- Atomic build for `ports/llvm-project/llvm/transforms/utils` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMTransformUtils",
    cmake_package = "LLVMTransformUtils",
    cmake_target = "LLVM::TransformUtils",
    pc_name = "llvmtransformutils",
    src_dir = "llvm/lib/Transforms/Utils",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Transforms/Utils", dst = "llvm/Transforms/Utils" },
    },
}
