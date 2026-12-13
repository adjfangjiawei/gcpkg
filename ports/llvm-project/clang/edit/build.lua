-- Atomic build for `ports/llvm-project/clang/edit` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangEdit",
    cmake_package = "clangEdit",
    cmake_target = "Clang::Edit",
    pc_name = "clangedit",
    src_dir = "clang/lib/Edit",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Edit", dst = "clang/Edit" },
    },
}
