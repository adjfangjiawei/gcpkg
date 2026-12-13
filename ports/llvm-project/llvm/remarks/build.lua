-- Atomic build for `ports/llvm-project/llvm/remarks` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMRemarks",
    cmake_package = "LLVMRemarks",
    cmake_target = "LLVM::Remarks",
    pc_name = "llvmremarks",
    src_dir = "llvm/lib/Remarks",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Remarks", dst = "llvm/Remarks" },
    },
}
