local common = load_local("../_common.lua")
return common.atom {
    atom_name = "thrdqueue",
    lib_name = "curl_thrdqueue",
    cmake_package = "curl_thrdqueue",
    cmake_target = "CURL::thrdqueue",
    pc_name = "curl_thrdqueue",
    description = "curl atomic thread primitives, thrdqueue, socketpair, and poll/select",
}
