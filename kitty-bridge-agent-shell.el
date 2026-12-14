;;; kitty-bridge-agent-shell.el --- Send clipboard images to agent-shell -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Loaded by kitty-bridge-mode on Kitty terminals.

;;; Code:

(require 'kitty-bridge)
(require 'select)

(declare-function agent-shell--shell-buffer "agent-shell")
(declare-function agent-shell--dot-subdir "agent-shell")
(declare-function agent-shell--get-files-context "agent-shell")
(declare-function agent-shell-insert "agent-shell")

(defun kitty-bridge-agent-shell--yank (original &rest args)
  "Yank a PNG in the managed client, otherwise call ORIGINAL with ARGS."
  (if-let* (((kitty-bridge--active-p 'agent-shell))
            ((kitty-bridge--active-p 'clipboard))
            (png (gui-backend-get-selection 'CLIPBOARD 'image/png))
            ((string-prefix-p "\211PNG\r\n\032\n" png)))
      (let* ((shell (agent-shell--shell-buffer))
             (dir (with-current-buffer shell (agent-shell--dot-subdir "screenshots")))
             (coding-system-for-write 'binary)
             (file (make-temp-file (expand-file-name "clipboard-" dir) nil ".png" png)))
        (agent-shell-insert :shell-buffer shell
                            :text (agent-shell--get-files-context :files (list file))))
    (apply original args)))

(defun kitty-bridge-agent-shell--enable (_frame)
  (advice-add 'agent-shell-yank-dwim :around #'kitty-bridge-agent-shell--yank))

(defun kitty-bridge-agent-shell--disable (frame)
  (unless (kitty-bridge--other-frame-p 'agent-shell frame)
    (advice-remove 'agent-shell-yank-dwim #'kitty-bridge-agent-shell--yank)))

(provide 'kitty-bridge-agent-shell)
;;; kitty-bridge-agent-shell.el ends here
