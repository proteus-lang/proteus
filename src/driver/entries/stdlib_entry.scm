;;; =======================================================================
;;; Proteus Standard Library & Runtime Entry Point: stdlib_entry.scm
;;; Conforms to DSN-33 Architecture Specification & Issue #607
;;; Contains standard libraries and runtime subsystems for modular compilation (proteus_stdlib.o)
;;; =======================================================================

(!gc none)

;; Standard Library Modules
(include "lib/core/posix.scm")
(include "lib/core/list.scm")
(include "lib/core/predicates.scm")
(include "lib/core/bignum.scm")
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
(include "lib/core/bitwise.scm")
(include "lib/core/ieee754.scm")
(include "lib/core/continuation.scm")
(include "lib/core/kernel_abi.scm")
(include "lib/core/parameter.scm")
(include "lib/core/hashtable.scm")
(include "lib/core/comparator.scm")
(include "lib/core/format.scm")
(include "lib/core/sort.scm")
(include "lib/core/box.scm")
(include "lib/core/ephemeron.scm")
(include "lib/core/test.scm")
(include "lib/core/check.scm")
(include "lib/core/gc.scm")
(include "lib/core/eval.scm")

;; Runtime Subsystems
(include "src/runtime/gc.scm")
(include "src/runtime/io.scm")
(include "src/runtime/printer.scm")
(include "src/runtime/entry.scm")
