-- Atomic build for `ports/llvm-project/llvm/target/nvptx` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMNVPTXCodeGen",
    cmake_package = "LLVMNVPTXCodeGen",
    cmake_target = "LLVM::NVPTXCodeGen",
    pc_name = "llvmnvptxcodegen",
    src_dir = "llvm/lib/Target/NVPTX",
    include_dirs = { "llvm/include" },
}
