;;; cmake-flow.el --- Transient menu for CMake preset workflows -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Abidán Brito

;; Author: Abidán Brito <abidan.brito@gmail.com>
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: c, tools, processes
;; URL: https://github.com/abidanBrito/cmake-flow
;; SPDX-License-Identifier: MIT

;;; Commentary:

;; A transient menu to configure, build and test CMake projects using the
;; presets in their CMakePresets.json file.
;;
;; Run `M-x cmake-flow' inside a CMake project and select a configure preset.
;; The build and test commands will then use the presets linked to it.

;;; Code:

(require 'json)
(require 'project)
(require 'transient)

(declare-function projectile-register-project-type "ext:projectile")

(defgroup cmake-flow nil
  "Transient menu for CMake preset workflows."
  :group 'tools
  :prefix "cmake-flow-")

(defconst cmake-flow--presets-file-names
  '("CMakePresets.json" "CMakeUserPresets.json")
  "File names of the CMake presets files.")

(defvar cmake-flow--state nil
  "Alist mapping project roots to their state plists.")

;;;; Project and state

(defun cmake-flow--project-root (&optional dir)
  "Return the absolute path of the project's root directory containing DIR.
DIR defaults to `default-directory'.  Signal a `user-error' when DIR is not
inside a project."
  (let ((project (project-current nil dir)))
    (unless project
      (user-error "cmake-flow: %s is not inside a project"
                  (abbreviate-file-name (or dir default-directory))))
    (file-name-as-directory (expand-file-name (project-root project)))))

(defun cmake-flow--state-get (key)
  "Return the value of KEY in the current project's state."
  (plist-get (cdr (assoc (cmake-flow--project-root) cmake-flow--state)) key))

