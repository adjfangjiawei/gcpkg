project('hiredis_resp_protocol_parser', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('hiredis', required: false),
]
executable('hiredis_resp_protocol_parser', ['src/main.c'], dependencies: deps, install: true)
