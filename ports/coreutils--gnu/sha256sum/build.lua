local common = load_local("../_common.lua")
return common.tool { tool_name = "sha256sum", sources = { "src/digest.c" }, defines = { "HASH_ALGO_SHA256=1" } }
