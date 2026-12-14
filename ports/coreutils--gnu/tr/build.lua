local common = load_local("../_common.lua")
return common.tool {
    tool_name = "tr",
    sources = { "src/tr.c" },
}
