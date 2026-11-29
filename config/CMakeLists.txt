# Zephyr module entry point for this repo (SPEC §5.9).
# Board and DTS roots are added by ZMK itself because config/boards/ exists.
add_subdirectory_ifdef(CONFIG_ZMK_DUAL_MODE dual-mode)
