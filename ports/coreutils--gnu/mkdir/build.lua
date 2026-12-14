local common = load_local("../_common.lua")
return common.tool {
    tool_name = "mkdir",
    sources = { "src/mkdir.c", "src/prog-fprintf.c" },
    optional_sources = { "src/selinux.c" },
}
