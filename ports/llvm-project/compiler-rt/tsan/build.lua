-- Atomic build for `ports/llvm-project/compiler-rt/tsan` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.tsan",
    cmake_package = "clang_rt.tsan",
    cmake_target = "CompilerRT::TSan",
    pc_name = "clang_rt_tsan",
    src_dir = "compiler-rt/lib/tsan/rtl",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
