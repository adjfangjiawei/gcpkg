local common = load_local("../_common.lua")
return common.atom { atom_name = "mime", lib_name = "curl_mime", cmake_package = "curl_mime", cmake_target = "CURL::mime", pc_name = "curl_mime", description = "curl atomic MIME and formdata composer" }
