# Test guide

Run targets from the repository root. [Makefile](../Makefile) uses
`emacs -Q` and the integration targets also initialize installed ELPA packages.

| Command | Coverage | Requirements |
| --- | --- | --- |
| `make clean compile test` | Byte compilation with warnings as errors, ERT, mocked clipboard and cropped placements | Emacs 30.1+ |
| `make integration` | Raw Kitty packets, Russian shortcuts, ordinary text, optional nested Transient bindings | kkp, reverse-im, optional transient-keymap-fix |
| `make smoke` | Two Kitty clients, a PNG preview, detach, restart and final cleanup | Bash, Xvfb, xauth, Kitty, Emacs and matching emacsclient, kkp, kitty-graphics, ImageMagick |
| `make clipboard` | Byte-for-byte PNG, UTF-8 with newline and no stale PNG after a text copy | Bash, Xvfb, xauth, Weston with X11 backend, wl-clipboard, GNU timeout |

Pass extra checkout paths with `EXTRA_LOAD_PATH="-L /path/to/kkp -L /path/to/kitty-graphics"`
for integration or smoke runs. The optional Transient test can skip if its
package is absent. Report skips explicitly.

Keep tests independent of the contributor's current buffers and clipboard.
The daemon script uses a unique server name and temporary runtime directory.
The Wayland script creates a private compositor and socket. Run both via
their Make targets. Never point them at a running user's server or socket.

For a manual check, start one GUI frame and one Kitty client on a disposable
daemon. Verify text input, modified keys, a nested Transient suffix and
mouse scrolling. Show an image, scroll one row beyond each edge, resize,
close the TTY and verify that GUI copy and paste still work.
