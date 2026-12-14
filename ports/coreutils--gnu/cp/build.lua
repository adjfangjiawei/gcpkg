local common = load_local("../_common.lua")
return common.tool {
    tool_name = "cp",
    sources = { "src/cp.c", "src/copy.c", "src/cp-hash.c" },
    optional_sources = { "src/force-link.c", "src/selinux.c" },
}
