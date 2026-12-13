-- Atomic build for `ports/llvm-project/lld/cli` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    kind = "executable",
    lib_name = "lld",
    bin_symlinks = { "ld.lld", "lld-link", "ld64.lld", "wasm-ld" },
    src_dir = "lld/tools/lld",
    include_dirs = { "lld/include" },
}
