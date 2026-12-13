-- Atomic build for `ports/llvm-project/llvm/demangle` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMDemangle",
    cmake_package = "LLVMDemangle",
    cmake_target = "LLVM::Demangle",
    pc_name = "llvm_demangle",
    description = "LLVM symbol demangler library (Itanium, Microsoft, Rust, D)",
    src_dir = "llvm/lib/Demangle",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/Demangle", dst = "llvm/Demangle" },
    },
}
