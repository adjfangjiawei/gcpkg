-- Atomic build for `ports/llvm-project/llvm/targetparser` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMTargetParser",
    cmake_package = "LLVMTargetParser",
    cmake_target = "LLVM::TargetParser",
    pc_name = "llvm_targetparser",
    description = "LLVM TargetParser triple, CPU, and architecture parser library",
    src_dir = "llvm/lib/TargetParser",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/TargetParser", dst = "llvm/TargetParser" },
    },
}
