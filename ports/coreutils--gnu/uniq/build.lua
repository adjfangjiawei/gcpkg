local common = load_local("../_common.lua")
return common.tool {
    tool_name = "uniq",
    sources = { "src/uniq.c" },
}
