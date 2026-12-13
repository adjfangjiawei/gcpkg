-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-query` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-query",
    src_dir = "clang-tools-extra/clang-query/tool",
    extra_src_dirs = { "clang-tools-extra/clang-query" },
    include_dirs = { "clang/include", "llvm/include" },
}
