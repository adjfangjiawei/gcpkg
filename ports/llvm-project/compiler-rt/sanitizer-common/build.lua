-- Atomic build for `ports/llvm-project/compiler-rt/sanitizer-common` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.sanitizer_common",
    cmake_package = "clang_rt.sanitizer_common",
    cmake_target = "CompilerRT::SanitizerCommon",
    pc_name = "clang_rt_sanitizer_common",
    src_dir = "compiler-rt/lib/sanitizer_common",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
