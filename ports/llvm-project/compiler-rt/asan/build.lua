-- Atomic build for `ports/llvm-project/compiler-rt/asan` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.asan",
    cmake_package = "clang_rt.asan",
    cmake_target = "CompilerRT::ASan",
    pc_name = "clang_rt_asan",
    src_dir = "compiler-rt/lib/asan",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
