local common = load_local("../_common.lua")
return common.atom {
    atom_name = "rand",
    lib_name = "curl_rand",
    cmake_package = "curl_rand",
    cmake_target = "CURL::rand",
    pc_name = "curl_rand",
    description = "curl atomic cryptographic PRNG",
}
