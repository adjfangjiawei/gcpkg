project('stb_perlin_noise3d', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('stb-perlin'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('stb_perlin_noise3d', ['src/main.c'], dependencies: deps, install: true)
