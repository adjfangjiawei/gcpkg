local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-http", lib_name = "curl_proto_http", cmake_package = "curl_proto_http", cmake_target = "CURL::proto_http", pc_name = "curl_proto_http", description = "curl atomic HTTP/1.x, HTTP/2, and WebSockets protocol" }
