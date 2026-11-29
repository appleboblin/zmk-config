/*
 * Corne dual-mode: &dm_layer, the receiving end of the layer relay
 * (SPEC §5.10). Present on every image so the dongle's invoke always finds
 * it; only a half with CONFIG_ZMK_DUAL_MODE_LAYER_DISPLAY acts on it.
 */

#define DT_DRV_COMPAT zmk_behavior_dual_mode_layer

#include <zephyr/device.h>

#include <drivers/behavior.h>
#include <zmk/behavior.h>

#if IS_ENABLED(CONFIG_ZMK_DUAL_MODE_LAYER_DISPLAY)
#include <dual_mode/layer.h>

ZMK_EVENT_IMPL(dual_mode_layer_changed);

static uint8_t current_layer = DUAL_MODE_LAYER_UNKNOWN;

uint8_t dual_mode_layer_get(void) { return current_layer; }
#endif

#if DT_HAS_COMPAT_STATUS_OKAY(DT_DRV_COMPAT)

#if IS_ENABLED(CONFIG_ZMK_SPLIT_BLE)
#include <zmk/split/bluetooth/service.h>
BUILD_ASSERT(sizeof(DEVICE_DT_NAME(DT_DRV_INST(0))) <= ZMK_SPLIT_RUN_BEHAVIOR_DEV_LEN,
             "dual-mode: behavior node name too long for the BLE split protocol (max 8 chars)");
#endif

static int on_keymap_binding_pressed(struct zmk_behavior_binding *binding,
                                     struct zmk_behavior_binding_event event) {
#if IS_ENABLED(CONFIG_ZMK_DUAL_MODE_LAYER_DISPLAY)
    current_layer = (uint8_t)binding->param1;
    raise_dual_mode_layer_changed((struct dual_mode_layer_changed){.layer = current_layer});
#endif
    return ZMK_BEHAVIOR_OPAQUE;
}

static int on_keymap_binding_released(struct zmk_behavior_binding *binding,
                                      struct zmk_behavior_binding_event event) {
    return ZMK_BEHAVIOR_OPAQUE;
}

static const struct behavior_driver_api behavior_dual_mode_layer_driver_api = {
    .binding_pressed = on_keymap_binding_pressed,
    .binding_released = on_keymap_binding_released,
    .locality = BEHAVIOR_LOCALITY_CENTRAL,
#if IS_ENABLED(CONFIG_ZMK_BEHAVIOR_METADATA)
    .get_parameter_metadata = zmk_behavior_get_empty_param_metadata,
#endif
};

BEHAVIOR_DT_INST_DEFINE(0, NULL, NULL, NULL, NULL, POST_KERNEL,
                        CONFIG_KERNEL_INIT_PRIORITY_DEFAULT, &behavior_dual_mode_layer_driver_api);

#endif /* DT_HAS_COMPAT_STATUS_OKAY(DT_DRV_COMPAT) */
