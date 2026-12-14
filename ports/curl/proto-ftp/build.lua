local common = load_local("../_common.lua")
return common.atom { atom_name = "proto-ftp", lib_name = "curl_proto_ftp", cmake_package = "curl_proto_ftp", cmake_target = "CURL::proto_ftp", pc_name = "curl_proto_ftp", description = "curl atomic FTP/FTPS protocol" }
