local common = load_local("../_common.lua")
return common.tool {
    tool_name = "tee",
    sources = { "src/tee.c" },
    optional_sources = { "src/iopoll.c" },
}