(defun cmake-flow--state-put (key value)
  "Set KEY to VALUE in the current project's state."
  (let* ((root (cmake-flow--project-root))
         (choices (cdr (assoc root cmake-flow--state))))
    (setf (alist-get root cmake-flow--state nil nil #'equal)
          (plist-put choices key value))))

;;;; Presets

(defun cmake-flow--presets-files ()
  "Return the absolute paths of the current project's CMake presets files."
  (let ((root (cmake-flow--project-root)))
    (seq-filter #'file-readable-p
                (mapcar (lambda (name) (expand-file-name name root))
                        cmake-flow--presets-file-names))))

(defun cmake-flow--read-presets-file (file)
  "Parse a CMake presets FILE and return its contents.
Signal a `user-error' if FILE is malformed."
  (condition-case err
      (json-read-file file)
    (json-error
     (user-error "cmake-flow: %s is not valid JSON: %s"
                 (abbreviate-file-name file) (error-message-string err)))))

(defun cmake-flow--presets (kind)
  "Return all visible presets under KIND.
KIND is a key for a presets array in the CMake presets
files: `configurePresets', `buildPresets' or `testPresets'."
  (let ((presets (seq-mapcat (lambda (file)
                               (alist-get kind (cmake-flow--read-presets-file file)))
                             (cmake-flow--presets-files))))
    (seq-remove (lambda (preset)
                  (eq (alist-get 'hidden preset) t))
                presets)))

(defun cmake-flow--preset-names (kind)
  "Return the names of all visible presets under KIND."
  (mapcar (lambda (preset) (alist-get 'name preset))
          (cmake-flow--presets kind)))

(defun cmake-flow--configure-presets ()
  "Return the names of all visible configure presets."
  (cmake-flow--preset-names 'configurePresets))

(defun cmake-flow--ensure-configure-preset ()
  "Return the configure preset, prompting for one if none is selected."
  (or (cmake-flow--state-get :preset)
      (progn
        (call-interactively #'cmake-flow-select-preset)
        (cmake-flow--state-get :preset))))

(defun cmake-flow--linked-preset (kind)
  "Return the name of a KIND preset linked to the selected configure preset.
KIND is `buildPresets' or `testPresets'.  Prompt if several match, and signal
a `user-error' if none do."
  (let* ((configure-preset (cmake-flow--ensure-configure-preset))
         (linked (seq-filter (lambda (preset)
                               (equal (alist-get 'configurePreset preset)
                                      configure-preset))
                             (cmake-flow--presets kind)))
         (names (mapcar (lambda (preset) (alist-get 'name preset)) linked)))
    (pcase names
      ('nil (user-error "cmake-flow: No `%s' entry for configure preset `%s'"
                        kind configure-preset))
      (`(,name) name)
      (_ (completing-read "Preset: " names nil t)))))

(defun cmake-flow-select-preset (preset)
  "Select the configure PRESET to use."
  (interactive
   (list (completing-read "Configure preset: "
                          (or (cmake-flow--configure-presets)
                              (user-error "cmake-flow: No configure presets found"))
                          nil t)))
  (cmake-flow--state-put :preset preset)
  (message "cmake-flow: Selected preset `%s'" preset))

;;;; Commands

(defun cmake-flow--command (program &rest args)
  "Return a shell command that runs PROGRAM with ARGS."
  (mapconcat #'shell-quote-argument (cons program args) " "))

(defun cmake-flow--configure-command ()
  "Return the configure command for the selected preset."
  (cmake-flow--command "cmake" "--preset"
                       (cmake-flow--ensure-configure-preset)))

(defun cmake-flow--build-command ()
  "Return the build command for the selected preset."
  (cmake-flow--command "cmake" "--build" "--preset"
                       (cmake-flow--linked-preset 'buildPresets)))

(defun cmake-flow--test-command ()
  "Return the test command for the selected preset."
  (cmake-flow--command "ctest" "--preset"
                       (cmake-flow--linked-preset 'testPresets)))

(defun cmake-flow--run-command (action command)
  "Run a COMMAND from the project root.
Show the output in a compilation buffer named after ACTION and the project."
  (let* ((default-directory (cmake-flow--project-root))
         (project (file-name-nondirectory
                   (directory-file-name default-directory))))
    (compilation-start command nil
                       (lambda (_mode)
                         (format "*cmake-flow: %s %s*" action project)))))

(defun cmake-flow-configure ()
  "Configure the project with the selected preset."
  (interactive)
  (cmake-flow--run-command "configure"
                           (cmake-flow--configure-command)))

(defun cmake-flow-build ()
  "Build the project with the selected preset."
  (interactive)
  (cmake-flow--run-command "build"
                           (cmake-flow--build-command)))

(defun cmake-flow-test ()
  "Test the project with the selected preset."
  (interactive)
  (cmake-flow--run-command "test"
                           (cmake-flow--test-command)))

;;;; Package integrations

;;;###autoload
(defun cmake-flow-projectile-setup ()
  "Make `projectile' use `cmake-flow' in projects with CMake presets."
  (projectile-register-project-type 'cmake-flow '("CMakePresets.json")
                                    :configure #'cmake-flow--configure-command
                                    :compile #'cmake-flow--build-command
                                    :test #'cmake-flow--test-command))

;;;; Transient menu

(defun cmake-flow--not-implemented ()
  "Report that the invoked command has not been implemented yet."
  (interactive)
  (message "cmake-flow: `%s' is not implemented yet" this-command))

(defun cmake-flow--preset-info ()
  "Return the selected preset's name, for display in the menu."
  (propertize (or (ignore-errors (cmake-flow--state-get :preset)) "none")
              'face 'shadow))

;;;###autoload (autoload 'cmake-flow "cmake-flow" nil t)
(transient-define-prefix cmake-flow ()
  "Dispatch CMake workflow commands."
  [["Preset"
    ("p" "Select preset" cmake-flow-select-preset :transient t)]
   ["Project"
    ("c" "Configure"     cmake-flow-configure)
    ("b" "Build"         cmake-flow-build)
    ("t" "Test"          cmake-flow-test)]
   ["Target"
    ("s" "Select target" cmake-flow--not-implemented :transient t)
    ("B" "Build target"  cmake-flow--not-implemented)
    ("r" "Run target"    cmake-flow--not-implemented)]]
  [("q" "Quit" transient-quit-one)])

;; NOTE(abi): the transient built into Emacs 28/29 doesn't support `:info'.
(when (class-p 'transient-information)
  (transient-append-suffix 'cmake-flow "p"
    '(:info #'cmake-flow--preset-info)))

;;;; Minor mode

;;;###autoload
(define-minor-mode cmake-flow-mode
  "Toggle `cmake-flow-mode'."
  :global t
  (when (called-interactively-p 'any)
    (message "cmake-flow %s" (if cmake-flow-mode "enabled" "disabled"))))

(provide 'cmake-flow)
;;; cmake-flow.el ends here
