-- Atomic build for `ports/llvm-project/compiler-rt/ubsan` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.ubsan_standalone",
    cmake_package = "clang_rt.ubsan_standalone",
    cmake_target = "CompilerRT::UBSan",
    pc_name = "clang_rt_ubsan_standalone",
    src_dir = "compiler-rt/lib/ubsan",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
