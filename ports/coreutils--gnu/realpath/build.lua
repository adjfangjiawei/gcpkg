local common = load_local("../_common.lua")
return common.tool {
    tool_name = "realpath",
    sources = { "src/realpath.c", "src/relpath.c" },
}
