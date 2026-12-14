;;; kitty-bridge.el --- Kitty terminal integration for Emacs -*- lexical-binding: t; -*-

;; Author: Dmitry Dubina
;; Version: 0.1.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: terminals, convenience
;; URL: https://github.com/demoj1/kitty-bridge.el
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Enable kitty-bridge-mode once, including in an Emacs daemon.
;; Use kitty-bridge-doctor to inspect the selected frame.

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defgroup kitty-bridge nil
  "Kitty terminal integration."
  :group 'terminals
  :prefix "kitty-bridge-")

(defcustom kitty-bridge-modules '(keyboard display clipboard agent-shell graphics)
  "Modules to enable on Kitty frames.
After changing this list run `kitty-bridge-restart'.
The agent-shell module needs clipboard for PNG yanking."
  :type '(set (const keyboard) (const display) (const clipboard)
              (const agent-shell) (const graphics)))

(defcustom kitty-bridge-setup-delay 0.5
  "Seconds to allow for terminal negotiation before attaching."
  :type 'number)

(defvar kitty-bridge-mode)
(defconst kitty-bridge--dependencies
  '((keyboard kkp "https://github.com/benotn/kkp" "f6e9f8166995591a3ac1f62c79deebe93865ac49")
    (graphics kitty-graphics "https://github.com/cashmeredev/kitty-graphics.el"
              "7f3a3a187d01e464920248651bccd6094bdd8bf5")))

(defun kitty-bridge--kitty-p (frame)
  "Return non-nil for a live Kitty TTY FRAME."
  (and (frame-live-p frame)
       (not (display-graphic-p frame))
       (equal (or (frame-parameter frame 'tty-type) (tty-type frame)) "xterm-kitty")))

(defun kitty-bridge--active-p (module &optional frame)
  "Return non-nil when MODULE is attached to FRAME."
  (and kitty-bridge-mode (memq module (frame-parameter frame 'kitty-bridge-active))))

(defun kitty-bridge--other-frame-p (module frame &optional terminal)
  "Find another frame using MODULE, optionally on TERMINAL."
  (seq-some (lambda (f)
              (and (not (eq f frame))
                   (or (not terminal) (eq terminal (frame-terminal f)))
                   (memq module (frame-parameter f 'kitty-bridge-active))))
            (frame-list)))

(defun kitty-bridge--attach (frame)
  "Start the requested modules on FRAME after terminal setup."
  (when (frame-live-p frame)
    (set-frame-parameter frame 'kitty-bridge-timer nil)
    (when (and kitty-bridge-mode (kitty-bridge--kitty-p frame))
      (with-selected-frame frame
        (dolist (module '(keyboard display clipboard agent-shell graphics))
          (when (and (memq module kitty-bridge-modules)
                     (not (kitty-bridge--active-p module frame)))
            (condition-case err
                (progn
                  (require (intern (format "kitty-bridge-%s" module)))
                  (funcall (intern (format "kitty-bridge-%s--enable" module)) frame)
                  (set-frame-parameter frame 'kitty-bridge-active
                                       (cons module (frame-parameter frame 'kitty-bridge-active))))
              (error
               (let ((disable (intern (format "kitty-bridge-%s--disable" module))))
                 (when (fboundp disable) (ignore-errors (funcall disable frame))))
               (message "kitty-bridge %s: %s" module (error-message-string err))))))))))

(defun kitty-bridge--schedule (&optional frame)
  "Queue initialization once for FRAME."
  (let ((target (or frame (selected-frame))))
    (when (and kitty-bridge-mode (kitty-bridge--kitty-p target)
               (not (frame-parameter target 'kitty-bridge-timer))
               (not (frame-parameter target 'kitty-bridge-active)))
      (set-frame-parameter target 'kitty-bridge-timer
                           (run-at-time kitty-bridge-setup-delay nil
                                        #'kitty-bridge--attach target)))))

(defun kitty-bridge--detach (frame)
  "Cancel pending work and unwind FRAME in reverse setup order."
  (when (frame-live-p frame)
    (when-let* ((timer (frame-parameter frame 'kitty-bridge-timer)))
      (cancel-timer timer)
      (set-frame-parameter frame 'kitty-bridge-timer nil))
    (when-let* ((modules (frame-parameter frame 'kitty-bridge-active)))
      (with-selected-frame frame
        (dolist (module modules)
          (with-demoted-errors "kitty-bridge teardown: %S"
            (funcall (intern (format "kitty-bridge-%s--disable" module)) frame)))
        (set-frame-parameter frame 'kitty-bridge-active nil)))))

(defun kitty-bridge--shutdown ()
  "Detach all managed frames."
  (mapc #'kitty-bridge--detach (frame-list)))

;;;###autoload
(define-minor-mode kitty-bridge-mode
  "Enable Kitty support on current and future terminal frames."
  :global t :group 'kitty-bridge :lighter nil
  (if kitty-bridge-mode
      (progn
        (add-hook 'after-make-frame-functions #'kitty-bridge--schedule 90)
        (add-hook 'tty-setup-hook #'kitty-bridge--schedule 90)
        (add-hook 'delete-frame-functions #'kitty-bridge--detach -90)
        (add-hook 'kill-emacs-hook #'kitty-bridge--shutdown)
        (mapc #'kitty-bridge--schedule (frame-list)))
    (remove-hook 'after-make-frame-functions #'kitty-bridge--schedule)
    (remove-hook 'tty-setup-hook #'kitty-bridge--schedule)
    (remove-hook 'delete-frame-functions #'kitty-bridge--detach)
    (remove-hook 'kill-emacs-hook #'kitty-bridge--shutdown)
    (kitty-bridge--shutdown)))

;;;###autoload
(defun kitty-bridge-restart ()
  "Reapply bridge settings to all Kitty frames."
  (interactive)
  (kitty-bridge-mode -1)
  (kitty-bridge-mode 1))

(declare-function package-vc-install "package-vc")

;;;###autoload
(defun kitty-bridge-install-dependencies ()
  "Install missing keyboard and graphics packages at tested Git revisions."
  (interactive)
  (let (installed)
    (pcase-dolist (`(,module ,lib ,url ,rev) kitty-bridge--dependencies)
      (when (and (memq module kitty-bridge-modules)
                 (not (locate-library (symbol-name lib))))
        (require 'package-vc)
        (package-vc-install url rev 'Git lib)
        (setq installed t)))
    (when (and installed kitty-bridge-mode) (kitty-bridge-restart))))

