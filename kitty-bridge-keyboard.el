;;; kitty-bridge-keyboard.el --- Kitty keyboard protocol and layout support -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Loaded by kitty-bridge-mode on Kitty terminals.

;;; Code:

(require 'kitty-bridge)
(require 'xt-mouse)

(defvar kkp--key-prefixes)
(defvar kkp--non-printable-keys-with-u-terminator)
(defvar kkp-alternatives-map)
(defvar reverse-im-modifiers)
(declare-function kkp--process-keys "kkp" (first-byte))
(declare-function reverse-im--translation-keymap "reverse-im" ())

(defconst kitty-bridge-keyboard--push "\e[>13u")
(defconst kitty-bridge-keyboard--pop "\e[<u")
(defconst kitty-bridge-keyboard--modifier
  (rx (or string-start "-")
      (or "SHIFT_L" "Shift_L" "Shift_R" "Control_L" "Control_R" "Alt_L" "Alt_R"
          "Super_L" "Super_R" "Hyper_L" "Hyper_R" "Meta_L" "Meta_R"
          "ISO_Level3_Shift" "ISO_Level5_Shift") string-end))

(defun kitty-bridge-keyboard--translate (events)
  "Translate modified keys in EVENTS while leaving ordinary typing alone."
  (let ((layout (and (bound-and-true-p reverse-im-mode)
                     (fboundp 'reverse-im--translation-keymap)
                     (reverse-im--translation-keymap))))
    (vconcat
     (cl-loop for event across (or events [])
              unless (and (symbolp event)
                          (string-match-p kitty-bridge-keyboard--modifier (symbol-name event)))
              collect
              (let ((alt (and layout (integerp event)
                              (seq-intersection (event-modifiers event) reverse-im-modifiers)
                              (lookup-key layout (vector event)))))
                (if (and (vectorp alt) (= (length alt) 1)) (aref alt 0) event))))))

(defun kitty-bridge-keyboard--decode (prompt)
  "Decode a CSI packet or delegate mouse and other events to the old map."
  (let* ((first (read-event nil nil 0.1))
         (map (plist-get (terminal-parameter nil 'kitty-bridge-keyboard) :csi))
         (keys (if first (vector first) [])))
    (if (memq first kkp--key-prefixes)
        (let ((kkp--non-printable-keys-with-u-terminator
               (cons '(60000 . "<XF86Tools>") kkp--non-printable-keys-with-u-terminator)))
          (kitty-bridge-keyboard--translate (kkp--process-keys first)))
      (let ((binding (and first (keymapp map) (lookup-key map keys))))
        (while (and (keymapp binding) (setq first (read-event nil nil 0.1)))
          (setq keys (vconcat keys (vector first))
                binding (lookup-key map keys)))
        (cond ((functionp binding) (funcall binding prompt))
              ((or (vectorp binding) (stringp binding)) binding)
              (t (vconcat [27 91] keys)))))))

(defun kitty-bridge-keyboard--symbol-keys (original &rest args)
  "Report symbol keys only for managed terminals, otherwise call ORIGINAL."
  (or (and (terminal-parameter nil 'kitty-bridge-keyboard) t)
      (apply original args)))

(defun kitty-bridge-keyboard--enable (frame)
  "Install terminal-local maps for FRAME."
  (unless (require 'kkp nil t)
    (user-error "Install kkp with M-x kitty-bridge-install-dependencies"))
  (when (bound-and-true-p global-kkp-mode)
    (user-error "Disable global-kkp-mode before enabling bridge keyboard support"))
  (let ((term (frame-terminal frame)))
    (unless (terminal-parameter term 'kitty-bridge-keyboard)
      (let* ((old-csi (lookup-key input-decode-map "\e["))
             (old-keys local-function-key-map)
             (alternatives (copy-keymap kkp-alternatives-map))
             (mouse (not (terminal-parameter term 'xterm-mouse-mode)))
             (saved (if (and mouse (keymapp old-csi)) (copy-keymap old-csi) old-csi)))
        (when mouse
          (let ((xterm-mouse-mode t))
            (turn-on-xterm-mouse-tracking-on-terminal term)))
        (set-terminal-parameter term 'kitty-bridge-keyboard
                                (list :csi (lookup-key input-decode-map "\e[")
                                      :saved-csi saved :keys old-keys :mouse mouse))
        (set-keymap-parent alternatives (keymap-parent old-keys))
        (setq local-function-key-map (copy-keymap old-keys))
        (set-keymap-parent local-function-key-map alternatives)
        (define-key local-function-key-map [delete] [deletechar])
        (define-key local-function-key-map [kp-delete] [deletechar])
        (define-key local-function-key-map [backspace] [127])
        (define-key input-decode-map "\e[" #'kitty-bridge-keyboard--decode)
        (advice-add 'display-symbol-keys-p :around #'kitty-bridge-keyboard--symbol-keys)
        (push kitty-bridge-keyboard--push (terminal-parameter term 'tty-mode-set-strings))
        (push kitty-bridge-keyboard--pop (terminal-parameter term 'tty-mode-reset-strings))
        (send-string-to-terminal kitty-bridge-keyboard--push term)))))

(defun kitty-bridge-keyboard--disable (frame)
  "Release the keyboard when FRAME is its last client."
  (let* ((term (frame-terminal frame))
         (state (terminal-parameter term 'kitty-bridge-keyboard)))
    (when (and state (not (kitty-bridge--other-frame-p 'keyboard frame term)))
      (define-key input-decode-map "\e[" (plist-get state :saved-csi))
      (setq local-function-key-map (plist-get state :keys))
      (set-terminal-parameter term 'kitty-bridge-keyboard nil)
      (setf (terminal-parameter term 'tty-mode-set-strings)
            (remq kitty-bridge-keyboard--push (terminal-parameter term 'tty-mode-set-strings))
            (terminal-parameter term 'tty-mode-reset-strings)
            (remq kitty-bridge-keyboard--pop (terminal-parameter term 'tty-mode-reset-strings)))
      (when (plist-get state :mouse)
        (turn-off-xterm-mouse-tracking-on-terminal term))
      (ignore-errors (send-string-to-terminal kitty-bridge-keyboard--pop term))))
  (unless (kitty-bridge--other-frame-p 'keyboard frame)
    (advice-remove 'display-symbol-keys-p #'kitty-bridge-keyboard--symbol-keys)))

(provide 'kitty-bridge-keyboard)
;;; kitty-bridge-keyboard.el ends here
