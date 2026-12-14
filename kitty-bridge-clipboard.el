;;; kitty-bridge-clipboard.el --- Wayland text and PNG clipboard -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Loaded by kitty-bridge-mode on Kitty terminals.

;;; Code:

(require 'kitty-bridge)
(require 'select)

(defun kitty-bridge-clipboard--available-p ()
  "Return non-nil if Wayland clipboard commands can be used locally."
  (and (getenv "WAYLAND_DISPLAY")
       (seq-every-p #'executable-find '("wl-copy" "wl-paste" "timeout"))))

(defun kitty-bridge-clipboard--read (target)
  "Read TARGET from the local clipboard, preserving PNG bytes."
  (with-temp-buffer
    (let* ((default-directory temporary-file-directory)
           (png (eq target 'image/png))
           (coding-system-for-read (if png 'binary 'utf-8-unix)))
      (when png (set-buffer-multibyte nil))
      (pcase (call-process "timeout" nil '(t nil) nil "-k" "1" "3"
                           "wl-paste" "-n" "-t" (if png "image/png" "text"))
        (0 (unless (zerop (buffer-size)) (buffer-string)))
        (1 nil)
        (_ (user-error "Could not read the Wayland clipboard"))))))

(defun kitty-bridge-clipboard--get (original selection target)
  "Read supported clipboard targets or delegate to ORIGINAL."
  (if (and (kitty-bridge--active-p 'clipboard) (eq selection 'CLIPBOARD)
           (memq target '(STRING UTF8_STRING image/png)))
      (kitty-bridge-clipboard--read target)
    (funcall original selection target)))

(defun kitty-bridge-clipboard--set (original selection text)
  "Copy TEXT on Wayland or delegate to ORIGINAL."
  (if (and (kitty-bridge--active-p 'clipboard) (eq selection 'CLIPBOARD) (stringp text))
      (let ((coding-system-for-write 'utf-8-unix)
            (default-directory temporary-file-directory))
        (unless (eq 0 (call-process-region (substring-no-properties text) nil
                                           "timeout" nil nil nil "-k" "1" "3"
                                           "wl-copy" "-t" "text/plain;charset=utf-8"))
          (message "Wayland copy failed. Text remains in the Emacs kill ring")))
    (funcall original selection text)))

(defun kitty-bridge-clipboard--enable (_frame)
  (unless (kitty-bridge-clipboard--available-p)
    (user-error "Need WAYLAND_DISPLAY, wl-copy, wl-paste and timeout"))
  (advice-add 'gui-backend-get-selection :around #'kitty-bridge-clipboard--get)
  (advice-add 'gui-backend-set-selection :around #'kitty-bridge-clipboard--set))

(defun kitty-bridge-clipboard--disable (frame)
  (unless (kitty-bridge--other-frame-p 'clipboard frame)
    (advice-remove 'gui-backend-get-selection #'kitty-bridge-clipboard--get)
    (advice-remove 'gui-backend-set-selection #'kitty-bridge-clipboard--set)))

(provide 'kitty-bridge-clipboard)
;;; kitty-bridge-clipboard.el ends here
