;;; =======================================================================
;;; Build-time PEG Meta-Grammar Direct-Style Static Scheme Parser Generator (Issue #1250)
;;; Generates src/peg/compiler/generated_meta_parser.scm from src/peg/grammars/peg_meta.peg
;;; =======================================================================

(let ((in-path "src/peg/grammars/peg_meta.peg")
      (out-path "src/peg/compiler/generated_meta_parser.scm"))
  (write-peg-file->scheme! in-path out-path (peg-meta-emit-options))
  (display (string-append "[PASS] Generated Direct-Style MetaGrammar parser: " out-path "\n")))
