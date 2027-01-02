-- Docs: https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- To check class name, open the app and run:
-- hyprctl clients

hl.layer_rule({
	match = { namespace = "rofi" },
	animation = "fade",
	ignore_alpha = 0.00,
	blur = true,
})

-- Opacity rules for all windows except fullscreen
hl.window_rule({
	match = { class = ".*" },
	opacity = "0.7 override",
})

hl.window_rule({
	match = { class = ".*", fullscreen = true },
	opacity = "1.0 override",
})

local special_size = "1536 864"

local function special_float(name, class)
	hl.window_rule({ name = name, match = { class = class }, float = true, center = true, size = special_size })
end

special_float("spotify", "Spotify")
special_float("discord", "discord")
special_float("code", "code-oss")

hl.window_rule({ match = { class = "kitty" }, suppress_event = "maximize" })

hl.window_rule({
	name = "file-picker-float",
	match = { class = "^(xdg-desktop-portal-gtk)$" },
	float = true,
	center = true,
	size = "800 800",
})

hl.window_rule({
	name = "float-pavucontrol",
	match = { class = "^(pavucontrol)$" },
	float = true,
})

hl.window_rule({
	name = "float-nm-connection-editor",
	match = { class = "^(nm-connection-editor)$" },
	float = true,
})

hl.window_rule({
	name = "float-blueman-manager",
	match = { class = "^(blueman-manager)$" },
	float = true,
})

hl.window_rule({
	name = "float-open-file",
	match = { title = "^(Open File)$" },
	float = true,
})

hl.window_rule({
	name = "float-save-file",
	match = { title = "^(Save File)$" },
	float = true,
})

hl.window_rule({
	name = "idle-inhibit-fullscreen",
	match = { class = ".*" },
	idle_inhibit = "fullscreen",
})

hl.layer_rule({
	match = { namespace = "dashboard" },
	ignore_alpha = 0.20,
	blur = true,
})

hl.layer_rule({
	match = { namespace = "notification" },
	ignore_alpha = 0.20,
	blur = true,
})

hl.layer_rule({
	match = { namespace = "notificationCenter" },
	ignore_alpha = 0.20,
	blur = true,
})
