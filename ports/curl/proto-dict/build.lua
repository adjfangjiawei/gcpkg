local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-dict", lib_name = "curl_proto_dict", cmake_package = "curl_proto_dict", cmake_target = "CURL::proto_dict", pc_name = "curl_proto_dict", description = "curl atomic DICT protocol" }
