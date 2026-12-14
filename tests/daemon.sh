#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
export XDG_RUNTIME_DIR="$tmp"
name=bridge-check-$$
client() { emacsclient -s "$name" -e "$1"; }
cleanup() {
  client '(kill-emacs)' >/dev/null 2>&1 || true
  wait "$daemon" || true
  tail -20 "$tmp/emacs.log"
  rm -rf "$tmp"
}
emacs -Q --fg-daemon="$name" --eval "(progn (require 'package) (setq native-comp-jit-compilation nil) (package-initialize))" -L . "$@" --eval "(progn (require 'kitty-bridge) (setq kitty-bridge-preview-modes '(fundamental-mode)) (kitty-bridge-mode 1))" >"$tmp/emacs.log" 2>&1 &
daemon=$!
trap cleanup EXIT
for i in {1..100}; do if client '(featurep (quote kitty-bridge))' 2>/dev/null | grep -q '^t'; then break; fi; sleep .1; done
client '(progn (defun bridge-test-frames () (seq-filter (lambda (f) (frame-parameter f (quote kitty-bridge-active))) (frame-list))) (defun bridge-test-state () (mapcar (lambda (f) (with-selected-frame f (list (frame-parameter f (quote kitty-bridge-active)) (eq (lookup-key input-decode-map "\e[") (quote kitty-bridge-keyboard--decode))))) (bridge-test-frames))) (bridge-test-state))'
for i in 1 2; do
  kitty --config NONE -o linux_display_server=x11 -o shell_integration=disabled emacsclient -s "$name" -t >"$tmp/kitty-$i.log" 2>&1 &
  sleep 1.8
  client '(bridge-test-state)'
  client "(= (length (bridge-test-frames)) $i)" | grep -q '^t' || { cat "$tmp/kitty-$i.log"; exit 1; }
done
client '(seq-every-p (lambda (info) (and (memq (quote keyboard) (car info)) (memq (quote graphics) (car info)) (cadr info))) (bridge-test-state))' | grep -q '^t'
client '(with-selected-frame (car (bridge-test-frames)) (switch-to-buffer (get-buffer-create "*Preview*")) (fundamental-mode) (insert "![demo](" (expand-file-name "images/splash.png" data-directory) ")\n") (goto-char 1))'
sleep 1
client '(with-current-buffer "*Preview*" (let ((ov (car kitty-graphics--overlays))) (and ov (overlay-get ov (quote kitty-bridge-pixel-size)) (overlay-get ov (quote kitty-bridge-rows)) t)))' | grep -q '^t'
client '(delete-frame (car (bridge-test-frames)) t)'
sleep .5
client '(bridge-test-state)'
client '(and (= 1 (length (bridge-test-frames))) (cadar (bridge-test-state)) kitty-graphics-mode)' | grep -q '^t'
client '(kitty-bridge-restart)'
sleep 1.3
client '(bridge-test-state)'
client '(and (= 1 (length (bridge-test-frames))) (cadar (bridge-test-state)) kitty-graphics-mode)' | grep -q '^t'
client '(delete-frame (car (bridge-test-frames)) t)'
sleep .5
client '(list (length (bridge-test-frames)) kitty-graphics-mode (and (advice-member-p (quote kitty-bridge-keyboard--symbol-keys) (quote display-symbol-keys-p)) t))' | grep -q '^(0 nil nil)'
echo "Two Kitty clients, restart and teardown passed"
