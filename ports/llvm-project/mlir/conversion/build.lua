-- Atomic build for `ports/llvm-project/mlir/conversion` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "MLIRTargetLLVMIRExport",
    cmake_package = "MLIRTargetLLVMIRExport",
    cmake_target = "MLIR::Conversion",
    pc_name = "mlirtargetllvmirexport",
    src_dir = "mlir/lib/Target/LLVMIR",
    include_dirs = { "mlir/include", "llvm/include" },
}
