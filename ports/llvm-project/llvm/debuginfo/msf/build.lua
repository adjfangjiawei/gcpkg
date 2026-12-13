-- Atomic build for `ports/llvm-project/llvm/debuginfo/msf` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMDebugInfoMSF",
    cmake_package = "LLVMDebugInfoMSF",
    cmake_target = "LLVM::DebugInfoMSF",
    pc_name = "llvmdebuginfomsf",
    src_dir = "llvm/lib/DebugInfo/MSF",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/MSF", dst = "llvm/DebugInfo/MSF" },
    },
}
