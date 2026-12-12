project('libffi_dynamic_call', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('libffi', required: false),
]
executable('libffi_dynamic_call', ['main.c'], dependencies: deps, install: true)
