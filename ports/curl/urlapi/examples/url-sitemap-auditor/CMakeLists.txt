cmake_minimum_required(VERSION 3.20)
project(url_sitemap_auditor LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(curl_urlapi CONFIG REQUIRED)
find_package(curl_noproxy CONFIG REQUIRED)
find_package(pugixml CONFIG REQUIRED)
find_package(libpsl CONFIG REQUIRED)
find_package(Boost CONFIG REQUIRED COMPONENTS graph)
find_package(robotstxt CONFIG REQUIRED)
find_package(absl CONFIG REQUIRED)
find_package(CLI11 CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)
find_package(fmtFormat CONFIG REQUIRED)
find_package(tabulate CONFIG REQUIRED)

add_executable(url-sitemap-auditor src/main.cpp)
target_link_libraries(url-sitemap-auditor PRIVATE
  CURL::urlapi
  CURL::noproxy
  pugixml::pugixml
  libpsl::libpsl
  Boost::graph
  robotstxt::robots
  absl::strings
  CLI11::CLI11
  nlohmann_json::nlohmann_json
  fmt::format
  tabulate::tabulate
)
if(MSVC)
  target_compile_options(url-sitemap-auditor PRIVATE /W4)
else()
  target_compile_options(url-sitemap-auditor PRIVATE -Wall -Wextra)
endif()
