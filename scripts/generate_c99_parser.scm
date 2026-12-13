;;; =======================================================================
;;; Build-time C99 Direct-Style Static Scheme Parser Generator (Issue #949)
;;; Generates src/frontends/c99/generated_c99_parser.scm from src/peg/grammars/c99.peg
;;; =======================================================================

(let ((in-path "src/peg/grammars/c99.peg")
      (out-path "src/frontends/c99/generated_c99_parser.scm"))
  (write-peg-file->scheme! in-path out-path (c99-emit-scheme-options))
  (display (string-append "[PASS] Generated Direct-Style C99 parser: " out-path "\n")))
