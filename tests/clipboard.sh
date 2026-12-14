#!/usr/bin/env bash
set -euo pipefail
runtime=$(mktemp -d)
export XDG_RUNTIME_DIR="$runtime" WAYLAND_DISPLAY=kitty-bridge-test
unset WAYLAND_SOCKET
weston --backend=x11 --renderer=pixman --socket="$WAYLAND_DISPLAY" --idle-time=0 --no-config >"$runtime/weston.log" 2>&1 &
wpid=$!
trap 'kill "$wpid" 2>/dev/null || true; wait "$wpid" || true; rm -rf "$runtime"' EXIT
for i in {1..60};do if test -S "$runtime/$WAYLAND_DISPLAY"; then break; fi; sleep .1; done
test -S "$runtime/$WAYLAND_DISPLAY" || { cat "$runtime/weston.log"; exit 1; }
sleep .7
emacs -Q --batch -L . -l kitty-bridge-clipboard --eval '(progn
(setq kitty-bridge-mode t)
(set-frame-parameter nil (quote kitty-bridge-active) (quote (clipboard)))
(kitty-bridge-clipboard--enable (selected-frame))
(let ((file (expand-file-name "images/splash.png" data-directory)))
 (with-temp-buffer (set-buffer-multibyte nil)
  (insert-file-contents-literally file)
  (unless (eq 0 (call-process "timeout" file nil nil "3" "wl-copy" "--type" "image/png")) (error "wl-copy"))
  (unless (equal (buffer-string) (gui-backend-get-selection (quote CLIPBOARD) (quote image/png))) (error "png"))
  (princ "PNG matched\n")))
(gui-backend-set-selection (quote CLIPBOARD) "Привет Kitty\n")
(unless (equal (gui-backend-get-selection (quote CLIPBOARD) (quote STRING)) "Привет Kitty\n") (error "text"))
(unless (null (gui-backend-get-selection (quote CLIPBOARD) (quote image/png))) (error "stale image"))
(princ "UTF-8 matched and old PNG gone\n"))'
