;;; =======================================================================
;;; Proteus Core Bootstrap Entry Point: entry_core.scm
;;; Conforms to DSN-33 Architecture Specification & Issue #606
;;; Loads runtime, standard library, and compiler via R7RS include syntax
;;; =======================================================================

(!gc none)
(!opt 1)

;; Standard Library Modules
(include "lib/core/posix.scm")
(include "lib/core/list.scm")
(include "lib/core/predicates.scm")
(include "lib/core/math.scm")
(include "lib/core/char.scm")
(include "lib/core/string.scm")
(include "lib/core/port.scm")
(include "lib/core/keyword.scm")
(include "lib/core/opt_params.scm")
(include "lib/core/printer.scm")
(include "lib/core/reader.scm")
(include "lib/core/equality.scm")
(include "lib/core/bytevector.scm")
(include "lib/core/vector.scm")
(include "lib/core/promise.scm")
(include "lib/core/exception.scm")
(include "lib/core/values.scm")
(include "lib/core/continuation.scm")
(include "lib/core/kernel_abi.scm")
(include "lib/core/parameter.scm")
(include "lib/core/gc.scm")

;; Runtime Subsystems
(include "src/runtime/gc.scm")
(include "src/runtime/io.scm")
(include "src/runtime/printer.scm")
(include "src/runtime/entry.scm")

;; Compiler Subsystem
(include "src/driver/entries/compiler_entry.scm")
