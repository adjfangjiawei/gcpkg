local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-smb", lib_name = "curl_proto_smb", cmake_package = "curl_proto_smb", cmake_target = "CURL::proto_smb", pc_name = "curl_proto_smb", description = "curl atomic SMB/SMBS protocol" }
