/*
 * Corne dual-mode: &dual_mode behavior (SPEC §5.5).
 *
 * Runs on the central, so it works from a key on either half:
 *   - left half (store enabled): toggle the stored mode and reboot
 *   - dongle (split central, no store): forward to every peripheral; the
 *     left half acts on it, the right half ignores it
 *   - right half (peripheral, no store): no-op
 */

#define DT_DRV_COMPAT zmk_behavior_dual_mode

#include <zephyr/device.h>
#include <zephyr/logging/log.h>
#include <zephyr/sys/reboot.h>

#include <drivers/behavior.h>
#include <zmk/behavior.h>

#include <dual_mode/mode.h>

#if !IS_ENABLED(CONFIG_ZMK_DUAL_MODE_STORE) && IS_ENABLED(CONFIG_ZMK_SPLIT) &&                     \
    IS_ENABLED(CONFIG_ZMK_SPLIT_ROLE_CENTRAL)
#define DUAL_MODE_FORWARD 1
#include <zmk/split/central.h>
#endif

LOG_MODULE_DECLARE(zmk, CONFIG_ZMK_LOG_LEVEL);

#if DT_HAS_COMPAT_STATUS_OKAY(DT_DRV_COMPAT)

static int on_keymap_binding_pressed(struct zmk_behavior_binding *binding,
                                     struct zmk_behavior_binding_event event) {
#if IS_ENABLED(CONFIG_ZMK_DUAL_MODE_STORE)
    enum dual_mode next = dual_mode_toggle(dual_mode_store_get());

    /* On a failed write, stay in the current mode: no reboot. */
    if (dual_mode_store_set(next) == 0) {
        sys_reboot(SYS_REBOOT_COLD);
    }
#elif defined(DUAL_MODE_FORWARD)
    for (uint8_t source = 0; source < BLE_PERIPHERAL_COUNT; source++) {
        /* Slots without a connected half return an error; nothing to do. */
        zmk_split_central_invoke_behavior(source, binding, event, true);
    }
#else
    LOG_DBG("&dual_mode: nothing to do on this half");
#endif

    return ZMK_BEHAVIOR_OPAQUE;
}

static int on_keymap_binding_released(struct zmk_behavior_binding *binding,
                                      struct zmk_behavior_binding_event event) {
    return ZMK_BEHAVIOR_OPAQUE;
}

static const struct behavior_driver_api behavior_dual_mode_driver_api = {
    .binding_pressed = on_keymap_binding_pressed,
    .binding_released = on_keymap_binding_released,
    .locality = BEHAVIOR_LOCALITY_CENTRAL,
#if IS_ENABLED(CONFIG_ZMK_BEHAVIOR_METADATA)
    .get_parameter_metadata = zmk_behavior_get_empty_param_metadata,
#endif
};

BEHAVIOR_DT_INST_DEFINE(0, NULL, NULL, NULL, NULL, POST_KERNEL,
                        CONFIG_KERNEL_INIT_PRIORITY_DEFAULT, &behavior_dual_mode_driver_api);

#endif /* DT_HAS_COMPAT_STATUS_OKAY(DT_DRV_COMPAT) */
