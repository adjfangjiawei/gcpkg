cmake_minimum_required(VERSION 3.20)
project(artifact_merkle_verifier LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_crypto_sha256 CONFIG REQUIRED)
find_package(curl_crypto_hmac CONFIG REQUIRED)
find_package(curl_base64 CONFIG REQUIRED)
find_package(xxhash_xxh64 CONFIG REQUIRED)
add_executable(artifact-merkle-verifier src/main.cpp)
target_link_libraries(artifact-merkle-verifier PRIVATE
  CURL::crypto_sha256 CURL::crypto_hmac CURL::base64 xxHash::xxh64)
