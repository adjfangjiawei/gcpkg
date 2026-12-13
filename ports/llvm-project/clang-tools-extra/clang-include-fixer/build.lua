-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-include-fixer` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-include-fixer",
    src_dir = "clang-tools-extra/clang-include-fixer/tool",
    extra_src_dirs = { "clang-tools-extra/clang-include-fixer" },
    include_dirs = { "clang/include", "llvm/include" },
}
