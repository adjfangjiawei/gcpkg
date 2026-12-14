local common = load_local("../_common.lua")
return common.atom { atom_name = "altsvc", lib_name = "curl_altsvc", cmake_package = "curl_altsvc", cmake_target = "CURL::altsvc", pc_name = "curl_altsvc", description = "curl atomic Alt-Svc cache engine" }
