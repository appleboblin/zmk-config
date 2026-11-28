/*
 * Corne dual-mode: mode record layout (SPEC §5.4).
 * Shared by the firmware (config/dual-mode/) and the boot stub (stub/).
 */

#pragma once

#include <stdint.h>

/* "DMOD" */
#define DUAL_MODE_MAGIC 0x444D4F44u

enum dual_mode {
    DUAL_MODE_STANDALONE = 1,
    DUAL_MODE_DONGLE = 2,
};

/* First 8 bytes of dual_mode_partition. */
struct dual_mode_record {
    uint32_t magic;
    uint32_t mode;
};
