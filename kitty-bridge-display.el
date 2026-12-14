;;; kitty-bridge-display.el --- Kitty colors and prettified symbols -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Loaded by kitty-bridge-mode on Kitty terminals.

;;; Code:

(require 'kitty-bridge)

(defcustom kitty-bridge-background nil
  "Optional background color override on Kitty frames."
  :type '(choice (const nil) color) :group 'kitty-bridge)

(defcustom kitty-bridge-cursor-color nil
  "Optional Kitty cursor color in #RRGGBB notation."
  :type '(choice (const nil) color) :group 'kitty-bridge)

(defcustom kitty-bridge-prettify-symbols t
  "Show compositions from Prettify Symbols mode in Kitty."
  :type 'boolean :group 'kitty-bridge)

(defcustom kitty-bridge-hide-frame-label nil
  "Hide the mode line frame identifier on managed Kitty frames."
  :type 'boolean :group 'kitty-bridge)

(defun kitty-bridge-display--frame-label (original)
  (if (and kitty-bridge-hide-frame-label (kitty-bridge--active-p 'display))
      ""
    (funcall original)))

(defun kitty-bridge-display--prettify (alist)
  "Give a composed symbol from ALIST a text fallback on Kitty."
  (let ((start (match-beginning 0))
        (end (match-end 0)))
    (when (and (get-text-property start 'composition)
               (not (get-text-property start 'display)))
      (let* ((value (cdr (assoc (match-string-no-properties 0) alist)))
             (text (cond ((characterp value) (char-to-string value))
                         ((stringp value) value)
                         ((consp value) (apply #'string (seq-filter #'characterp value))))))
        (when text
          (with-silent-modifications
            (unless (memq 'display font-lock-extra-managed-props)
              (setq-local font-lock-extra-managed-props (cons 'display font-lock-extra-managed-props)))
            (put-text-property start end 'display
                               `(when (kitty-bridge--active-p 'display) . ,text))))))))

(defun kitty-bridge-display--refontify ()
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (bound-and-true-p prettify-symbols-mode) (bound-and-true-p font-lock-mode))
        (font-lock-flush)))))

(defun kitty-bridge-display--enable (frame)
  (when kitty-bridge-background
    (set-frame-parameter frame 'kitty-bridge-old-background (face-background 'default frame))
    (set-face-background 'default kitty-bridge-background frame))
  (dolist (entry `((10 . ,(face-foreground 'default frame t))
                   (11 . ,(face-background 'default frame t))))
    (when-let* ((color (cdr entry)) (rgb (color-values color frame)))
      (send-string-to-terminal
       (format "\e]%d;rgb:%04x/%04x/%04x\e\\" (car entry) (car rgb) (cadr rgb) (caddr rgb))
       (frame-terminal frame))))
  (when-let* ((color kitty-bridge-cursor-color) (rgb (color-values color frame)))
    (send-string-to-terminal
     (format "\e]12;rgb:%04x/%04x/%04x\e\\" (car rgb) (cadr rgb) (caddr rgb))
     (frame-terminal frame)))
  (when (and kitty-bridge-hide-frame-label (fboundp 'mode-line-frame-control))
    (advice-add 'mode-line-frame-control :around #'kitty-bridge-display--frame-label))
  (when (and kitty-bridge-prettify-symbols (not (kitty-bridge--other-frame-p 'display frame)))
    (advice-add 'prettify-symbols--compose-symbol :after #'kitty-bridge-display--prettify)
    (kitty-bridge-display--refontify)))

(defun kitty-bridge-display--disable (frame)
  (when-let* ((old (frame-parameter frame 'kitty-bridge-old-background)))
    (set-face-background 'default old frame)
    (set-frame-parameter frame 'kitty-bridge-old-background nil))
  (unless (kitty-bridge--other-frame-p 'display frame (frame-terminal frame))
    (send-string-to-terminal "\e]110\e\\\e]111\e\\\e]112\e\\" (frame-terminal frame)))
  (unless (kitty-bridge--other-frame-p 'display frame)
    (advice-remove 'mode-line-frame-control #'kitty-bridge-display--frame-label)
    (when (advice-member-p #'kitty-bridge-display--prettify 'prettify-symbols--compose-symbol)
      (advice-remove 'prettify-symbols--compose-symbol #'kitty-bridge-display--prettify)
      (kitty-bridge-display--refontify))))

(provide 'kitty-bridge-display)
;;; kitty-bridge-display.el ends here
