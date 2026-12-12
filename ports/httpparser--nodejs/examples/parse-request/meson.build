project('httpparser_parse_request', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('httpparser', required: false),
]
executable('httpparser_parse_request', ['src/main.c'], dependencies: deps, install: true)
