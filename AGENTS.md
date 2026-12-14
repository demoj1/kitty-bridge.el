# Working on Kitty Bridge

This repository is an Emacs Lisp package for Kitty TTY frames, including
multiple clients sharing one daemon with GUI and other terminal frames.

## Boundaries

- [kitty-bridge.el](kitty-bridge.el) owns the global switch, frame detection,
  delayed setup, module list, dependency installer and doctor command.
- Each module lives in `kitty-bridge-NAME.el` and provides
  `kitty-bridge-NAME--enable` and `kitty-bridge-NAME--disable`. Both receive
  the target frame with that frame selected. The dispatcher records successful
  modules in the frame parameter `kitty-bridge-active` and unwinds them in
  reverse order. A failed module must be safe to disable after partial setup.
- A frame and a terminal have different lifetimes. Share the keyboard state
  across frames of one terminal. Restore CSI handling and pop the protocol
  once on the final detach. Preserve unrelated mouse mappings and global modes.
- Scope global advice to managed frames. Remove only hooks, advice, overlays
  and timers this package owns. Avoid new anonymous hooks on reload.
- Keep clipboard calls bounded. Preserve PNG bytes and UTF-8 newlines. A text
  yank after an image must reach the original agent-shell handler.
- Graphics redraw runs frequently. Keep file operations out of redisplay,
  coalesce work with a window timer and restrict scans to visible text.
  Rows belonging to one preview must be independently scrollable.
- Keep third-party sources external. The keyboard and graphics modules use
  private functions of their respective packages. When updating a revision in
  `kitty-bridge--dependencies`, verify the call signatures, update the README
  and run the integration checks with clean checkouts.

## Change process

1. Reproduce the issue with a failing test in [tests](tests/AGENTS.md).
2. Keep changes local to the responsible module. Use lexical binding, public
   names prefixed with `kitty-bridge-` and private names containing `--`.
   Reserve comments for non-obvious constraints. Keep package loading offline.
3. Run `make clean compile test` and the relevant integration targets. For
   lifecycle changes always test two TTY clients and verify that closing one
   leaves the other working.
4. Review `git diff --check` and the published file list. Exclude compiled
   files, local paths, private configuration, screenshots and logs.
5. Keep personal launchers and dotfiles outside the package. Changes to a
   user's running daemon and publication require the user's authorization.
