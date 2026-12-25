;;; =======================================================================
;;; Auto-generated Direct-Style Static Scheme PEG Parser (Issue #948)
;;; Grammar: MetaGrammar | Prefix: peg-meta- | Entry: grammar_file
;;; Zero CPS combinators, zero closure chains, zero local set!.
;;; =======================================================================

;;; Hoisted Character Class Predicates
(define *peg-meta-cc-0* (make-char-class-pred "A-Za-z0-9_" #f))
(define *peg-meta-cc-1* (make-char-class-pred "{}\"'\\\\" #t))

;;; Rule: grammar_file [memo]
(define (peg-meta-grammar_file ctx pos)
  (peg-ds:rule-memo ctx 'grammar_file pos
    (lambda ()
      (let ((sp_0 (peg-meta-ws ctx pos)))
      (if sp_0
          (let ((sv_1 (parse-ctx-res-val ctx)))
            (let ((sp_2 (let ((np_4 (let rloop_5 ((rcur_6 sp_0) (racc_7 '()))
                            (let ((rnext_8 (peg-meta-top_item ctx rcur_6)))
                              (if (and rnext_8 (> rnext_8 rcur_6))
                                  (rloop_5 rnext_8 (cons (parse-ctx-res-val ctx) racc_7))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_7)) rcur_6))))))
                      (if np_4
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'items (parse-ctx-res-val ctx)))
                            np_4)
                          #f))))
                (if sp_2
                    (let ((sv_3 (parse-ctx-res-val ctx)))
                      (let ((sp_9 (let ((opt_11 (peg-meta-ws ctx sp_2)))
                                (if opt_11
                                    opt_11
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_2)))))
                          (if sp_9
                              (let ((sv_10 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1 sv_3 sv_10))
                                    sp_9))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: top_item [memo]
(define (peg-meta-top_item ctx pos)
  (peg-ds:rule-memo ctx 'top_item pos
    (lambda ()
      (or
      (peg-meta-grammar_decl ctx pos)
      (peg-meta-directive_decl ctx pos)
      (peg-meta-rule_def ctx pos)))))

;;; Rule: grammar_decl [memo]
(define (peg-meta-grammar_decl ctx pos)
  (peg-ds:rule-memo ctx 'grammar_decl pos
    (lambda ()
      (let ((sp_12 (peg-ds:lit ctx pos "grammar" 7 #\g "'grammar'")))
      (if sp_12
          (let ((sv_13 (parse-ctx-res-val ctx)))
            (let ((sp_14 (let ((pred_16 (peg-ds:char-class ctx sp_12 *peg-meta-cc-0* "[A-Za-z0-9_]")))
                      (if pred_16
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_12)))))
                (if sp_14
                    (let ((sv_15 (parse-ctx-res-val ctx)))
                      (let ((sp_17 (peg-meta-ws ctx sp_14)))
                          (if sp_17
                              (let ((sv_18 (parse-ctx-res-val ctx)))
                                (let ((sp_19 (let ((np_21 (peg-meta-ident ctx sp_17)))
                                          (if np_21
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                                                np_21)
                                              #f))))
                                    (if sp_19
                                        (let ((sv_20 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_13 sv_15 sv_18 sv_20))
                                              sp_19))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: directive_decl [memo]
(define (peg-meta-directive_decl ctx pos)
  (peg-ds:rule-memo ctx 'directive_decl pos
    (lambda ()
      (let ((sp_22 (peg-ds:lit1 ctx pos #\@ "@" "'@'")))
      (if sp_22
          (let ((sv_23 (parse-ctx-res-val ctx)))
            (let ((sp_24 (let ((np_26 (peg-meta-ident ctx sp_22)))
                      (if np_26
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                            np_26)
                          #f))))
                (if sp_24
                    (let ((sv_25 (parse-ctx-res-val ctx)))
                      (let ((sp_27 (let ((np_29 (peg-meta-action_block ctx sp_24)))
                                (if np_29
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                                      np_29)
                                    #f))))
                          (if sp_27
                              (let ((sv_28 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_23 sv_25 sv_28))
                                    sp_27))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_def [memo]
(define (peg-meta-rule_def ctx pos)
  (peg-ds:rule-memo ctx 'rule_def pos
    (lambda ()
      (let ((sp_30 (let ((np_32 (peg-meta-ident ctx pos)))
            (if np_32
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_32)
                #f))))
      (if sp_30
          (let ((sv_31 (parse-ctx-res-val ctx)))
            (let ((sp_33 (or
                      (peg-ds:lit1 ctx sp_30 #\: ":" "':'")
                      (peg-ds:lit ctx sp_30 "<-" 2 #\< "'<-'")
                      (peg-ds:lit1 ctx sp_30 #\= "=" "'='"))))
                (if sp_33
                    (let ((sv_34 (parse-ctx-res-val ctx)))
                      (let ((sp_35 (peg-meta-ws ctx sp_33)))
                          (if sp_35
                              (let ((sv_36 (parse-ctx-res-val ctx)))
                                (let ((sp_37 (let ((np_39 (peg-meta-choice_expr ctx sp_35)))
                                          (if np_39
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                                np_39)
                                              #f))))
                                    (if sp_37
                                        (let ((sv_38 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_31 sv_34 sv_36 sv_38))
                                              sp_37))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: choice_expr [memo]
(define (peg-meta-choice_expr ctx pos)
  (peg-ds:rule-memo ctx 'choice_expr pos
    (lambda ()
      (let ((pos (peg-ds:meta-opt-lead-pipe ctx pos)))
      (let ((sp_40 (let ((np_42 (peg-meta-alt_expr ctx pos)))
              (if np_42
                  (begin
                    (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                    np_42)
                  #f))))
        (if sp_40
            (let ((sv_41 (parse-ctx-res-val ctx)))
              (let ((sp_43 (let ((np_45 (let rloop_46 ((rcur_47 sp_40) (racc_48 '()))
                              (let ((rnext_49 (peg-meta-choice_rest ctx rcur_47)))
                                (if (and rnext_49 (> rnext_49 rcur_47))
                                    (rloop_46 rnext_49 (cons (parse-ctx-res-val ctx) racc_48))
                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_48)) rcur_47))))))
                        (if np_45
                            (begin
                              (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                              np_45)
                            #f))))
                  (if sp_43
                      (let ((sv_44 (parse-ctx-res-val ctx)))
                        (begin
                            (parse-ctx-res-val-set! ctx (list sv_41 sv_44))
                            sp_43))
                      #f)))
            #f))))))

;;; Rule: choice_rest [memo]
(define (peg-meta-choice_rest ctx pos)
  (peg-ds:rule-memo ctx 'choice_rest pos
    (lambda ()
      (let ((sp_50 (or
            (peg-ds:lit1 ctx pos #\| "|" "'|'")
            (peg-ds:lit1 ctx pos #\/ "/" "'/'"))))
      (if sp_50
          (let ((sv_51 (parse-ctx-res-val ctx)))
            (let ((sp_52 (peg-meta-ws ctx sp_50)))
                (if sp_52
                    (let ((sv_53 (parse-ctx-res-val ctx)))
                      (let ((sp_54 (let ((np_56 (peg-meta-alt_expr ctx sp_52)))
                                (if np_56
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'alt (parse-ctx-res-val ctx)))
                                      np_56)
                                    #f))))
                          (if sp_54
                              (let ((sv_55 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_51 sv_53 sv_55))
                                    sp_54))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: alt_expr [memo]
(define (peg-meta-alt_expr ctx pos)
  (peg-ds:rule-memo ctx 'alt_expr pos
    (lambda ()
      (let ((sp_57 (let ((np_59 (peg-meta-seq_expr ctx pos)))
            (if np_59
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'seq (parse-ctx-res-val ctx)))
                  np_59)
                #f))))
      (if sp_57
          (let ((sv_58 (parse-ctx-res-val ctx)))
            (let ((sp_60 (let ((np_62 (let ((opt_63 (peg-meta-action_block ctx sp_57)))
                            (if opt_63
                                opt_63
                                (begin (parse-ctx-res-val-set! ctx #f) sp_57)))))
                      (if np_62
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                            np_62)
                          #f))))
                (if sp_60
                    (let ((sv_61 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_58 sv_61))
                          sp_60))
                    #f)))
          #f)))))

;;; Rule: seq_expr [memo]
(define (peg-meta-seq_expr ctx pos)
  (peg-ds:rule-memo ctx 'seq_expr pos
    (lambda ()
      (let ((np_64 (let ((rp1_69 (peg-meta-prefixed ctx pos)))
            (if rp1_69
                (let ((rv1_70 (parse-ctx-res-val ctx)))
                  (if (<= rp1_69 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_70)) rp1_69)
                      (let rloop_65 ((rcur_66 rp1_69) (racc_67 (list rv1_70)))
                        (let ((rnext_68 (peg-meta-prefixed ctx rcur_66)))
                          (if (and rnext_68 (> rnext_68 rcur_66))
                              (rloop_65 rnext_68 (cons (parse-ctx-res-val ctx) racc_67))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_67)) rcur_66))))))
                #f))))
      (if np_64
          (begin
            (parse-ctx-res-val-set! ctx (cons 'items (parse-ctx-res-val ctx)))
            np_64)
          #f)))))

;;; Rule: prefixed [memo]
(define (peg-meta-prefixed ctx pos)
  (peg-ds:rule-memo ctx 'prefixed pos
    (lambda ()
      (let ((sp_71 (let ((pred_73 (peg-meta-new_rule_head ctx pos)))
            (if pred_73
                #f
                (begin (parse-ctx-res-val-set! ctx #t) pos)))))
      (if sp_71
          (let ((sv_72 (parse-ctx-res-val ctx)))
            (let ((sp_74 (let ((np_76 (peg-meta-prefix_item ctx sp_71)))
                      (if np_76
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'item (parse-ctx-res-val ctx)))
                            np_76)
                          #f))))
                (if sp_74
                    (let ((sv_75 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_72 sv_75))
                          sp_74))
                    #f)))
          #f)))))

;;; Rule: new_rule_head [memo]
(define (peg-meta-new_rule_head ctx pos)
  (peg-ds:rule-memo ctx 'new_rule_head pos
    (lambda ()
      (peg-ds:meta-new-rule-head ctx pos))))

;;; Rule: prefix_item [memo]
(define (peg-meta-prefix_item ctx pos)
  (peg-ds:rule-memo ctx 'prefix_item pos
    (lambda ()
      (or
      (peg-meta-named_expr ctx pos)
      (peg-meta-cut_op ctx pos)
      (peg-meta-pos_pred ctx pos)
      (peg-meta-neg_pred ctx pos)
      (peg-meta-suffixed ctx pos)))))

;;; Rule: cut_op [memo]
(define (peg-meta-cut_op ctx pos)
  (peg-ds:rule-memo ctx 'cut_op pos
    (lambda ()
      (let ((sp_77 (peg-ds:lit1 ctx pos #\~ "~" "'~'")))
      (if sp_77
          (let ((sv_78 (parse-ctx-res-val ctx)))
            (let ((sp_79 (peg-meta-ws ctx sp_77)))
                (if sp_79
                    (let ((sv_80 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_78 sv_80))
                          sp_79))
                    #f)))
          #f)))))

;;; Rule: named_expr [memo]
(define (peg-meta-named_expr ctx pos)
  (peg-ds:rule-memo ctx 'named_expr pos
    (lambda ()
      (let ((sp_81 (let ((np_83 (peg-meta-ident ctx pos)))
            (if np_83
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_83)
                #f))))
      (if sp_81
          (let ((sv_82 (parse-ctx-res-val ctx)))
            (let ((sp_84 (or
                      (peg-ds:lit1 ctx sp_81 #\= "=" "'='")
                      (peg-ds:lit1 ctx sp_81 #\: ":" "':'"))))
                (if sp_84
                    (let ((sv_85 (parse-ctx-res-val ctx)))
                      (let ((sp_86 (peg-meta-ws ctx sp_84)))
                          (if sp_86
                              (let ((sv_87 (parse-ctx-res-val ctx)))
                                (let ((sp_88 (let ((np_90 (peg-meta-suffixed ctx sp_86)))
                                          (if np_90
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                                np_90)
                                              #f))))
                                    (if sp_88
                                        (let ((sv_89 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_82 sv_85 sv_87 sv_89))
                                              sp_88))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: pos_pred [memo]
(define (peg-meta-pos_pred ctx pos)
  (peg-ds:rule-memo ctx 'pos_pred pos
    (lambda ()
      (let ((sp_91 (or
            (peg-ds:lit ctx pos "&&" 2 #\& "'&&'")
            (peg-ds:lit1 ctx pos #\& "&" "'&'"))))
      (if sp_91
          (let ((sv_92 (parse-ctx-res-val ctx)))
            (let ((sp_93 (peg-meta-ws ctx sp_91)))
                (if sp_93
                    (let ((sv_94 (parse-ctx-res-val ctx)))
                      (let ((sp_95 (let ((np_97 (peg-meta-suffixed ctx sp_93)))
                                (if np_97
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_97)
                                    #f))))
                          (if sp_95
                              (let ((sv_96 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_92 sv_94 sv_96))
                                    sp_95))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: neg_pred [memo]
(define (peg-meta-neg_pred ctx pos)
  (peg-ds:rule-memo ctx 'neg_pred pos
    (lambda ()
      (let ((sp_98 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
      (if sp_98
          (let ((sv_99 (parse-ctx-res-val ctx)))
            (let ((sp_100 (peg-meta-ws ctx sp_98)))
                (if sp_100
                    (let ((sv_101 (parse-ctx-res-val ctx)))
                      (let ((sp_102 (let ((np_104 (peg-meta-suffixed ctx sp_100)))
                                (if np_104
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_104)
                                    #f))))
                          (if sp_102
                              (let ((sv_103 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_99 sv_101 sv_103))
                                    sp_102))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffixed [memo]
(define (peg-meta-suffixed ctx pos)
  (peg-ds:rule-memo ctx 'suffixed pos
    (lambda ()
      (or
      (peg-meta-gather_expr ctx pos)
      (let ((sp_105 (let ((np_107 (peg-meta-primary ctx pos)))
                (if np_107
                    (begin
                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                      np_107)
                    #f))))
          (if sp_105
              (let ((sv_106 (parse-ctx-res-val ctx)))
                (let ((sp_108 (let ((np_110 (let ((opt_111 (peg-meta-suffix_op ctx sp_105)))
                                (if opt_111
                                    opt_111
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_105)))))
                          (if np_110
                              (begin
                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                np_110)
                              #f))))
                    (if sp_108
                        (let ((sv_109 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_106 sv_109))
                              sp_108))
                        #f)))
              #f))))))

;;; Rule: gather_expr [memo]
(define (peg-meta-gather_expr ctx pos)
  (peg-ds:rule-memo ctx 'gather_expr pos
    (lambda ()
      (let ((sp_112 (let ((np_114 (peg-meta-primary ctx pos)))
            (if np_114
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'sep (parse-ctx-res-val ctx)))
                  np_114)
                #f))))
      (if sp_112
          (let ((sv_113 (parse-ctx-res-val ctx)))
            (let ((sp_115 (peg-ds:lit1 ctx sp_112 #\. "." "'.'")))
                (if sp_115
                    (let ((sv_116 (parse-ctx-res-val ctx)))
                      (let ((sp_117 (let ((np_119 (peg-meta-primary ctx sp_115)))
                                (if np_119
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'elem (parse-ctx-res-val ctx)))
                                      np_119)
                                    #f))))
                          (if sp_117
                              (let ((sv_118 (parse-ctx-res-val ctx)))
                                (let ((sp_120 (let ((np_122 (or
                                                (peg-ds:lit1 ctx sp_117 #\+ "+" "'+'")
                                                (peg-ds:lit1 ctx sp_117 #\* "*" "'*'"))))
                                          (if np_122
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                                np_122)
                                              #f))))
                                    (if sp_120
                                        (let ((sv_121 (parse-ctx-res-val ctx)))
                                          (let ((sp_123 (peg-meta-ws ctx sp_120)))
                                              (if sp_123
                                                  (let ((sv_124 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_113 sv_116 sv_118 sv_121 sv_124))
                                                        sp_123))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffix_op [memo]
(define (peg-meta-suffix_op ctx pos)
  (peg-ds:rule-memo ctx 'suffix_op pos
    (lambda ()
      (let ((sp_125 (let ((np_127 (or
                  (peg-ds:lit1 ctx pos #\* "*" "'*'")
                  (peg-ds:lit1 ctx pos #\+ "+" "'+'")
                  (peg-ds:lit1 ctx pos #\? "?" "'?'"))))
            (if np_127
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                  np_127)
                #f))))
      (if sp_125
          (let ((sv_126 (parse-ctx-res-val ctx)))
            (let ((sp_128 (peg-meta-ws ctx sp_125)))
                (if sp_128
                    (let ((sv_129 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_126 sv_129))
                          sp_128))
                    #f)))
          #f)))))

;;; Rule: primary [memo]
(define (peg-meta-primary ctx pos)
  (peg-ds:rule-memo ctx 'primary pos
    (lambda ()
      (or
      (peg-meta-lit_str ctx pos)
      (peg-meta-regex_lit ctx pos)
      (peg-meta-char_class ctx pos)
      (peg-meta-any_char ctx pos)
      (peg-meta-group_expr ctx pos)
      (peg-meta-opt_bracket_expr ctx pos)
      (peg-meta-rule_ref ctx pos)))))

;;; Rule: opt_bracket_expr [memo]
(define (peg-meta-opt_bracket_expr ctx pos)
  (peg-ds:rule-memo ctx 'opt_bracket_expr pos
    (lambda ()
      (let ((sp_130 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
      (if sp_130
          (let ((sv_131 (parse-ctx-res-val ctx)))
            (let ((sp_132 (peg-meta-ws ctx sp_130)))
                (if sp_132
                    (let ((sv_133 (parse-ctx-res-val ctx)))
                      (let ((sp_134 (let ((np_136 (peg-meta-choice_expr ctx sp_132)))
                                (if np_136
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_136)
                                    #f))))
                          (if sp_134
                              (let ((sv_135 (parse-ctx-res-val ctx)))
                                (let ((sp_137 (peg-ds:lit1 ctx sp_134 #\] "]" "']'")))
                                    (if sp_137
                                        (let ((sv_138 (parse-ctx-res-val ctx)))
                                          (let ((sp_139 (peg-meta-ws ctx sp_137)))
                                              (if sp_139
                                                  (let ((sv_140 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_131 sv_133 sv_135 sv_138 sv_140))
                                                        sp_139))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: lit_str [memo]
(define (peg-meta-lit_str ctx pos)
  (peg-ds:rule-memo ctx 'lit_str pos
    (lambda ()
      (let ((np_141 (or
            (peg-meta-str_dq ctx pos)
            (peg-meta-str_sq ctx pos))))
      (if np_141
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_141)
          #f)))))

;;; Rule: regex_lit [memo]
(define (peg-meta-regex_lit ctx pos)
  (peg-ds:rule-memo ctx 'regex_lit pos
    (lambda ()
      (let ((np_142 (peg-meta-regex_tok ctx pos)))
      (if np_142
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_142)
          #f)))))

;;; Rule: char_class [memo]
(define (peg-meta-char_class ctx pos)
  (peg-ds:rule-memo ctx 'char_class pos
    (lambda ()
      (let ((np_143 (peg-meta-char_class_tok ctx pos)))
      (if np_143
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_143)
          #f)))))

;;; Rule: any_char [memo]
(define (peg-meta-any_char ctx pos)
  (peg-ds:rule-memo ctx 'any_char pos
    (lambda ()
      (let ((sp_144 (peg-ds:lit1 ctx pos #\. "." "'.'")))
      (if sp_144
          (let ((sv_145 (parse-ctx-res-val ctx)))
            (let ((sp_146 (peg-meta-ws ctx sp_144)))
                (if sp_146
                    (let ((sv_147 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_145 sv_147))
                          sp_146))
                    #f)))
          #f)))))

;;; Rule: group_expr [memo]
(define (peg-meta-group_expr ctx pos)
  (peg-ds:rule-memo ctx 'group_expr pos
    (lambda ()
      (let ((sp_148 (peg-ds:lit1 ctx pos #\( "(" "'('")))
      (if sp_148
          (let ((sv_149 (parse-ctx-res-val ctx)))
            (let ((sp_150 (peg-meta-ws ctx sp_148)))
                (if sp_150
                    (let ((sv_151 (parse-ctx-res-val ctx)))
                      (let ((sp_152 (let ((np_154 (peg-meta-choice_expr ctx sp_150)))
                                (if np_154
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_154)
                                    #f))))
                          (if sp_152
                              (let ((sv_153 (parse-ctx-res-val ctx)))
                                (let ((sp_155 (peg-ds:lit1 ctx sp_152 #\) ")" "')'")))
                                    (if sp_155
                                        (let ((sv_156 (parse-ctx-res-val ctx)))
                                          (let ((sp_157 (peg-meta-ws ctx sp_155)))
                                              (if sp_157
                                                  (let ((sv_158 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_149 sv_151 sv_153 sv_156 sv_158))
                                                        sp_157))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_ref [memo]
(define (peg-meta-rule_ref ctx pos)
  (peg-ds:rule-memo ctx 'rule_ref pos
    (lambda ()
      (let ((np_159 (peg-meta-ident ctx pos)))
      (if np_159
          (begin
            (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
            np_159)
          #f)))))

;;; Rule: action_block [memo]
(define (peg-meta-action_block ctx pos)
  (peg-ds:rule-memo ctx 'action_block pos
    (lambda ()
      (peg-ds:meta-action-block ctx pos))))

;;; Rule: action_piece [memo]
(define (peg-meta-action_piece ctx pos)
  (peg-ds:rule-memo ctx 'action_piece pos
    (lambda ()
      (or
      (let ((np_160 (peg-ds:scan-char-class-plus ctx pos *peg-meta-cc-1* "[^{}\"'\\\\]")))
          (if np_160
              (begin
                (parse-ctx-res-val-set! ctx (cons 'chunk (parse-ctx-res-val ctx)))
                np_160)
              #f))
      (let ((np_161 (peg-meta-raw_str_dq ctx pos)))
          (if np_161
              (begin
                (parse-ctx-res-val-set! ctx (cons 'dq (parse-ctx-res-val ctx)))
                np_161)
              #f))
      (let ((np_162 (peg-meta-raw_str_sq ctx pos)))
          (if np_162
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sq (parse-ctx-res-val ctx)))
                np_162)
              #f))
      (let ((np_163 (peg-ds:escape-pair ctx pos)))
          (if np_163
              (begin
                (parse-ctx-res-val-set! ctx (cons 'esc (parse-ctx-res-val ctx)))
                np_163)
              #f))
      (let ((np_164 (peg-meta-action_sub_block ctx pos)))
          (if np_164
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sub (parse-ctx-res-val ctx)))
                np_164)
              #f))))))

;;; Rule: action_sub_block [memo]
(define (peg-meta-action_sub_block ctx pos)
  (peg-ds:rule-memo ctx 'action_sub_block pos
    (lambda ()
      (let ((sp_165 (peg-ds:lit1 ctx pos #\{ "{" "'{'")))
      (if sp_165
          (let ((sv_166 (parse-ctx-res-val ctx)))
            (let ((sp_167 (let ((np_169 (let rloop_170 ((rcur_171 sp_165) (racc_172 '()))
                            (let ((rnext_173 (peg-meta-action_piece ctx rcur_171)))
                              (if (and rnext_173 (> rnext_173 rcur_171))
                                  (rloop_170 rnext_173 (cons (parse-ctx-res-val ctx) racc_172))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_172)) rcur_171))))))
                      (if np_169
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'pieces (parse-ctx-res-val ctx)))
                            np_169)
                          #f))))
                (if sp_167
                    (let ((sv_168 (parse-ctx-res-val ctx)))
                      (let ((sp_174 (peg-ds:lit1 ctx sp_167 #\} "}" "'}'")))
                          (if sp_174
                              (let ((sv_175 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_166 sv_168 sv_175))
                                    sp_174))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: ident [memo]
(define (peg-meta-ident ctx pos)
  (peg-ds:rule-memo ctx 'ident pos
    (lambda ()
      (let ((sp_176 (let ((np_178 (peg-ds:meta-ident ctx pos)))
            (if np_178
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_178)
                #f))))
      (if sp_176
          (let ((sv_177 (parse-ctx-res-val ctx)))
            (let ((sp_179 (peg-meta-ws ctx sp_176)))
                (if sp_179
                    (let ((sv_180 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_177 sv_180))
                          sp_179))
                    #f)))
          #f)))))

;;; Rule: str_dq [memo]
(define (peg-meta-str_dq ctx pos)
  (peg-ds:rule-memo ctx 'str_dq pos
    (lambda ()
      (let ((sp_181 (let ((np_183 (peg-meta-raw_str_dq ctx pos)))
            (if np_183
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
                  np_183)
                #f))))
      (if sp_181
          (let ((sv_182 (parse-ctx-res-val ctx)))
            (let ((sp_184 (peg-meta-ws ctx sp_181)))
                (if sp_184
                    (let ((sv_185 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_182 sv_185))
                          sp_184))
                    #f)))
          #f)))))

;;; Rule: str_sq [memo]
(define (peg-meta-str_sq ctx pos)
  (peg-ds:rule-memo ctx 'str_sq pos
    (lambda ()
      (let ((sp_186 (let ((np_188 (peg-meta-raw_str_sq ctx pos)))
            (if np_188
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
                  np_188)
                #f))))
      (if sp_186
          (let ((sv_187 (parse-ctx-res-val ctx)))
            (let ((sp_189 (peg-meta-ws ctx sp_186)))
                (if sp_189
                    (let ((sv_190 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_187 sv_190))
                          sp_189))
                    #f)))
          #f)))))

;;; Rule: regex_tok [memo]
(define (peg-meta-regex_tok ctx pos)
  (peg-ds:rule-memo ctx 'regex_tok pos
    (lambda ()
      (let ((sp_191 (let ((np_193 (peg-ds:meta-regex-lit ctx pos)))
            (if np_193
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'r (parse-ctx-res-val ctx)))
                  np_193)
                #f))))
      (if sp_191
          (let ((sv_192 (parse-ctx-res-val ctx)))
            (let ((sp_194 (peg-meta-ws ctx sp_191)))
                (if sp_194
                    (let ((sv_195 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_192 sv_195))
                          sp_194))
                    #f)))
          #f)))))

;;; Rule: char_class_tok [memo]
(define (peg-meta-char_class_tok ctx pos)
  (peg-ds:rule-memo ctx 'char_class_tok pos
    (lambda ()
      (let ((sp_196 (let ((np_198 (peg-ds:meta-char-class ctx pos)))
            (if np_198
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
                  np_198)
                #f))))
      (if sp_196
          (let ((sv_197 (parse-ctx-res-val ctx)))
            (let ((sp_199 (peg-meta-ws ctx sp_196)))
                (if sp_199
                    (let ((sv_200 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_197 sv_200))
                          sp_199))
                    #f)))
          #f)))))

;;; Rule: raw_str_dq [bare]
(define (peg-meta-raw_str_dq ctx pos)
  (peg-ds:meta-string-lit ctx pos))

;;; Rule: raw_str_sq [bare]
(define (peg-meta-raw_str_sq ctx pos)
  (peg-ds:meta-string-lit ctx pos))

;;; Rule: ws [bare]
(define (peg-meta-ws ctx pos)
  (peg-ds:meta-ws ctx pos))

;;; Top-Level Direct-Style Parser Entrypoints
(define peg-meta-parse-partial
  (case-lambda
    ((text)
     (peg-ds:parse-partial peg-meta-grammar_file text))
    ((text pos)
     (peg-ds:parse-partial peg-meta-grammar_file text pos))))

(define (peg-meta-parse text)
  (peg-ds:parse peg-meta-grammar_file text))
