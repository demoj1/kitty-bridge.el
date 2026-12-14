EMACS ?= emacs
BATCH = $(EMACS) -Q --batch -L .
ELPA = --eval "(progn (require 'package) (setq native-comp-jit-compilation nil) (package-initialize))"

.NOTPARALLEL:
.PHONY: test compile integration smoke clipboard clean
test:
	$(BATCH) --eval '(setq load-prefer-newer t)' -l tests/kitty-bridge-tests.el -f ert-run-tests-batch-and-exit

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t load-prefer-newer t)' -f batch-byte-compile kitty-bridge*.el

integration:
	$(BATCH) $(ELPA) -L . $(EXTRA_LOAD_PATH) -l tests/keyboard-integration.el -f ert-run-tests-batch-and-exit

smoke:
	env -u WAYLAND_DISPLAY LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a bash tests/daemon.sh $(EXTRA_LOAD_PATH)

clipboard:
	xvfb-run -a bash tests/clipboard.sh

clean:
	rm -f kitty-bridge*.elc
