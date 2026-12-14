local common = load_local("../_common.lua")
return common.tool {
    tool_name = "ln",
    sources = { "src/ln.c", "src/relpath.c" },
    optional_sources = { "src/force-link.c" },
}
