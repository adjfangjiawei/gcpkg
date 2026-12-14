local common = load_local("../_common.lua")
return common.atom { atom_name = "netrc", lib_name = "curl_netrc", cmake_package = "curl_netrc", cmake_target = "CURL::netrc", pc_name = "curl_netrc", description = "curl atomic .netrc parser" }
