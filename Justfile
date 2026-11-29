# modified from urob's file
default:
    @just --list --unsorted

config := absolute_path('config')
build := absolute_path('.build')
out := absolute_path('firmware')
current := absolute_path('')

# parse build.yaml and filter targets by expression
_parse_targets $expr:
  #!/usr/bin/env bash
  attrs="[.board, .shield, .snippet, .\"artifact-name\", .\"cmake-args\"]"
  filter="(($attrs | map(. // [.]) | combinations), ((.include // {})[] | $attrs)) | join(\",\")"
  echo "$(yq -r "$filter" build.yaml | grep -v "^," | grep -i "${expr/#all/.*}")"

# build firmware for single board & shield combination
_build_single $board $shield $artifact_name='' $cmake_args='' *west_args:
  #!/usr/bin/env bash
  set -euo pipefail
  echo "${board}"
  echo "${shield}"
  artifact="${artifact_name:-${shield:+${shield// /+}-}${board%%/*}}"
  build_dir="{{ build / '$artifact' }}"
  modules=$(yq '.manifest.projects[].name' config/west.yml | tr -d '"' | grep -Ev '^(zmk|zephyr)$' | paste -sd ' ' -)
  modules=$(printf "{{ current }}/%s;" $modules)
  modules=${modules%;}
  echo "Building firmware for $artifact..."
  west build -s zmk/app -d "$build_dir" -b $board -- \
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
      just _build_single "${board}" "${shield}" "${artifact_name}" "${cmake_args}"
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
    grep -qxF "/$proj" .gitignore || echo "/$proj" >> .gitignore  # anchored: config/zephyr/ is tracked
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

# draw keymap diagram(s) into keymap-drawer/
draw:
  #!/usr/bin/env bash
  set -euo pipefail
  mkdir -p keymap-drawer
  for km in config/*.keymap; do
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
  dm="{{ config }}/dual-mode"
  cc -std=c11 -Wall -Wextra -Werror -I "$dm/include" \
    "$dm/src/mode_record.c" "$dm/tests/test_mode_record.c" -o "{{ build }}/test/test_mode_record"
  "{{ build }}/test/test_mode_record"
  cc -std=c11 -Wall -Wextra -Werror -I "{{ current }}/stub" \
    "{{ current }}/stub/crc32.c" "{{ current }}/stub/test_crc32.c" -o "{{ build }}/test/test_crc32"
  "{{ build }}/test/test_crc32"

# build the dual-mode boot stub (PLAN 3.6): .build/stub/stub.{elf,hex,lst}
build-stub:
  #!/usr/bin/env bash
  set -euo pipefail
  bin="${ZEPHYR_SDK_INSTALL_DIR}/arm-zephyr-eabi/bin/arm-zephyr-eabi"
  outdir="{{ build }}/stub"
  mkdir -p "$outdir"
  "$bin-gcc" -mcpu=cortex-m4 -mthumb -Os -std=c11 -Wall -Wextra -Werror \
    -ffreestanding -nostdlib -ffunction-sections -fdata-sections \
    -I "{{ config }}/dual-mode/include" -I "{{ current }}/stub" \
    -T "{{ current }}/stub/stub.ld" -Wl,--gc-sections \
    "{{ current }}/stub/stub.c" "{{ current }}/stub/crc32.c" "{{ config }}/dual-mode/src/mode_record.c" \
    -o "$outdir/stub.elf"
  "$bin-objcopy" -O ihex "$outdir/stub.elf" "$outdir/stub.hex"
  "$bin-objdump" -d "$outdir/stub.elf" > "$outdir/stub.lst"
  "$bin-size" "$outdir/stub.elf"
  size=$("$bin-size" -A "$outdir/stub.elf" | awk '$1==".text"{print $2}')
  if (( size > 4064 )); then echo "stub too big: $size B > 4064 B" >&2; exit 1; fi
  echo "stub: $size B of 4064 B (last 32 B: manifest)"

# build both dual-mode left images and pack them (PLAN 3.7)
pack-left:
  just build corne_left_dual

# pack the already-built dual-mode left images + stub into firmware/corne_left_dual{,_init}.uf2
_pack-left: build-stub
  python3 -I "{{ current }}/scripts/pack_left.py" \
    --stub "{{ build }}/stub/stub.hex" \
    --central "{{ build }}/corne_left_dual_central/zephyr/zmk.hex" \
    --peripheral "{{ build }}/corne_left_dual_peripheral/zephyr/zmk.hex" \
    --uf2conv "{{ current }}/zephyr/scripts/build/uf2conv.py" \
    --work-dir "{{ build }}/pack" \
    --out-dir "{{ out }}"
