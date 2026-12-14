local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-imap", lib_name = "curl_proto_imap", cmake_package = "curl_proto_imap", cmake_target = "CURL::proto_imap", pc_name = "curl_proto_imap", description = "curl atomic IMAP/IMAPS protocol" }
