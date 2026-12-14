local common = load_local("../_common.lua")
return common.atom { atom_name = "vquic", lib_name = "curl_vquic", cmake_package = "curl_vquic", cmake_target = "CURL::vquic", pc_name = "curl_vquic", description = "curl atomic QUIC / HTTP/3 dispatch layer" }
