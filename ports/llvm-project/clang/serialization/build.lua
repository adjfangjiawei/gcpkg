-- Atomic build for `ports/llvm-project/clang/serialization` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangSerialization",
    cmake_package = "clangSerialization",
    cmake_target = "Clang::Serialization",
    pc_name = "clangserialization",
    src_dir = "clang/lib/Serialization",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Serialization", dst = "clang/Serialization" },
    },
}
