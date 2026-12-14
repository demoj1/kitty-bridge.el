# Kitty Bridge for Emacs

Use one Emacs daemon from a graphical desktop and from Kitty. Open a terminal
client with `emacsclient -t`. The bridge attaches to frames reporting
`xterm-kitty`, including clients created after startup.

- Decode Kitty keyboard packets and preserve mouse, paste and function keys.
- Copy and paste UTF-8 text through Wayland.
- Paste PNG screenshots into agent-shell as file references.
- Display local images in chat and crop the preview at either edge of a window.
- Translate modified keys with reverse-im while keeping ordinary text in the active layout.

## Install

Requires Emacs 30.1 or later and Git. Tested on Linux with Emacs 31.2 and Kitty 0.51.1.
Put this in the init file used by your daemon.

```emacs-lisp
(use-package kitty-bridge
  :vc (:url "https://github.com/demoj1/kitty-bridge.el" :rev :newest)
  :demand t
  :config
  (kitty-bridge-install-dependencies)
  (kitty-bridge-mode 1))
```

The installer uses `package-vc` to fetch missing keyboard and graphics
dependencies at the tested revisions below. It leaves installed versions
alone. Skip that line if you manage dependencies yourself. Enabling the mode
alone never downloads anything.

For a local checkout, put the directory containing [kitty-bridge.el](kitty-bridge.el)
on `load-path`, run `(require 'kitty-bridge)`, then run
`M-x kitty-bridge-install-dependencies` and `M-x kitty-bridge-mode`.

## Modules

| Module | What it uses |
| --- | --- |
| [keyboard](kitty-bridge-keyboard.el) | [kkp 0.4](https://github.com/benotn/kkp/tree/f6e9f8166995591a3ac1f62c79deebe93865ac49) for decoding. Let the bridge own the protocol and keep `global-kkp-mode` off. |
| [display](kitty-bridge-display.el) | Emacs face colors and optional text fallback for Prettify Symbols. |
| [clipboard](kitty-bridge-clipboard.el) | A Wayland session with `WAYLAND_DISPLAY`, `wl-copy`, `wl-paste` and GNU `timeout` available to the Emacs process. |
| [agent-shell](kitty-bridge-agent-shell.el) | Optional [agent-shell](https://github.com/xenodium/agent-shell) integration. Its image yank uses the clipboard module and writes PNGs to the shell's screenshots directory. |
| [graphics](kitty-bridge-graphics.el) | [kitty-graphics 1.4.0](https://github.com/cashmeredev/kitty-graphics.el/tree/7f3a3a187d01e464920248651bccd6094bdd8bf5) and ImageMagick. Direct Kitty placement supports partial previews. |

For non-Latin layouts configure `reverse-im-mode` as usual. The optional
[transient-keymap-fix](https://github.com/demoj1/transient-keymap-fix)
package handles unmodified multi-key Transient suffixes such as
`г ш` for `u i`. Enable that package separately if you use it.

The preview scanner reads local absolute paths in Markdown links and
`@/path/image.png` or `@"/path with spaces/image.png"` references.
It skips remote paths. A preview sends image data to the terminal.
Enable previews only in buffers where that is appropriate. The default
scope is agent-shell and its viewports. Other major modes are opt-in.

## Configure

Use `M-x customize-group RET kitty-bridge RET` or set variables before enabling
the mode. The default module list includes all five modules. A missing
dependency leaves the affected module inactive and logs a message.

```emacs-lisp
(setq kitty-bridge-modules '(keyboard display clipboard)
      kitty-bridge-setup-delay 0.5
      kitty-bridge-hide-frame-label t
      kitty-bridge-cursor-color "#ff00ff")
```

To add Markdown previews, include `graphics` in the list and configure
`kitty-bridge-preview-modes`, for example `'(markdown-mode)`.
Preview limits default to 68 columns and 18 rows, capped at half the window
height. Customize `kitty-bridge-preview-columns` and `kitty-bridge-preview-rows`
to change those limits.

## Troubleshooting

- Run `M-x kitty-bridge-doctor` in the affected frame for module, executable
  and package availability. It does not read clipboard contents.
- Run `M-x kitty-bridge-restart` after changing settings. Use
  `M-x kitty-bridge-mode` to turn everything off.
- Check that Kitty passes the shortcut to Emacs. Kitty shortcuts take priority.
  If you use custom mappings, the packet `CSI 60000 u` maps to `<XF86Tools>`.
- If a daemon started outside Wayland, check its environment. A multiplexer
  that exposes a different terminal type is outside the auto-detection scope.

## Development

See [AGENTS.md](AGENTS.md) for the module lifecycle and [tests/AGENTS.md](tests/AGENTS.md)
for test dependencies. `make compile test` runs offline with stock Emacs.
`make integration smoke clipboard` exercises the optional integrations.

Licensed under [GPL-3.0-or-later](LICENSE).
