-- Atomic build for `ports/llvm-project/libunwind` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "unwind",
    cmake_package = "unwind",
    cmake_target = "LLVM::unwind",
    pc_name = "unwind",
    src_dir = "libunwind/src",
    include_dirs = { "libunwind/include", "llvm/include" },
    install_headers = {
        { src = "libunwind/include", dst = "" },
    },
}
