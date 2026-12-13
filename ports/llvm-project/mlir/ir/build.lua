-- Atomic build for `ports/llvm-project/mlir/ir` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "MLIRIR",
    cmake_package = "MLIRIR",
    cmake_target = "MLIR::IR",
    pc_name = "mlirir",
    src_dir = "mlir/lib/IR",
    extra_src_dirs = { "mlir/lib/Support" },
    include_dirs = { "mlir/include", "llvm/include" },
    install_headers = {
        { src = "mlir/include/mlir", dst = "mlir" },
    },
}
