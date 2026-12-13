-- Atomic build for `ports/llvm-project/llvm/passes` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMPasses",
    cmake_package = "LLVMPasses",
    cmake_target = "LLVM::Passes",
    pc_name = "llvmpasses",
    src_dir = "llvm/lib/Passes",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Passes", dst = "llvm/Passes" },
    },
}
