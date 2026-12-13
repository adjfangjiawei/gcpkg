-- Atomic build for `ports/llvm-project/llvm/debuginfo/codeview` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMDebugInfoCodeView",
    cmake_package = "LLVMDebugInfoCodeView",
    cmake_target = "LLVM::DebugInfoCodeView",
    pc_name = "llvmdebuginfocodeview",
    src_dir = "llvm/lib/DebugInfo/CodeView",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/DebugInfo/CodeView", dst = "llvm/DebugInfo/CodeView" },
    },
}
