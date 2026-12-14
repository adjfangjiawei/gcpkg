local common = load_local("../_common.lua")
return common.tool {
    tool_name = "mktemp",
    sources = { "src/mktemp.c" },
}
