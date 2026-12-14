local common = load_local("../_common.lua")
return common.tool {
    tool_name = "cat",
    sources = { "src/cat.c" },
}
