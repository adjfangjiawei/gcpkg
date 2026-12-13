-- Atomic build for `ports/llvm-project/lld/wasm` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldWasm",
    cmake_package = "lldWasm",
    cmake_target = "LLD::Wasm",
    pc_name = "lldwasm",
    src_dir = "lld/wasm",
    tablegen_key = "lld/wasm",
    include_dirs = { "lld/include", "lld/wasm", "llvm/include" },
}
