project('jansson_pack_and_unpack', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('jansson', required: false),
]
executable('jansson_pack_and_unpack', ['src/main.c'], dependencies: deps, install: true)
