project('abseil_all_modules', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('absl_base'),
  dependency('absl_strings'),
  dependency('absl_str_format'),
  dependency('absl_cord'),
  dependency('absl_flat_hash_map'),
  dependency('absl_btree'),
  dependency('absl_status'),
  dependency('absl_statusor'),
  dependency('absl_flags'),
  dependency('absl_flags_parse'),
  dependency('absl_log'),
  dependency('absl_log_initialize'),
  dependency('absl_time'),
  dependency('absl_synchronization'),
  dependency('absl_random_random'),
  dependency('absl_crc32c'),
  dependency('absl_hash'),
  dependency('absl_int128'),
]
executable('abseil_all_modules', 'src/main.cpp', dependencies: deps, install: true)
