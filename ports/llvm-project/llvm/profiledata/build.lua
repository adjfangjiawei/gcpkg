-- Atomic build for `ports/llvm-project/llvm/profiledata` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMProfileData",
    cmake_package = "LLVMProfileData",
    cmake_target = "LLVM::ProfileData",
    pc_name = "llvmprofiledata",
    src_dir = "llvm/lib/ProfileData",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/ProfileData", dst = "llvm/ProfileData" },
    },
}
