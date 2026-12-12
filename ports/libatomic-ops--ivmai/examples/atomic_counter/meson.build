project('libatomic_ops_atomic_counter', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('libatomic-ops', required: false),
]
executable('libatomic_ops_atomic_counter', ['main.c'], dependencies: deps, install: true)
