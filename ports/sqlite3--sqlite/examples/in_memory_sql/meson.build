project('sqlite3_in_memory_sql', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('sqlite3', required: false),
]
executable('sqlite3_in_memory_sql', ['main.c'], dependencies: deps, install: true)
