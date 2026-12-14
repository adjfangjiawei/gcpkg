local common = load_local("../_common.lua")
return common.tool {
    tool_name = "install",
    sources = { "src/install.c", "src/copy.c", "src/cp-hash.c", "src/prog-fprintf.c" },
    optional_sources = { "src/force-link.c", "src/selinux.c" },
}
