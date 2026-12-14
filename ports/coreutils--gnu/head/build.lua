local common = load_local("../_common.lua")
return common.tool {
    tool_name = "head",
    sources = { "src/head.c" },
}
