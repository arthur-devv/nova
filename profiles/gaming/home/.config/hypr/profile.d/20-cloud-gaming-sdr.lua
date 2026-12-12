-- Keep browser-based cloud gaming (Amazon Luna) in SDR instead of advertising
-- automatic HDR in fullscreen.
hl.window_rule({ name = "luna-sdr-fullscreen", match = { class = "^google-chrome$", title = ".*Amazon Luna.*" }, no_auto_hdr = true })
