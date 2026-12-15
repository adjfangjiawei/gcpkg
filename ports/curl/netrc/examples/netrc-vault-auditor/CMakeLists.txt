cmake_minimum_required(VERSION 3.20)
project(netrc_vault_auditor LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_netrc CONFIG REQUIRED)
find_package(curl_crypto_sha256 CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)

add_executable(netrc-vault-auditor src/main.cpp)
target_link_libraries(netrc-vault-auditor PRIVATE
  CURL::netrc
  CURL::crypto_sha256
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
)
if(MSVC)
  target_compile_options(netrc-vault-auditor PRIVATE /W4)
else()
  target_compile_options(netrc-vault-auditor PRIVATE -Wall -Wextra)
endif()
