local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-telnet", lib_name = "curl_proto_telnet", cmake_package = "curl_proto_telnet", cmake_target = "CURL::proto_telnet", pc_name = "curl_proto_telnet", description = "curl atomic TELNET protocol" }
