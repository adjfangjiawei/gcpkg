project('kmod_list_loaded_modules', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('kmod', required: false),
]
executable('kmod_list_loaded_modules', ['src/main.c'], dependencies: deps, install: true)
