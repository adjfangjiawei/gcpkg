-- Atomic build for `ports/llvm-project/clang/basic` (Section 7 — ZERO monolith configure, explicit @host TableGen).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangBasic",
    cmake_package = "clangBasic",
    cmake_target = "Clang::Basic",
    pc_name = "clang_basic",
    description = "Clang Basic diagnostics, SourceManager, FileManager, and TargetInfo library",
    src_dir = "clang/lib/Basic",
    extra_src_dirs = { "clang/lib/Basic/Targets" },
    tablegen_key = "clang/basic",
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/Basic", dst = "clang/Basic" },
    },
}
