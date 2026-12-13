-- Atomic build for `ports/llvm-project/mlir/dialect` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "MLIRArithDialect",
    cmake_package = "MLIRArithDialect",
    cmake_target = "MLIR::Dialect",
    pc_name = "mlirarithdialect",
    src_dir = "mlir/lib/Dialect/Arith/IR",
    include_dirs = { "mlir/include", "llvm/include" },
}
