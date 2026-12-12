project('hiredis_sds_strings', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('hiredis', required: false),
]
executable('hiredis_sds_strings', ['src/main.c'], dependencies: deps, install: true)
