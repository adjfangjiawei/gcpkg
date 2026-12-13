-- Atomic build for `ports/llvm-project/llvm/target/webassembly` (Section 7 — ZERO monolith configure).
local common = load_local("../../../_common.lua")

return common.component {
    lib_name = "LLVMWebAssemblyCodeGen",
    cmake_package = "LLVMWebAssemblyCodeGen",
    cmake_target = "LLVM::WebAssemblyCodeGen",
    pc_name = "llvmwebassemblycodegen",
    src_dir = "llvm/lib/Target/WebAssembly",
    include_dirs = { "llvm/include" },
}
