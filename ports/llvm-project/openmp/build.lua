-- Atomic build for `ports/llvm-project/openmp` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "omp",
    cmake_package = "omp",
    cmake_target = "OpenMP::omp",
    pc_name = "omp",
    src_dir = "openmp/runtime/src",
    include_dirs = { "openmp/runtime/src", "llvm/include" },
}
