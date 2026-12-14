local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-pop3", lib_name = "curl_proto_pop3", cmake_package = "curl_proto_pop3", cmake_target = "CURL::proto_pop3", pc_name = "curl_proto_pop3", description = "curl atomic POP3/POP3S protocol" }
