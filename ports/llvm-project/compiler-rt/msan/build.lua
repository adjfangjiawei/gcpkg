-- Atomic build for `ports/llvm-project/compiler-rt/msan` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.msan",
    cmake_package = "clang_rt.msan",
    cmake_target = "CompilerRT::MSan",
    pc_name = "clang_rt_msan",
    src_dir = "compiler-rt/lib/msan",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
