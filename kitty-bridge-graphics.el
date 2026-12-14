;;; kitty-bridge-graphics.el --- Window-local inline images and clipped scrolling -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; Loaded by kitty-bridge-mode on Kitty terminals.

;;; Code:

(require 'kitty-bridge)

(defcustom kitty-bridge-preview-columns 68
  "Maximum preview width in columns."
  :type 'natnum :group 'kitty-bridge)

(defcustom kitty-bridge-preview-rows 18
  "Maximum preview height in rows."
  :type 'natnum :group 'kitty-bridge)

(defcustom kitty-bridge-preview-modes nil
  "Additional modes where local Markdown and @file previews are enabled."
  :type '(repeat symbol) :group 'kitty-bridge)

(defvar kitty-graphics-mode)
(defvar kitty-graphics--active-backend)
(defvar kitty-graphics--overlays)
(defvar kitty-bridge-graphics--owned nil)
(defvar kitty-bridge-graphics--pixels nil)
(declare-function kitty-graphics-mode "kitty-graphics")
(declare-function kitty-graphics--effective-placement-mode "kitty-graphics")
(declare-function kitty-graphics--image-pixel-size "kitty-graphics")
(declare-function kitty-graphics--install-integrations "kitty-graphics")
(declare-function kitty-graphics-display-image "kitty-graphics")
(declare-function kitty-graphics--remove-overlay "kitty-graphics")
(declare-function kitty-graphics--overlay-screen-pos "kitty-graphics")
(declare-function kitty-graphics--window-line-number-width "kitty-graphics")
(declare-function kitty-graphics--in-folded-region-p "kitty-graphics")
(declare-function kitty-graphics--image-placement "kitty-graphics")
(declare-function kitty-graphics--delete-image-placement "kitty-graphics")
(declare-function kitty-graphics--forget-image-placement "kitty-graphics")
(declare-function kitty-graphics--ensure-transmitted "kitty-graphics")
(declare-function kitty-graphics--record-image-placement "kitty-graphics")
(declare-function kitty-graphics--place-image "kitty-graphics")
(declare-function kitty-graphics--forget-terminal-transmits "kitty-graphics")
(declare-function kitty-graphics--on-window-change "kitty-graphics")
(declare-function kitty-graphics--on-new-frame "kitty-graphics")

(defun kitty-bridge-graphics--preview-p (&optional frame)
  (or (and (kitty-bridge--active-p 'agent-shell frame)
           (derived-mode-p 'agent-shell-mode 'agent-shell-viewport-view-mode
                           'agent-shell-viewport-edit-mode))
      (and kitty-bridge-preview-modes (apply #'derived-mode-p kitty-bridge-preview-modes))))

(defun kitty-bridge-graphics--remember-size (size)
  "Reuse the size from kitty-graphics to avoid a second identify process."
  (when (eq kitty-bridge-graphics--pixels 'pending)
    (setq kitty-bridge-graphics--pixels size))
  size)

(defun kitty-bridge-graphics--create (path beg end cols rows)
  (let* ((kitty-bridge-graphics--pixels 'pending)
         (image (kitty-graphics-display-image path beg end cols rows)))
    (when image
      (overlay-put image 'kitty-bridge-pixel-size
                   (if (eq kitty-bridge-graphics--pixels 'pending)
                       (kitty-graphics--image-pixel-size path)
                     kitty-bridge-graphics--pixels))
      image)))

(defconst kitty-bridge-graphics--image-pattern
  (rx (or (seq "![" (* (not (any "]\n"))) "](" (? "file://")
               (or (seq "<" (group "/" (+ (not (any ">\n")))) ">")
                   (group "/" (+ (not (any ")\n"))))) ")")
          (seq "@"
               (or (seq "\"" (group "/" (+ (not (any "\"\n")))) "\"")
                   (group "/" (+ (not (any " \t\n\"")))))))))

(defun kitty-bridge-graphics--preview-rows (image win)
  ;; Emacs scrolls a single multiline display string as one indivisible unit.
  (let* ((beg (overlay-start image))
         (end (overlay-end image))
         (rows (overlay-get image 'kitty-graphics-rows))
         (cols (overlay-get image 'kitty-graphics-cols)))
    (when (and (overlay-get image 'kitty-bridge-pixel-size)
               (eq kitty-graphics--active-backend 'kitty)
               (eq (kitty-graphics--effective-placement-mode) 'direct)
               (<= rows (- end beg)))
      (overlay-put image 'display nil)
      (overlay-put image 'kitty-bridge-rows
                   (cl-loop for i below rows
                            for row = (make-overlay (+ beg i)
                                                    (if (= i (1- rows)) end (+ beg i 1))
                                                    nil t nil)
                            do (overlay-put row 'window win)
                            do (overlay-put row 'display (concat (make-string cols ?\s) "\n"))
                            collect row)))))

(defun kitty-bridge-graphics--remove-preview-rows (image &rest _)
  (mapc #'delete-overlay (overlay-get image 'kitty-bridge-rows)))

(defun kitty-bridge-graphics--render-images (win)
  (when (window-live-p win)
    (set-window-parameter win 'kitty-bridge-preview-timer nil)
    (when (and kitty-graphics-mode (kitty-bridge--active-p 'graphics (window-frame win)))
      (with-selected-window win
        (when (kitty-bridge-graphics--preview-p)
          (save-excursion
            (save-match-data
              (let* ((cols (max 1 (min kitty-bridge-preview-columns (- (window-body-width win) 4))))
                     (max-rows (max 1 (min kitty-bridge-preview-rows (/ (window-body-height win) 2))))
                     (limit (save-excursion (goto-char (window-end win t)) (line-end-position)))
                     (old (seq-filter (lambda (ov) (and (overlay-get ov 'kitty-bridge-preview)
                                                        (eq (overlay-get ov 'window) win)))
                                      kitty-graphics--overlays)))
                (goto-char (window-start win))
                (beginning-of-line)
                (while (re-search-forward kitty-bridge-graphics--image-pattern limit t)
                  (let* ((beg (match-beginning 0))
                         (end (match-end 0))
                         (rows (min max-rows (- end beg)))
                         (path (or (match-string-no-properties 1) (match-string-no-properties 2)
                                   (match-string-no-properties 3) (match-string-no-properties 4)))
                         (key (list path cols rows))
                         (ov (seq-find (lambda (o)
                                         (and (eq (overlay-start o) beg)
                                              (eq (overlay-end o) end)
                                              (equal (overlay-get o 'kitty-bridge-preview) key)))
                                       old)))
                    (cond
                     (ov (setq old (delq ov old)))
                     ((and (member (downcase (or (file-name-extension path) ""))
                                   '("png" "jpg" "jpeg" "webp" "gif"))
                           (not (file-remote-p path))
                           (file-regular-p path)
                           (not (invisible-p beg)))
                      (when-let* ((image (ignore-errors
                                           (kitty-bridge-graphics--create path beg end cols rows))))
                        (overlay-put image 'window win)
                        (overlay-put image 'kitty-bridge-preview key)
                        (overlay-put image 'help-echo path)
                        (kitty-bridge-graphics--preview-rows image win))))))
                (dolist (ov old)
                  (when (or (not (overlay-buffer ov))
                            (= (overlay-start ov) (overlay-end ov))
                            (<= (window-start win) (overlay-start ov) limit))
                    (kitty-graphics--remove-overlay ov)))))))))))

(defun kitty-bridge-graphics--image-redisplay (win)
  (when (and (window-live-p win) (kitty-bridge--active-p 'graphics (window-frame win)))
    (with-current-buffer (window-buffer win)
      (when (kitty-bridge-graphics--preview-p (window-frame win))
        (let ((state (list (current-buffer) (buffer-chars-modified-tick)
                           (window-start win) (window-end win) (window-body-width win)
                           (window-body-height win))))
          (unless (equal state (window-parameter win 'kitty-bridge-preview-state))
            (set-window-parameter win 'kitty-bridge-preview-state state)
            (unless (window-parameter win 'kitty-bridge-preview-timer)
              (set-window-parameter win 'kitty-bridge-preview-timer
                                    (run-at-time 0.1 nil #'kitty-bridge-graphics--render-images win)))))))))

(defun kitty-bridge-graphics--refresh-preview (original ov win bottom)
  (cond
   ((not (overlay-get ov 'kitty-bridge-preview)) (funcall original ov win bottom))
   ((not (and (eq (overlay-get ov 'window) win)
              (kitty-bridge--active-p 'graphics (window-frame win)))) nil)
   ((not (overlay-get ov 'kitty-bridge-rows)) (funcall original ov win bottom))
   (t
    (let* ((edges (window-body-edges win))
           (rows (overlay-get ov 'kitty-graphics-rows))
           (cols (overlay-get ov 'kitty-graphics-cols))
           (skip (max 0 (- (window-start win) (overlay-start ov))))
           (pos (if (zerop skip)
                    (kitty-graphics--overlay-screen-pos ov win)
                  (when (and (< skip rows) (< (window-start win) (overlay-end ov))
                             (not (kitty-graphics--in-folded-region-p (window-start win))))
                    (cons (1+ (nth 1 edges))
                          (+ (car edges) (kitty-graphics--window-line-number-width win) 1)))))
           (count (and pos (min (- rows skip) (1+ (- (nth 3 edges) (car pos))))))
           (prev (kitty-graphics--image-placement ov win))
           (id (overlay-get ov 'kitty-graphics-id)))
      (cond
       ((or (not count) (<= count 0))
        (when prev
          (kitty-graphics--delete-image-placement ov prev)
          (kitty-graphics--forget-image-placement ov win)))
       ((and (eql (car pos) (plist-get (cdr prev) :row))
             (eql (cdr pos) (plist-get (cdr prev) :col))
             (eql count (plist-get (cdr prev) :rows))
             (eql skip (overlay-get ov 'kitty-bridge-skip))) nil)
       ((kitty-graphics--ensure-transmitted (overlay-get ov 'kitty-graphics-file) id)
        (let* ((pixels (overlay-get ov 'kitty-bridge-pixel-size))
               (scale (/ (float (cdr pixels)) rows))
               (y (round (* skip scale)))
               (height (- (round (* (+ skip count) scale)) y))
               (pid (kitty-graphics--record-image-placement ov win (car pos) (cdr pos)
                                                            cols count nil)))
          (overlay-put ov 'kitty-bridge-skip skip)
          (kitty-graphics--place-image id pid cols count (car pos) (cdr pos)
                                      0 y (car pixels) height))))))))

(defun kitty-bridge-graphics--redraw-images (&optional frame)
  (let ((target (or frame (selected-frame))))
    (when (and kitty-graphics-mode (kitty-bridge--active-p 'graphics target))
      (kitty-graphics--forget-terminal-transmits (frame-terminal target))
      (kitty-graphics--on-window-change target))))

(defun kitty-bridge-graphics--enable (_frame)
  (unless (require 'kitty-graphics nil t)
    (user-error "Install kitty-graphics with M-x kitty-bridge-install-dependencies"))
  (if kitty-graphics-mode
      (kitty-graphics--on-new-frame)
    (cl-letf (((symbol-function 'kitty-graphics--install-integrations) #'ignore))
      (kitty-graphics-mode 1))
    (unless kitty-graphics-mode (user-error "Kitty graphics protocol unavailable"))
    (setq kitty-bridge-graphics--owned t))
  (advice-add 'kitty-graphics--image-pixel-size :filter-return #'kitty-bridge-graphics--remember-size)
  (advice-add 'kitty-graphics--refresh-overlay :around #'kitty-bridge-graphics--refresh-preview)
  (advice-add 'kitty-graphics--remove-overlay :before #'kitty-bridge-graphics--remove-preview-rows)
  (advice-add 'redraw-display :after #'kitty-bridge-graphics--redraw-images)
  (advice-add 'redraw-frame :after #'kitty-bridge-graphics--redraw-images)
  (add-hook 'pre-redisplay-functions #'kitty-bridge-graphics--image-redisplay))

(defun kitty-bridge-graphics--disable (frame)
  (dolist (win (window-list frame 'no-minibuf))
    (when-let* ((timer (window-parameter win 'kitty-bridge-preview-timer)))
      (cancel-timer timer))
    (set-window-parameter win 'kitty-bridge-preview-timer nil)
    (set-window-parameter win 'kitty-bridge-preview-state nil))
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (dolist (ov (copy-sequence kitty-graphics--overlays))
        (when-let* (((overlay-get ov 'kitty-bridge-preview))
                    (win (overlay-get ov 'window))
                    ((or (not (window-live-p win)) (eq (window-frame win) frame))))
          (kitty-graphics--remove-overlay ov)))))
  (unless (kitty-bridge--other-frame-p 'graphics frame)
    (remove-hook 'pre-redisplay-functions #'kitty-bridge-graphics--image-redisplay)
    (advice-remove 'kitty-graphics--image-pixel-size #'kitty-bridge-graphics--remember-size)
    (advice-remove 'kitty-graphics--refresh-overlay #'kitty-bridge-graphics--refresh-preview)
    (advice-remove 'kitty-graphics--remove-overlay #'kitty-bridge-graphics--remove-preview-rows)
    (advice-remove 'redraw-display #'kitty-bridge-graphics--redraw-images)
    (advice-remove 'redraw-frame #'kitty-bridge-graphics--redraw-images)
    (when kitty-bridge-graphics--owned
      (setq kitty-bridge-graphics--owned nil)
      (when kitty-graphics-mode (kitty-graphics-mode -1)))))

(provide 'kitty-bridge-graphics)
;;; kitty-bridge-graphics.el ends here
