-- Atomic build for `ports/llvm-project/llvm/executionengine/orc` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMOrcJIT",
    cmake_package = "LLVMOrcJIT",
    cmake_target = "LLVM::OrcJIT",
    pc_name = "llvmorcjit",
    src_dir = "llvm/lib/ExecutionEngine/Orc",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/ExecutionEngine/Orc", dst = "llvm/ExecutionEngine/Orc" },
    },
}
