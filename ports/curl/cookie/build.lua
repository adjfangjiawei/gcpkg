local common = load_local("../_common.lua")
return common.atom { atom_name = "cookie", lib_name = "curl_cookie", cmake_package = "curl_cookie", cmake_target = "CURL::cookie", pc_name = "curl_cookie", description = "curl atomic cookie jar and PSL component" }
