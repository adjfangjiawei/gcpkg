-- Atomic build for `ports/llvm-project/mlir/parser` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "MLIRParser",
    cmake_package = "MLIRParser",
    cmake_target = "MLIR::Parser",
    pc_name = "mlirparser",
    src_dir = "mlir/lib/Parser",
    extra_src_dirs = { "mlir/lib/AsmParser" },
    include_dirs = { "mlir/include", "llvm/include" },
}
