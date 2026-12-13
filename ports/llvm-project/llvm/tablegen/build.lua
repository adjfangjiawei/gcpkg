-- Atomic build for `ports/llvm-project/llvm/tablegen` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "LLVMTableGen",
    cmake_package = "LLVMTableGen",
    cmake_target = "LLVM::TableGen",
    pc_name = "llvm_tablegen",
    description = "LLVM TableGen record parser library",
    src_dir = "llvm/lib/TableGen",
    include_dirs = { "llvm/include" },
    install_headers = {
        { src = "llvm/include/llvm/TableGen", dst = "llvm/TableGen" },
    },
}
