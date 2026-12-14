local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-gopher", lib_name = "curl_proto_gopher", cmake_package = "curl_proto_gopher", cmake_target = "CURL::proto_gopher", pc_name = "curl_proto_gopher", description = "curl atomic GOPHER/GOPHERS protocol" }
