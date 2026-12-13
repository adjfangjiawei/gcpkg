-- Atomic build for `ports/llvm-project/lldb/liblldb` (Section 7 — ZERO monolith configure).
local common = load_local("../../_common.lua")

return common.component {
    lib_name = "lldb",
    cmake_package = "lldb",
    cmake_target = "LLDB::liblldb",
    pc_name = "lldb",
    src_dir = "lldb/source/API",
    include_dirs = { "clang/include", "lldb/include", "lldb/source", "llvm/include" },
    install_headers = {
        { src = "lldb/include/lldb", dst = "lldb" },
    },
}
