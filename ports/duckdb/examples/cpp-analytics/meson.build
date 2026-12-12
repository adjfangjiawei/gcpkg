project('duckdb_cpp_analytics', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('duckdb', required: false),
]
executable('duckdb_cpp_analytics', ['src/main.cpp'], dependencies: deps, install: true)
