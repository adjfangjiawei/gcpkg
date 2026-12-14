local common = load_local("../_common.lua")
return common.atom { atom_name = "proxy", lib_name = "curl_proxy", cmake_package = "curl_proxy", cmake_target = "CURL::proxy", pc_name = "curl_proxy", description = "curl atomic proxy tunneling engine (H1/H2/HAProxy/SOCKS/noproxy)" }
