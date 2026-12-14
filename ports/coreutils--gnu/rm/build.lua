local common = load_local("../_common.lua")
return common.tool {
    tool_name = "rm",
    sources = { "src/rm.c", "src/remove.c" },
}
