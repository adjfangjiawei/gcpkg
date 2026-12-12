project('msgpack_c_pack_unpack', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('msgpack-c', required: false),
]
executable('msgpack_c_pack_unpack', ['main.c'], dependencies: deps, install: true)
