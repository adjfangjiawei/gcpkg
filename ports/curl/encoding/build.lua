local common = load_local("../_common.lua")
return common.atom { atom_name = "encoding", lib_name = "curl_encoding", cmake_package = "curl_encoding", cmake_target = "CURL::encoding", pc_name = "curl_encoding", description = "curl atomic Content-Encoding decompression" }
