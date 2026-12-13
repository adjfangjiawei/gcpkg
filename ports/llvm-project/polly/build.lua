-- Atomic build for `ports/llvm-project/polly` (Section 7 — ZERO monolith configure).
local common = load_local("../_common.lua")

return common.component {
    lib_name = "Polly",
    cmake_package = "Polly",
    cmake_target = "LLVM::Polly",
    pc_name = "polly",
    src_dir = "polly/lib/Support",
    extra_src_dirs = { "polly/lib/Analysis" },
    include_dirs = { "polly/include", "llvm/include" },
    install_headers = {
        { src = "polly/include/polly", dst = "polly" },
    },
}
