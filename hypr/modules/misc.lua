hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        allow_session_lock_restore = true,
        -- Keep drawing the desktop under the lock surface. Without this the
        -- compositor stops rendering the workspace while locked, so a
        -- translucent lock surface shows black and the windows can only be
        -- replaced, never faded. lock/LockSurface.qml uses it to crossfade the
        -- wallpaper in over the live desktop; see docs/LOCK-MORPH.md.
        session_lock_xray = true,
    },
})