project('msgpack_umbrella_pack', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('msgpack', required: false),
]
executable('msgpack_umbrella_pack', ['main.c'], dependencies: deps, install: true)
