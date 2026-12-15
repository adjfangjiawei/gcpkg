cmake_minimum_required(VERSION 3.20)
project(jwt_pem_envelope_inspector LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_base64 CONFIG REQUIRED)
find_package(curl_crypto_hmac CONFIG REQUIRED)
find_package(curl_crypto_sha256 CONFIG REQUIRED)
find_package(OpenSSL CONFIG REQUIRED COMPONENTS Crypto)
find_package(libmagic CONFIG REQUIRED)
find_package(sodium CONFIG REQUIRED)
find_package(yaml-cpp CONFIG REQUIRED)
find_package(absl CONFIG REQUIRED)
find_package(re2 CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)
find_package(tabulate CONFIG REQUIRED)

add_executable(jwt-pem-envelope-inspector src/main.cpp)
target_link_libraries(jwt-pem-envelope-inspector PRIVATE
  CURL::base64
  CURL::crypto_hmac
  CURL::crypto_sha256
  OpenSSL::Crypto
  libmagic::magic
  sodium::sodium
  yaml-cpp::yaml-cpp
  absl::strings
  absl::time
  re2::re2
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
  tabulate::tabulate
)
if(MSVC)
  target_compile_options(jwt-pem-envelope-inspector PRIVATE /W4)
else()
  target_compile_options(jwt-pem-envelope-inspector PRIVATE -Wall -Wextra)
endif()
