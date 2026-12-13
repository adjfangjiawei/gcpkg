-- Atomic build for `ports/llvm-project/clang/staticanalyzer` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "clangStaticAnalyzerFrontend",
    cmake_package = "clangStaticAnalyzerFrontend",
    cmake_target = "Clang::StaticAnalyzer",
    pc_name = "clangstaticanalyzerfrontend",
    src_dir = "clang/lib/StaticAnalyzer/Frontend",
    extra_src_dirs = { "clang/lib/StaticAnalyzer/Core", "clang/lib/StaticAnalyzer/Checkers" },
    include_dirs = { "clang/include", "llvm/include" },
    install_headers = {
        { src = "clang/include/clang/StaticAnalyzer", dst = "clang/StaticAnalyzer" },
    },
}
