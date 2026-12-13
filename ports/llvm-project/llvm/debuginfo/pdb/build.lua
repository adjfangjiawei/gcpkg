-- Atomic build for `ports/llvm-project/llvm/debuginfo/pdb` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMDebugInfoPDB",
    cmake_package = "LLVMDebugInfoPDB",
    cmake_target = "LLVM::DebugInfoPDB",
    pc_name = "llvmdebuginfopdb",
    src_dir = "llvm/lib/DebugInfo/PDB",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/PDB", dst = "llvm/DebugInfo/PDB" },
    },
}
