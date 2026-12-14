local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-tftp", lib_name = "curl_proto_tftp", cmake_package = "curl_proto_tftp", cmake_target = "CURL::proto_tftp", pc_name = "curl_proto_tftp", description = "curl atomic TFTP protocol" }
