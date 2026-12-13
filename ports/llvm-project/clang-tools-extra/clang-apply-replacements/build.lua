-- Atomic build for `ports/llvm-project/clang-tools-extra/clang-apply-replacements` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "clang-apply-replacements",
    src_dir = "clang-tools-extra/clang-apply-replacements/tool",
    extra_src_dirs = { "clang-tools-extra/clang-apply-replacements/lib/Tooling" },
    include_dirs = { "clang/include", "llvm/include" },
}
