project('json_c_parse_and_serialize', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('json-c', required: false),
]
executable('json_c_parse_and_serialize', ['src/main.c'], dependencies: deps, install: true)
