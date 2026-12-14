local common = load_local("../_common.lua")
return common.tool {
    tool_name = "env",
    sources = { "src/env.c" },
    optional_sources = { "src/operand2sig.c" },
}
