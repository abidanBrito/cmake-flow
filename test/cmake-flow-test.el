;;; cmake-flow-test.el --- Tests for cmake-flow -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Abidán Brito

;; Author: Abidán Brito <abidan.brito@gmail.com>
;; SPDX-License-Identifier: MIT

;;; Commentary:

;; Tests for cmake-flow using ERT.

;;; Code:

(require 'ert)
(require 'cmake-flow)

(ert-deftest cmake-flow-test-menu-is-prefix ()
  "`cmake-flow' is defined as a transient prefix command (menu)."
  (should (commandp 'cmake-flow))
  (should (get 'cmake-flow 'transient--prefix)))

;; TODO: add tests for cmake-flow's functionality here.

(provide 'cmake-flow-test)
;;; cmake-flow-test.el ends here
