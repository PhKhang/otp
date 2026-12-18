![Asteri on menu bar](images/menu_bar.png)
# Asteri

An OTP generator that lives in the menu bar, for macOS.

## Features

- Simple, light and fast: one icon in the menu bar, no window, no Dock icon, native Swift with no dependencies, ~150 KB app size, starts in ~80 ms
- Instantly copy your default code by clicking the menu bar icon
- See how many seconds the code has left on hover
- See all your codes on right click, pick the default one for copy, rename or delete them
- Import and export codes in `otpauth://` links format
- Codes live in the macOS Keychain
- Start at login, if you want it

## Requirements

- macOS 26 or later
- Xcode Command Line Tools, to build it (`xcode-select --install`)

## Build and run

```sh
./build.sh # Build and run the app
open build/Asteri.app
```

To keep it around, drag `build/Asteri.app` into Applications. To quit, right-click the icon and pick Quit Asteri.

## Future features

- [ ] Scan a QR code shown on screen with Google Authenticator export support
- [ ] Add a code by hand (paste an `otpauth://` link or a secret key)
- [ ] Touch ID before showing or exporting codes
- [ ] Clear the clipboard ~30 s after copying if it still holds the code
- [ ] Reduce memory: avoid the ~5 MB SF Symbol cache built up by the countdown icons

## License

MIT, see [LICENSE](LICENSE).
