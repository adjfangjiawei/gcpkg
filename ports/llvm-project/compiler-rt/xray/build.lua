-- Atomic build for `ports/llvm-project/compiler-rt/xray` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clang_rt.xray",
    cmake_package = "clang_rt.xray",
    cmake_target = "CompilerRT::XRay",
    pc_name = "clang_rt_xray",
    src_dir = "compiler-rt/lib/xray",
    include_dirs = { "compiler-rt/include", "compiler-rt/lib", "llvm/include" },
}
