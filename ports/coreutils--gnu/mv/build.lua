local common = load_local("../_common.lua")
return common.tool {
    tool_name = "mv",
    sources = { "src/mv.c", "src/copy.c", "src/cp-hash.c", "src/remove.c" },
    optional_sources = { "src/force-link.c", "src/selinux.c" },
}
