local common = load_local("../_common.lua")
return common.atom { atom_name = "vauth-sigv4", lib_name = "curl_vauth_sigv4", cmake_package = "curl_vauth_sigv4", cmake_target = "CURL::vauth_sigv4", pc_name = "curl_vauth_sigv4", description = "curl atomic AWS SigV4 request signing" }