;;;###autoload
(defun kitty-bridge-doctor ()
  "Report frame state and dependencies without reading the clipboard."
  (interactive)
  (let* ((frame (selected-frame))
         (report
          (with-temp-buffer
            (insert (format "Kitty Bridge  •  Emacs %s\n\n" emacs-version)
                    (format "Mode       %s\n" (if kitty-bridge-mode "on" "off"))
                    (format "Terminal   %s (%s)\n" (terminal-name frame)
                            (or (frame-parameter frame 'tty-type) (framep frame)))
                    (format "Kitty TTY  %s\n" (if (kitty-bridge--kitty-p frame) "yes" "no"))
                    (format "Requested  %S\n" kitty-bridge-modules)
                    (format "Active     %S\n" (frame-parameter frame 'kitty-bridge-active))
                    (format "Pending    %s\n" (if (frame-parameter frame 'kitty-bridge-timer) "yes" "no"))
                    (format "Wayland    %s\n\n" (if (getenv "WAYLAND_DISPLAY") "set" "unset")))
            (dolist (lib '(kkp kitty-graphics reverse-im transient-keymap-fix agent-shell))
              (insert (format "%-23s %s\n" lib (or (locate-library (symbol-name lib))
                                                   (and (featurep lib) "loaded") "missing"))))
            (dolist (tool '("wl-copy" "wl-paste" "timeout" "magick" "identify"))
              (insert (format "%-23s %s\n" tool (or (executable-find tool) "missing"))))
            (buffer-string))))
    (when (called-interactively-p 'interactive)
      (with-help-window "*Kitty Bridge*" (princ report)))
    report))

(provide 'kitty-bridge)
;;; kitty-bridge.el ends here
