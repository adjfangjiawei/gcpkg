project('libfuse_version_and_args', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('libfuse', required: false),
]
executable('libfuse_version_and_args', ['main.c'], dependencies: deps, install: true)
