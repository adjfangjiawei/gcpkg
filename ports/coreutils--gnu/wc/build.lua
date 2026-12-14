local common = load_local("../_common.lua")
return common.tool {
    tool_name = "wc",
    sources = { "src/wc.c" },
}
