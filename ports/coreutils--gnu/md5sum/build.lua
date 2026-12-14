local common = load_local("../_common.lua")
return common.tool { tool_name = "md5sum", sources = { "src/digest.c" }, defines = { "HASH_ALGO_MD5=1" } }
