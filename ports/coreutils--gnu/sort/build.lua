local common = load_local("../_common.lua")
return common.tool {
    tool_name = "sort",
    sources = { "src/sort.c" },
}
