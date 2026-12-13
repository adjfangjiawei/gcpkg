-- Atomic build for `ports/llvm-project/libcxx` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "c++",
    cmake_package = "c++",
    cmake_target = "LLVM::cxx",
    pc_name = "c++",
    src_dir = "libcxx/src",
    include_dirs = { "libcxx/include", "libcxxabi/include", "llvm/include" },
    install_headers = {
        { src = "libcxx/include", dst = "c++/v1" },
    },
}
