;;; =======================================================================
;;; Proteus GC-Enabled Minimal Kernel Standard Library Entry Point: stdlib_kernel_gc_entry.scm
;;; Conforms to DSN-33 Architecture Specification & Issue #1182
;;; Contains Layer 0 minimal kernel libraries with GC enabled for AOT tools
;;; (proteus_kernel_stdlib_gc.o, no (!gc none))
;;; =======================================================================

;; Layer 0 Minimal Kernel Standard Library Modules (16 files, GC enabled)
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
(include "lib/core/exception.scm")
(include "lib/core/bitwise.scm")
(include "lib/core/continuation.scm")
(include "lib/core/kernel_abi.scm")
