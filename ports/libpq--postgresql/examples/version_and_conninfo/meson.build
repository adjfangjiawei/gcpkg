project('libpq_version_and_conninfo', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('libpq', required: false),
]
executable('libpq_version_and_conninfo', ['main.c'], dependencies: deps, install: true)
