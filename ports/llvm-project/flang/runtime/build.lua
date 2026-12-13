-- Atomic build for `ports/llvm-project/flang/runtime` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "FortranRuntime",
    cmake_package = "FortranRuntime",
    cmake_target = "Flang::Runtime",
    pc_name = "fortranruntime",
    src_dir = "flang/runtime",
    include_dirs = { "flang/include", "llvm/include" },
    install_headers = {
        { src = "flang/include/flang/Runtime", dst = "flang/Runtime" },
    },
}
