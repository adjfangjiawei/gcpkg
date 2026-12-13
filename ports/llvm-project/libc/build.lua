-- Atomic build for `ports/llvm-project/libc` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "llvmlibc",
    cmake_package = "llvmlibc",
    cmake_target = "LLVM::libc",
    pc_name = "llvmlibc",
    src_dir = "libc/src/string",
    include_dirs = { "libc/include", "libc", "llvm/include" },
}
