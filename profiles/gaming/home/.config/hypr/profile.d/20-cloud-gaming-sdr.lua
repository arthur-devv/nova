-- Keep browser-based cloud gaming (Amazon Luna) in SDR instead of advertising
-- automatic HDR in fullscreen.
hl.window_rule({ name = "luna-sdr-fullscreen", match = { class = "^google-chrome$", title = ".*Amazon Luna.*" }, no_auto_hdr = true })

-- Chrome's YouTube app can request wide gamut on 8-bit SDR outputs.
-- Match the app ID across Chrome profiles without affecting other windows.
hl.window_rule({
    name = "youtube-sdr-fullscreen",
    match = { class = "^chrome-agimnkijcaahngcdmfeangaknmldooml-.+$" },
    no_auto_hdr = true,
})
