-- Atomic build for `ports/llvm-project/clang/format` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangFormat",
    cmake_package = "clangFormat",
    cmake_target = "Clang::Format",
    pc_name = "clangformat",
    src_dir = "clang/lib/Format",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Format", dst = "clang/Format" },
    },
}
