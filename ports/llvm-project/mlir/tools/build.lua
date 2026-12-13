-- Atomic build for `ports/llvm-project/mlir/tools` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "mlir-opt",
    src_dir = "mlir/tools/mlir-opt",
    include_dirs = { "mlir/include", "llvm/include" },
}
