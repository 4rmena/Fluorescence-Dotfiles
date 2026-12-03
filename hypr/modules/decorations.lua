hl.config({ render = { expand_undersized_textures = false } })

hl.config({
    general = {

        layout = "dwindle",

        border_size = 0,
        gaps_in = 1,
        gaps_out = {
            top = 10,
            bottom = 8,
            right = 8,
            left = 8,
        },
        
        resize_on_border = true,
        allow_tearing = false,

    },

    dwindle = { 
        force_split = 2, 
        preserve_split = true,
    },

    decoration = {
        rounding = 0,

        dim_strength = 0.5,
        dim_around = 0.1,
        dim_inactive = true,
        
        blur = { enabled = true,

            size = 5,
            passes = 2,
            vibrancy = 0.2,
        },
        
        shadow = { enabled = false },
    },

    animations = { enabled = true },
})

-- OLED-friendly shader: fades only near-black to pure black.
hl.config({
    decoration = {
        screen_shader = os.getenv("HOME") .. "/.config/hypr/shaders/oled.frag",
    },
})
