project('duckdb_c_api_sql', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('duckdb', required: false),
]
executable('duckdb_c_api_sql', ['src/main.c'], dependencies: deps, install: true)
