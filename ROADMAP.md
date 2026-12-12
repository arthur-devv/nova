# Nova roadmap

The public beta focuses on a dependable desktop on Arch Linux with Hyprland's
Lua configuration. These priorities are open for feedback. They are not
release dates or promises.

## Now · Verify the beta on real hardware

- [Laptop results](https://github.com/arthur-devv/nova/issues/1): battery,
  brightness keys and power profiles have only been checked with automated
  tests so far.
- [Bluetooth and Ethernet](https://github.com/arthur-devv/nova/issues/2):
  pairing, connecting and disconnecting from the network panel on real devices.
- [SDDM login theme](https://github.com/arthur-devv/nova/issues/3): preview it on
  a real greeter before more people enable it.

## Next · Smoother upgrades and documentation

- [Wallpaper restore for existing settings](https://github.com/arthur-devv/nova/issues/4):
  add the start-up entry when an older settings file is migrated.
- [Your own wallpapers](https://github.com/arthur-devv/nova/issues/5): a short
  guide to wallpaper folders and the Appearance page.

## Before 1.0

Keep the fresh-install test and the full check suite passing, review beta
reports (especially lost settings, start-up failures and lock-screen
problems), and decide on packaging (for example an AUR package) once the
installer has been used on more machines.

Start with the [contribution guide](CONTRIBUTING.md),
[choose an issue](https://github.com/arthur-devv/nova/issues) or
[discuss priorities](https://github.com/arthur-devv/nova/discussions).
