-- Atomic build for `ports/llvm-project/flang/frontend` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "flangFrontend",
    cmake_package = "flangFrontend",
    cmake_target = "Flang::Frontend",
    pc_name = "flangfrontend",
    src_dir = "flang/lib/Frontend",
    include_dirs = { "flang/include", "llvm/include" },
    install_headers = {
        { src = "flang/include/flang", dst = "flang" },
    },
}
