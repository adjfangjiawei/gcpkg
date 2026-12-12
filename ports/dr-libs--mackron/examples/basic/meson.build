project('dr_libs_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('dr-libs'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('dr_libs_basic', ['src/main.c'], dependencies: deps, install: true)
