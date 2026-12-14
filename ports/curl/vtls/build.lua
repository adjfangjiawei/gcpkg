local common = load_local("../_common.lua")
return common.atom { atom_name = "vtls", lib_name = "curl_vtls", cmake_package = "curl_vtls", cmake_target = "CURL::vtls", pc_name = "curl_vtls", description = "curl atomic TLS abstraction and OpenSSL backend" }
