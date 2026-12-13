-- Atomic build for `ports/llvm-project/libcxxabi` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "c++abi",
    cmake_package = "c++abi",
    cmake_target = "LLVM::cxxabi",
    pc_name = "c++abi",
    src_dir = "libcxxabi/src",
    include_dirs = { "libcxxabi/include", "libcxx/include", "llvm/include" },
    install_headers = {
        { src = "libcxxabi/include", dst = "" },
    },
}
