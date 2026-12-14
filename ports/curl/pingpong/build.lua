local common = load_local("../_common.lua")
return common.atom { atom_name = "pingpong", lib_name = "curl_pingpong", cmake_package = "curl_pingpong", cmake_target = "CURL::pingpong", pc_name = "curl_pingpong", description = "curl atomic pingpong text-protocol state machine" }
