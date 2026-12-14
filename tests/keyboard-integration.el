;;; keyboard-integration.el --- Exercise Kitty packets -*- lexical-binding: t; no-byte-compile: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

(require 'ert)
(require 'kitty-bridge-keyboard)
(require 'kkp)
(require 'reverse-im)
(setq reverse-im-input-methods '("russian-computer")
      reverse-im-cache-file nil)
(reverse-im-mode 1)

(defun kitty-bridge-test--decode (packet)
  (let ((unread-command-events (string-to-list packet)))
    (kitty-bridge-keyboard--decode nil)))

(ert-deftest kitty-bridge-russian-shortcuts ()
  (dolist (case '(("1095::120;5u" . "C-x")
                  ("1072::102;5u" . "C-f")
                  ("1099::115;5u" . "C-s")
                  ("1095::120;3u" . "M-x")
                  ("1072u" . "а")
                  ("1072:1040;2u" . "А")))
    (should (equal (kitty-bridge-test--decode (car case))
                   (vconcat (kbd (cdr case)))))))

(ert-deftest kitty-bridge-russian-prefix ()
  (let ((unread-command-events
         (append (kitty-bridge-test--decode "1095::120;5u")
                 (kitty-bridge-test--decode "1072::102;5u") nil)))
    (should (equal (read-key-sequence-vector nil) (vconcat (kbd "C-x C-f"))))))

(ert-deftest kitty-bridge-russian-disabled-mode ()
  (let ((reverse-im-mode nil))
    (should (equal (kitty-bridge-test--decode "1072::102;5u") (vconcat (kbd "C-а"))))))

(ert-deftest kitty-bridge-ordinary-decoder-untouched ()
  (should (equal (kkp--translate-terminal-input (string-to-list "1072::102;5u"))
                 (vconcat (kbd "C-а")))))

(ert-deftest kitty-bridge-xf86-tools ()
  (should (equal (kitty-bridge-test--decode "60000u") [XF86Tools])))

(ert-deftest kitty-bridge-transient-russian-prefix ()
  (skip-unless (require 'transient-keymap-fix nil t))
  (let ((transient--transient-map (make-sparse-keymap))
        (input-decode-map (make-sparse-keymap))
        (unread-command-events (append "\e[1075::117u\e[1096::105u" nil)))
    (define-key transient--transient-map "ui" #'ignore)
    (transient-keymap-fix--patch-map)
    (define-key input-decode-map "\e[" #'kitty-bridge-keyboard--decode)
    (let ((overriding-terminal-local-map transient--transient-map))
      (should (eq (key-binding (read-key-sequence-vector nil)) #'ignore)))))

;;; keyboard-integration.el ends here
