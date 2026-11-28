# Corne dual-mode (SPEC §5.5).
zephyr_include_directories(include)

if(CONFIG_ZMK_DUAL_MODE_STORE)
  zephyr_library()
  zephyr_library_sources(src/mode_record.c src/mode_store.c)
endif()
