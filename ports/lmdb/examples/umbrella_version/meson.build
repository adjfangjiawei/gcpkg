project('lmdb_umbrella_version', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('lmdb', required: false),
]
executable('lmdb_umbrella_version', ['main.c'], dependencies: deps, install: true)
