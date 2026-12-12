project('nuklear_headless_context', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('nuklear'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('nuklear_headless_context', ['src/main.c'], dependencies: deps, install: true)
