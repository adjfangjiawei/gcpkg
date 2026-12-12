project('ffmpeg_swresample_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('ffmpeg-swresample', required: false),
]
executable('ffmpeg_swresample_basic', ['main.c'], dependencies: deps, install: true)
