-- Atomic build for `ports/llvm-project/llvm/debuginfo/dwarf` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMDebugInfoDWARF",
    cmake_package = "LLVMDebugInfoDWARF",
    cmake_target = "LLVM::DebugInfoDWARF",
    pc_name = "llvmdebuginfodwarf",
    src_dir = "llvm/lib/DebugInfo/DWARF",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/DWARF", dst = "llvm/DebugInfo/DWARF" },
    },
}
