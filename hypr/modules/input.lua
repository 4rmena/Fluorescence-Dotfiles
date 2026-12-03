-- Keyboard, mouse, touchpad, and cursor.
-- kb_layout is intentionally a single layout: a two-layout setup kept leaving the
-- keyboard on the wrong group with no keybind to switch back.

hl.config({
    input = {
        kb_layout = "us",
        accel_profile = "flat",
        sensitivity = 0.5,
        scroll_factor = 0.95,
        natural_scroll = false,
        left_handed = false,

        numlock_by_default = false,
        repeat_rate = 35,

        touchpad = {
            natural_scroll = true,
            scroll_factor = 0.52,
            clickfinger_behavior = false,
            disable_while_typing = false,
        },
    },

    cursor = {
        no_hardware_cursors = 1,
        inactive_timeout = 2,
        hide_on_key_press = true,
    }
})