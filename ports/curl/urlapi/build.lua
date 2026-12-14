local common = load_local("../_common.lua")
return common.atom { atom_name = "urlapi", lib_name = "curl_urlapi", cmake_package = "curl_urlapi", cmake_target = "CURL::urlapi", pc_name = "curl_urlapi", description = "curl atomic URL parser, escaping, and IDN" }
