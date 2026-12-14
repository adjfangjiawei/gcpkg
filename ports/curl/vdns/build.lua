local common = load_local("../_common.lua")
return common.atom { atom_name = "vdns", lib_name = "curl_vdns", cmake_package = "curl_vdns", cmake_target = "CURL::vdns", pc_name = "curl_vdns", description = "curl atomic DNS resolver (hostip, threaded async, DoH, HTTPSRR)" }
