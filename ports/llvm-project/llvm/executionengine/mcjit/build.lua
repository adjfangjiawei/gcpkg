-- Atomic build for `ports/llvm-project/llvm/executionengine/mcjit` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMMCJIT",
    cmake_package = "LLVMMCJIT",
    cmake_target = "LLVM::MCJIT",
    pc_name = "llvmmcjit",
    src_dir = "llvm/lib/ExecutionEngine/MCJIT",
    extra_src_dirs = { "llvm/lib/ExecutionEngine" },
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/ExecutionEngine", dst = "llvm/ExecutionEngine" },
    },
}
