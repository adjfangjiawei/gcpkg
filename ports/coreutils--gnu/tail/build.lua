local common = load_local("../_common.lua")
return common.tool {
    tool_name = "tail",
    sources = { "src/tail.c" },
    optional_sources = { "src/iopoll.c" },
}
