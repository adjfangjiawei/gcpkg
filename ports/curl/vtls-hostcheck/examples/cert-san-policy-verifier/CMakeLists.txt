cmake_minimum_required(VERSION 3.20)
project(cert_san_policy_verifier LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_vtls_hostcheck CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)
find_package(yaml-cpp CONFIG REQUIRED)
find_package(tabulate CONFIG REQUIRED)

add_executable(cert-san-policy-verifier src/main.cpp)
target_link_libraries(cert-san-policy-verifier PRIVATE
  CURL::vtls_hostcheck
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
  yaml-cpp::yaml-cpp
  tabulate::tabulate
)
if(MSVC)
  target_compile_options(cert-san-policy-verifier PRIVATE /W4)
else()
  target_compile_options(cert-san-policy-verifier PRIVATE -Wall -Wextra)
endif()
