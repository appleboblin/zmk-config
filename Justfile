# modified from urob's file
default:
    @just --list --unsorted

config := absolute_path('config')
build := absolute_path('.build')
out := absolute_path('firmware')
current := absolute_path('')
# zmk-dual-mode checkout: the west copy, or DUAL_MODE_DIR for local changes (SPEC §11)
dual_mode := env('DUAL_MODE_DIR', absolute_path('zmk-dual-mode'))

# parse build.yaml and filter targets by expression
_parse_targets $expr:
  #!/usr/bin/env bash
  attrs="[.board, .shield, .snippet, .\"artifact-name\", .\"cmake-args\"]"
  filter="(($attrs | map(. // [.]) | combinations), ((.include // {})[] | $attrs)) | join(\",\")"
  echo "$(yq -r "$filter" build.yaml | grep -v "^," | grep -i "${expr/#all/.*}")"

# build firmware for single board & shield combination
_build_single $board $shield $snippet='' $artifact_name='' $cmake_args='' *west_args:
  #!/usr/bin/env bash
  set -euo pipefail
  echo "${board}"
  echo "${shield}"
  artifact="${artifact_name:-${shield:+${shield// /+}-}${board%%/*}}"
  build_dir="{{ build / '$artifact' }}"
  modules=$(yq '.manifest.projects[].name' config/west.yml | tr -d '"' | grep -Ev '^(zmk|zephyr)$' | paste -sd ' ' -)
  modules=$(printf "{{ current }}/%s;" $modules)
  modules=${modules%;}
  # Build a local zmk-term-screen checkout instead of the west copy, so
  # uncommitted fork changes build without pushing (term PLAN 0.3).
  if [[ -n ${TERM_SCREEN_DIR:-} ]]; then
    [[ -d $TERM_SCREEN_DIR/zephyr ]] || { echo "TERM_SCREEN_DIR=$TERM_SCREEN_DIR is not a Zephyr module" >&2; exit 1; }
    modules=${modules//"{{ current }}/zmk-term-screen"/$(realpath "$TERM_SCREEN_DIR")}
    echo "zmk-term-screen from $TERM_SCREEN_DIR"
  fi
  # Same for zmk-dual-mode (PLAN 6.3).
  if [[ -n ${DUAL_MODE_DIR:-} ]]; then
    [[ -d $DUAL_MODE_DIR/zephyr ]] || { echo "DUAL_MODE_DIR=$DUAL_MODE_DIR is not a Zephyr module" >&2; exit 1; }
    modules=${modules//"{{ current }}/zmk-dual-mode"/$(realpath "$DUAL_MODE_DIR")}
    echo "zmk-dual-mode from $DUAL_MODE_DIR"
  fi
  echo "Building firmware for $artifact..."
  snippet_args=()
  [[ -n $snippet ]] && snippet_args=(-S "${snippet// /;}")
  west build -s zmk/app -d "$build_dir" -b $board "${snippet_args[@]}" -- \
    -DSHIELD="${shield:+${shield// /;}}" \
    -DZMK_CONFIG="{{ config }}" \
    -DZMK_EXTRA_MODULES="${modules}" \
    ${cmake_args}

  # Dual-mode left images are packer inputs only (just pack-left); they
  # don't boot on their own, so keep them out of firmware/.
  if [[ $artifact == corne_left_dual_* ]]; then
    exit 0
  elif [[ -f "$build_dir/zephyr/zmk.uf2" ]]; then
    mkdir -p "{{ out }}" && cp "$build_dir/zephyr/zmk.uf2" "{{ out }}/$artifact.uf2"
  else
    mkdir -p "{{ out }}" && cp "$build_dir/zephyr/zmk.bin" "{{ out }}/$artifact.bin"
  fi

# build firmware for matching targets
build *expr='all':
  #!/usr/bin/env bash
  set -euo pipefail
  targets=$(just _parse_targets {{ expr }})

  [[ -z $targets ]] && echo "No matching targets found. Aborting..." >&2 && exit 1
  # Process each line: board,shield,snippet,artifact-name,cmake-args
  pack=0
  while IFS=',' read -r board shield _snippet artifact_name cmake_args; do
      just _build_single "${board}" "${shield}" "${_snippet}" "${artifact_name}" "${cmake_args}"
      [[ $artifact_name == corne_left_dual_* ]] && pack=1
  done <<< "$targets"
  # A dual-mode left image was built: repack the left-half UF2s.
  if (( pack )); then just _pack-left; fi

# clear build cache and artifacts
clean:
  rm -rf {{ build }} {{ out }}

# clear all automatically generated files
clean-all: clean
  rm -rf .west zmk


# clear nix cache
clean-nix:
    nix-collect-garbage --delete-old

# initialize west
init:
  #!/usr/bin/env bash
  set -euo pipefail
  west init -l config
  west update
  west zephyr-export

  # add git repo to .gitignore
  while IFS= read -r proj; do
    grep -qxF "/$proj" .gitignore || echo "/$proj" >> .gitignore  # anchored: only the top-level checkouts
  done < <(
    yq  '.manifest.projects[].name' config/west.yml \
    | tr -d '"'
  )

# list build targets
list:
    @just _parse_targets all | sed 's/,*$//' | sort | column

# update west
update:
    west update --fetch-opt=--filter=blob:none

# upgrade zephyr-sdk and python dependencies
upgrade-sdk:
    nix flake update --flake .

# draw the keymap diagram into keymap-drawer/ (corne.keymap only, like CI;
# dual_mode_dongle.keymap just includes it)
draw:
  #!/usr/bin/env bash
  set -euo pipefail
  mkdir -p keymap-drawer
  for km in config/corne.keymap; do
    name=$(basename "$km" .keymap)
    keymap -c keymap_drawer.config.yaml parse -z "$km" > "keymap-drawer/$name.yaml"
    keymap -c keymap_drawer.config.yaml draw "keymap-drawer/$name.yaml" > "keymap-drawer/$name.svg"
    echo "drew keymap-drawer/$name.svg"
  done

# host test for the dual-mode record helpers (PLAN 3.3)
test-dual-mode:
  #!/usr/bin/env bash
  set -euo pipefail
  mkdir -p "{{ build }}/test"
  dm="{{ dual_mode }}"
  cc -std=c11 -Wall -Wextra -Werror -I "$dm/include" \
    "$dm/src/mode_record.c" "$dm/tests/test_mode_record.c" -o "{{ build }}/test/test_mode_record"
  "{{ build }}/test/test_mode_record"
  cc -std=c11 -Wall -Wextra -Werror -I "$dm/stub" \
    "$dm/stub/crc32.c" "$dm/stub/test_crc32.c" -o "{{ build }}/test/test_crc32"
  "{{ build }}/test/test_crc32"

# open the XIAO dongle screen in a desktop window (term PLAN 0.5); args go to the simulator
sim *args:
  #!/usr/bin/env bash
  set -euo pipefail
  ts=$(realpath "${TERM_SCREEN_DIR:-{{ current }}/zmk-term-screen}")
  [[ -d $ts/sim ]] || { echo "$ts has no sim/: move the zmk-term-screen pin or set TERM_SCREEN_DIR" >&2; exit 1; }
  command -v pkg-config >/dev/null && pkg-config --exists sdl2 || {
    echo "SDL2/pkg-config not found: run inside \`nix develop\` (or \`direnv reload\` after flake changes)" >&2; exit 1; }
  sdl_lib=$(pkg-config --variable=libdir sdl2)
  # Simulator options (zmk-term-screen sim/Kconfig): SIM_PERIPHERALS=1 draws the
  # screen for a keyboard that isn't split; SIM_DUMP_STEP=N logs the screen after
  # step N for sim/frame_to_png.py.
  opts="${SIM_PERIPHERALS:-2} ${SIM_DUMP_STEP:--1}"
  # ZMK caches its config dir, and Kconfig values stick in the CMake cache:
  # rebuild from scratch when the fork location or an option changes.
  stamp="{{ build }}/sim/term-screen-src"
  pristine=auto
  [[ -f $stamp && $(<"$stamp") == "$ts $opts" ]] || pristine=always
  LIBRARY_PATH="$sdl_lib${LIBRARY_PATH:+:$LIBRARY_PATH}" \
    west build -p "$pristine" -s zmk/app -d "{{ build }}/sim" -b native_sim//zmk_display_testing -- \
    -DSHIELD=term_screen \
    -DZMK_CONFIG="$ts/sim/config" \
    -DZMK_EXTRA_MODULES="$ts;$ts/sim" \
    -DEXTRA_DTC_OVERLAY_FILE="$ts/sim/sim.overlay" \
    -DEXTRA_CONF_FILE="$ts/sim/sim.conf" \
    -DDTS_EXTRA_CPPFLAGS="-I{{ config }}" \
    -DCONFIG_TERM_SCREEN_SIM_PERIPHERALS="${SIM_PERIPHERALS:-2}" \
    -DCONFIG_TERM_SCREEN_SIM_DUMP_STEP="${SIM_DUMP_STEP:--1}"
  echo "$ts $opts" > "$stamp"
  # SDL's native Wayland window fails here (no Vulkan); go through XWayland.
  env -u WAYLAND_DISPLAY LD_LIBRARY_PATH="$sdl_lib" SDL_VIDEODRIVER=x11 SDL_RENDER_DRIVER=software \
    "{{ build }}/sim/zephyr/zmk.exe" {{ args }}

# build the dual-mode boot stub (PLAN 3.6): .build/stub/stub.{elf,hex,lst}
build-stub:
  "{{ dual_mode }}/scripts/build_stub.sh" "${ZEPHYR_SDK_INSTALL_DIR}/arm-zephyr-eabi/bin/arm-zephyr-eabi" "{{ dual_mode }}" "{{ build }}/stub" nice_nano

# build both dual-mode left images and pack them (PLAN 3.7)
pack-left:
  just build corne_left_dual

# pack the already-built dual-mode left images + stub into firmware/corne_left_dual{,_init}.uf2
_pack-left: build-stub
  python3 -I "{{ dual_mode }}/scripts/pack.py" \
    --board nice_nano \
    --name corne_left_dual \
    --stub "{{ build }}/stub/stub.hex" \
    --central "{{ build }}/corne_left_dual_central/zephyr/zmk.hex" \
    --peripheral "{{ build }}/corne_left_dual_peripheral/zephyr/zmk.hex" \
    --work-dir "{{ build }}/pack" \
    --out-dir "{{ out }}"
