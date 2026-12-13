-- Atomic build for `ports/llvm-project/compiler-rt/builtins` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.builtins",
    cmake_package = "clang_rt.builtins",
    cmake_target = "CompilerRT::Builtins",
    pc_name = "clang_rt_builtins",
    src_dir = "compiler-rt/lib/builtins",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib/builtins", "llvm/include" },
}
