-- Atomic build for `ports/llvm-project/clang/tooling` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangTooling",
    cmake_package = "clangTooling",
    cmake_target = "Clang::Tooling",
    pc_name = "clangtooling",
    src_dir = "clang/lib/Tooling",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Tooling", dst = "clang/Tooling" },
    },
}
