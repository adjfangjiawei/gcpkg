-- Atomic build for `ports/llvm-project/compiler-rt/profile` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.profile",
    cmake_package = "clang_rt.profile",
    cmake_target = "CompilerRT::Profile",
    pc_name = "clang_rt_profile",
    src_dir = "compiler-rt/lib/profile",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
