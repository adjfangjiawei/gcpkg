local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-smtp", lib_name = "curl_proto_smtp", cmake_package = "curl_proto_smtp", cmake_target = "CURL::proto_smtp", pc_name = "curl_proto_smtp", description = "curl atomic SMTP/SMTPS protocol" }
