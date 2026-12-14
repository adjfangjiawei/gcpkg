local common = load_local("../_common.lua")
return common.atom {
    atom_name = "mprintf",
    lib_name = "curl_mprintf",
    cmake_package = "curl_mprintf",
    cmake_target = "CURL::mprintf",
    pc_name = "curl_mprintf",
    description = "curl atomic mprintf formatter",
}
