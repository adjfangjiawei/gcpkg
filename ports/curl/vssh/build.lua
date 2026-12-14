local common = load_local("../_common.lua")
return common.atom { atom_name = "vssh", lib_name = "curl_vssh", cmake_package = "curl_vssh", cmake_target = "CURL::vssh", pc_name = "curl_vssh", description = "curl atomic SFTP/SCP libssh2 backend" }
