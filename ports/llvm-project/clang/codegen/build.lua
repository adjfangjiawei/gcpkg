-- Atomic build for `ports/llvm-project/clang/codegen` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangCodeGen",
    cmake_package = "clangCodeGen",
    cmake_target = "Clang::CodeGen",
    pc_name = "clangcodegen",
    src_dir = "clang/lib/CodeGen",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/CodeGen", dst = "clang/CodeGen" },
    },
}
