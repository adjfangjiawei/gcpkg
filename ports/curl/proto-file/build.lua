local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-file", lib_name = "curl_proto_file", cmake_package = "curl_proto_file", cmake_target = "CURL::proto_file", pc_name = "curl_proto_file", description = "curl atomic file:// protocol" }
