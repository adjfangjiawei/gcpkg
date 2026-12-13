-- Atomic build for `ports/llvm-project/mlir/pass` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "MLIRPass",
    cmake_package = "MLIRPass",
    cmake_target = "MLIR::Pass",
    pc_name = "mlirpass",
    src_dir = "mlir/lib/Pass",
    include_dirs = { "mlir/include", "llvm/include" },
}
