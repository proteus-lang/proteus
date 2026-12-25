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
            (let ((sp_14 (let ((serr_16 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_17 (peg-ds:char-class ctx sp_12 *peg-meta-cc-0* "[A-Za-z0-9_]")))
                        (parse-ctx-suppress-err?-set! ctx serr_16)
                        (if pred_17
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_12))))))
                (if sp_14
                    (let ((sv_15 (parse-ctx-res-val ctx)))
                      (let ((sp_18 (peg-meta-ws ctx sp_14)))
                          (if sp_18
                              (let ((sv_19 (parse-ctx-res-val ctx)))
                                (let ((sp_20 (let ((np_22 (peg-meta-ident ctx sp_18)))
                                          (if np_22
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                                                np_22)
                                              #f))))
                                    (if sp_20
                                        (let ((sv_21 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_13 sv_15 sv_19 sv_21))
                                              sp_20))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: directive_decl [memo]
(define (peg-meta-directive_decl ctx pos)
  (peg-ds:rule-memo ctx 'directive_decl pos
    (lambda ()
      (let ((sp_23 (peg-ds:lit1 ctx pos #\@ "@" "'@'")))
      (if sp_23
          (let ((sv_24 (parse-ctx-res-val ctx)))
            (let ((sp_25 (let ((np_27 (peg-meta-ident ctx sp_23)))
                      (if np_27
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                            np_27)
                          #f))))
                (if sp_25
                    (let ((sv_26 (parse-ctx-res-val ctx)))
                      (let ((sp_28 (let ((np_30 (peg-meta-action_block ctx sp_25)))
                                (if np_30
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                                      np_30)
                                    #f))))
                          (if sp_28
                              (let ((sv_29 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_24 sv_26 sv_29))
                                    sp_28))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_def [memo]
(define (peg-meta-rule_def ctx pos)
  (peg-ds:rule-memo ctx 'rule_def pos
    (lambda ()
      (let ((sp_31 (let ((np_33 (peg-meta-ident ctx pos)))
            (if np_33
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_33)
                #f))))
      (if sp_31
          (let ((sv_32 (parse-ctx-res-val ctx)))
            (let ((sp_34 (or
                      (peg-ds:lit1 ctx sp_31 #\: ":" "':'")
                      (peg-ds:lit ctx sp_31 "<-" 2 #\< "'<-'")
                      (peg-ds:lit1 ctx sp_31 #\= "=" "'='"))))
                (if sp_34
                    (let ((sv_35 (parse-ctx-res-val ctx)))
                      (let ((sp_36 (peg-meta-ws ctx sp_34)))
                          (if sp_36
                              (let ((sv_37 (parse-ctx-res-val ctx)))
                                (let ((sp_38 (let ((np_40 (peg-meta-choice_expr ctx sp_36)))
                                          (if np_40
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                                np_40)
                                              #f))))
                                    (if sp_38
                                        (let ((sv_39 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_32 sv_35 sv_37 sv_39))
                                              sp_38))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: choice_expr [memo]
(define (peg-meta-choice_expr ctx pos)
  (peg-ds:rule-memo ctx 'choice_expr pos
    (lambda ()
      (let ((pos (peg-ds:meta-opt-lead-pipe ctx pos)))
      (let ((sp_41 (let ((np_43 (peg-meta-alt_expr ctx pos)))
              (if np_43
                  (begin
                    (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                    np_43)
                  #f))))
        (if sp_41
            (let ((sv_42 (parse-ctx-res-val ctx)))
              (let ((sp_44 (let ((np_46 (let rloop_47 ((rcur_48 sp_41) (racc_49 '()))
                              (let ((rnext_50 (peg-meta-choice_rest ctx rcur_48)))
                                (if (and rnext_50 (> rnext_50 rcur_48))
                                    (rloop_47 rnext_50 (cons (parse-ctx-res-val ctx) racc_49))
                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_49)) rcur_48))))))
                        (if np_46
                            (begin
                              (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                              np_46)
                            #f))))
                  (if sp_44
                      (let ((sv_45 (parse-ctx-res-val ctx)))
                        (begin
                            (parse-ctx-res-val-set! ctx (list sv_42 sv_45))
                            sp_44))
                      #f)))
            #f))))))

;;; Rule: choice_rest [memo]
(define (peg-meta-choice_rest ctx pos)
  (peg-ds:rule-memo ctx 'choice_rest pos
    (lambda ()
      (let ((sp_51 (or
            (peg-ds:lit1 ctx pos #\| "|" "'|'")
            (peg-ds:lit1 ctx pos #\/ "/" "'/'"))))
      (if sp_51
          (let ((sv_52 (parse-ctx-res-val ctx)))
            (let ((sp_53 (peg-meta-ws ctx sp_51)))
                (if sp_53
                    (let ((sv_54 (parse-ctx-res-val ctx)))
                      (let ((sp_55 (let ((np_57 (peg-meta-alt_expr ctx sp_53)))
                                (if np_57
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'alt (parse-ctx-res-val ctx)))
                                      np_57)
                                    #f))))
                          (if sp_55
                              (let ((sv_56 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_52 sv_54 sv_56))
                                    sp_55))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: alt_expr [memo]
(define (peg-meta-alt_expr ctx pos)
  (peg-ds:rule-memo ctx 'alt_expr pos
    (lambda ()
      (let ((sp_58 (let ((np_60 (peg-meta-seq_expr ctx pos)))
            (if np_60
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'seq (parse-ctx-res-val ctx)))
                  np_60)
                #f))))
      (if sp_58
          (let ((sv_59 (parse-ctx-res-val ctx)))
            (let ((sp_61 (let ((np_63 (let ((opt_64 (peg-meta-action_block ctx sp_58)))
                            (if opt_64
                                opt_64
                                (begin (parse-ctx-res-val-set! ctx #f) sp_58)))))
                      (if np_63
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                            np_63)
                          #f))))
                (if sp_61
                    (let ((sv_62 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_59 sv_62))
                          sp_61))
                    #f)))
          #f)))))

;;; Rule: seq_expr [memo]
(define (peg-meta-seq_expr ctx pos)
  (peg-ds:rule-memo ctx 'seq_expr pos
    (lambda ()
      (let ((np_65 (let ((rp1_70 (peg-meta-prefixed ctx pos)))
            (if rp1_70
                (let ((rv1_71 (parse-ctx-res-val ctx)))
                  (if (<= rp1_70 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_71)) rp1_70)
                      (let rloop_66 ((rcur_67 rp1_70) (racc_68 (list rv1_71)))
                        (let ((rnext_69 (peg-meta-prefixed ctx rcur_67)))
                          (if (and rnext_69 (> rnext_69 rcur_67))
                              (rloop_66 rnext_69 (cons (parse-ctx-res-val ctx) racc_68))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_68)) rcur_67))))))
                #f))))
      (if np_65
          (begin
            (parse-ctx-res-val-set! ctx (cons 'items (parse-ctx-res-val ctx)))
            np_65)
          #f)))))

;;; Rule: prefixed [memo]
(define (peg-meta-prefixed ctx pos)
  (peg-ds:rule-memo ctx 'prefixed pos
    (lambda ()
      (let ((sp_72 (let ((serr_74 (parse-ctx-suppress-err? ctx)))
            (parse-ctx-suppress-err?-set! ctx #t)
            (let ((pred_75 (peg-meta-new_rule_head ctx pos)))
              (parse-ctx-suppress-err?-set! ctx serr_74)
              (if pred_75
                  #f
                  (begin (parse-ctx-res-val-set! ctx #t) pos))))))
      (if sp_72
          (let ((sv_73 (parse-ctx-res-val ctx)))
            (let ((sp_76 (let ((np_78 (peg-meta-prefix_item ctx sp_72)))
                      (if np_78
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'item (parse-ctx-res-val ctx)))
                            np_78)
                          #f))))
                (if sp_76
                    (let ((sv_77 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_73 sv_77))
                          sp_76))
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
      (let ((sp_79 (peg-ds:lit1 ctx pos #\~ "~" "'~'")))
      (if sp_79
          (let ((sv_80 (parse-ctx-res-val ctx)))
            (let ((sp_81 (peg-meta-ws ctx sp_79)))
                (if sp_81
                    (let ((sv_82 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_80 sv_82))
                          sp_81))
                    #f)))
          #f)))))

;;; Rule: named_expr [memo]
(define (peg-meta-named_expr ctx pos)
  (peg-ds:rule-memo ctx 'named_expr pos
    (lambda ()
      (let ((sp_83 (let ((np_85 (peg-meta-ident ctx pos)))
            (if np_85
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_85)
                #f))))
      (if sp_83
          (let ((sv_84 (parse-ctx-res-val ctx)))
            (let ((sp_86 (or
                      (peg-ds:lit1 ctx sp_83 #\= "=" "'='")
                      (peg-ds:lit1 ctx sp_83 #\: ":" "':'"))))
                (if sp_86
                    (let ((sv_87 (parse-ctx-res-val ctx)))
                      (let ((sp_88 (peg-meta-ws ctx sp_86)))
                          (if sp_88
                              (let ((sv_89 (parse-ctx-res-val ctx)))
                                (let ((sp_90 (let ((np_92 (peg-meta-suffixed ctx sp_88)))
                                          (if np_92
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                                np_92)
                                              #f))))
                                    (if sp_90
                                        (let ((sv_91 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_84 sv_87 sv_89 sv_91))
                                              sp_90))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: pos_pred [memo]
(define (peg-meta-pos_pred ctx pos)
  (peg-ds:rule-memo ctx 'pos_pred pos
    (lambda ()
      (let ((sp_93 (or
            (peg-ds:lit ctx pos "&&" 2 #\& "'&&'")
            (peg-ds:lit1 ctx pos #\& "&" "'&'"))))
      (if sp_93
          (let ((sv_94 (parse-ctx-res-val ctx)))
            (let ((sp_95 (peg-meta-ws ctx sp_93)))
                (if sp_95
                    (let ((sv_96 (parse-ctx-res-val ctx)))
                      (let ((sp_97 (let ((np_99 (peg-meta-suffixed ctx sp_95)))
                                (if np_99
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_99)
                                    #f))))
                          (if sp_97
                              (let ((sv_98 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_94 sv_96 sv_98))
                                    sp_97))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: neg_pred [memo]
(define (peg-meta-neg_pred ctx pos)
  (peg-ds:rule-memo ctx 'neg_pred pos
    (lambda ()
      (let ((sp_100 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
      (if sp_100
          (let ((sv_101 (parse-ctx-res-val ctx)))
            (let ((sp_102 (peg-meta-ws ctx sp_100)))
                (if sp_102
                    (let ((sv_103 (parse-ctx-res-val ctx)))
                      (let ((sp_104 (let ((np_106 (peg-meta-suffixed ctx sp_102)))
                                (if np_106
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_106)
                                    #f))))
                          (if sp_104
                              (let ((sv_105 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_101 sv_103 sv_105))
                                    sp_104))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffixed [memo]
(define (peg-meta-suffixed ctx pos)
  (peg-ds:rule-memo ctx 'suffixed pos
    (lambda ()
      (or
      (peg-meta-gather_expr ctx pos)
      (let ((sp_107 (let ((np_109 (peg-meta-primary ctx pos)))
                (if np_109
                    (begin
                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                      np_109)
                    #f))))
          (if sp_107
              (let ((sv_108 (parse-ctx-res-val ctx)))
                (let ((sp_110 (let ((np_112 (let ((opt_113 (peg-meta-suffix_op ctx sp_107)))
                                (if opt_113
                                    opt_113
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_107)))))
                          (if np_112
                              (begin
                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                np_112)
                              #f))))
                    (if sp_110
                        (let ((sv_111 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_108 sv_111))
                              sp_110))
                        #f)))
              #f))))))

;;; Rule: gather_expr [memo]
(define (peg-meta-gather_expr ctx pos)
  (peg-ds:rule-memo ctx 'gather_expr pos
    (lambda ()
      (let ((sp_114 (let ((np_116 (peg-meta-primary ctx pos)))
            (if np_116
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'sep (parse-ctx-res-val ctx)))
                  np_116)
                #f))))
      (if sp_114
          (let ((sv_115 (parse-ctx-res-val ctx)))
            (let ((sp_117 (peg-ds:lit1 ctx sp_114 #\. "." "'.'")))
                (if sp_117
                    (let ((sv_118 (parse-ctx-res-val ctx)))
                      (let ((sp_119 (let ((np_121 (peg-meta-primary ctx sp_117)))
                                (if np_121
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'elem (parse-ctx-res-val ctx)))
                                      np_121)
                                    #f))))
                          (if sp_119
                              (let ((sv_120 (parse-ctx-res-val ctx)))
                                (let ((sp_122 (let ((np_124 (or
                                                (peg-ds:lit1 ctx sp_119 #\+ "+" "'+'")
                                                (peg-ds:lit1 ctx sp_119 #\* "*" "'*'"))))
                                          (if np_124
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                                np_124)
                                              #f))))
                                    (if sp_122
                                        (let ((sv_123 (parse-ctx-res-val ctx)))
                                          (let ((sp_125 (peg-meta-ws ctx sp_122)))
                                              (if sp_125
                                                  (let ((sv_126 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_115 sv_118 sv_120 sv_123 sv_126))
                                                        sp_125))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffix_op [memo]
(define (peg-meta-suffix_op ctx pos)
  (peg-ds:rule-memo ctx 'suffix_op pos
    (lambda ()
      (let ((sp_127 (let ((np_129 (or
                  (peg-ds:lit1 ctx pos #\* "*" "'*'")
                  (peg-ds:lit1 ctx pos #\+ "+" "'+'")
                  (peg-ds:lit1 ctx pos #\? "?" "'?'"))))
            (if np_129
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                  np_129)
                #f))))
      (if sp_127
          (let ((sv_128 (parse-ctx-res-val ctx)))
            (let ((sp_130 (peg-meta-ws ctx sp_127)))
                (if sp_130
                    (let ((sv_131 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_128 sv_131))
                          sp_130))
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
      (let ((sp_132 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
      (if sp_132
          (let ((sv_133 (parse-ctx-res-val ctx)))
            (let ((sp_134 (peg-meta-ws ctx sp_132)))
                (if sp_134
                    (let ((sv_135 (parse-ctx-res-val ctx)))
                      (let ((sp_136 (let ((np_138 (peg-meta-choice_expr ctx sp_134)))
                                (if np_138
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_138)
                                    #f))))
                          (if sp_136
                              (let ((sv_137 (parse-ctx-res-val ctx)))
                                (let ((sp_139 (peg-ds:lit1 ctx sp_136 #\] "]" "']'")))
                                    (if sp_139
                                        (let ((sv_140 (parse-ctx-res-val ctx)))
                                          (let ((sp_141 (peg-meta-ws ctx sp_139)))
                                              (if sp_141
                                                  (let ((sv_142 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_133 sv_135 sv_137 sv_140 sv_142))
                                                        sp_141))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: lit_str [memo]
(define (peg-meta-lit_str ctx pos)
  (peg-ds:rule-memo ctx 'lit_str pos
    (lambda ()
      (let ((np_143 (or
            (peg-meta-str_dq ctx pos)
            (peg-meta-str_sq ctx pos))))
      (if np_143
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_143)
          #f)))))

;;; Rule: regex_lit [memo]
(define (peg-meta-regex_lit ctx pos)
  (peg-ds:rule-memo ctx 'regex_lit pos
    (lambda ()
      (let ((np_144 (peg-meta-regex_tok ctx pos)))
      (if np_144
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_144)
          #f)))))

;;; Rule: char_class [memo]
(define (peg-meta-char_class ctx pos)
  (peg-ds:rule-memo ctx 'char_class pos
    (lambda ()
      (let ((np_145 (peg-meta-char_class_tok ctx pos)))
      (if np_145
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_145)
          #f)))))

;;; Rule: any_char [memo]
(define (peg-meta-any_char ctx pos)
  (peg-ds:rule-memo ctx 'any_char pos
    (lambda ()
      (let ((sp_146 (peg-ds:lit1 ctx pos #\. "." "'.'")))
      (if sp_146
          (let ((sv_147 (parse-ctx-res-val ctx)))
            (let ((sp_148 (peg-meta-ws ctx sp_146)))
                (if sp_148
                    (let ((sv_149 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_147 sv_149))
                          sp_148))
                    #f)))
          #f)))))

;;; Rule: group_expr [memo]
(define (peg-meta-group_expr ctx pos)
  (peg-ds:rule-memo ctx 'group_expr pos
    (lambda ()
      (let ((sp_150 (peg-ds:lit1 ctx pos #\( "(" "'('")))
      (if sp_150
          (let ((sv_151 (parse-ctx-res-val ctx)))
            (let ((sp_152 (peg-meta-ws ctx sp_150)))
                (if sp_152
                    (let ((sv_153 (parse-ctx-res-val ctx)))
                      (let ((sp_154 (let ((np_156 (peg-meta-choice_expr ctx sp_152)))
                                (if np_156
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_156)
                                    #f))))
                          (if sp_154
                              (let ((sv_155 (parse-ctx-res-val ctx)))
                                (let ((sp_157 (peg-ds:lit1 ctx sp_154 #\) ")" "')'")))
                                    (if sp_157
                                        (let ((sv_158 (parse-ctx-res-val ctx)))
                                          (let ((sp_159 (peg-meta-ws ctx sp_157)))
                                              (if sp_159
                                                  (let ((sv_160 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_151 sv_153 sv_155 sv_158 sv_160))
                                                        sp_159))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_ref [memo]
(define (peg-meta-rule_ref ctx pos)
  (peg-ds:rule-memo ctx 'rule_ref pos
    (lambda ()
      (let ((np_161 (peg-meta-ident ctx pos)))
      (if np_161
          (begin
            (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
            np_161)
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
      (let ((np_162 (peg-ds:scan-char-class-plus ctx pos *peg-meta-cc-1* "[^{}\"'\\\\]")))
          (if np_162
              (begin
                (parse-ctx-res-val-set! ctx (cons 'chunk (parse-ctx-res-val ctx)))
                np_162)
              #f))
      (let ((np_163 (peg-meta-raw_str_dq ctx pos)))
          (if np_163
              (begin
                (parse-ctx-res-val-set! ctx (cons 'dq (parse-ctx-res-val ctx)))
                np_163)
              #f))
      (let ((np_164 (peg-meta-raw_str_sq ctx pos)))
          (if np_164
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sq (parse-ctx-res-val ctx)))
                np_164)
              #f))
      (let ((np_165 (peg-ds:escape-pair ctx pos)))
          (if np_165
              (begin
                (parse-ctx-res-val-set! ctx (cons 'esc (parse-ctx-res-val ctx)))
                np_165)
              #f))
      (let ((np_166 (peg-meta-action_sub_block ctx pos)))
          (if np_166
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sub (parse-ctx-res-val ctx)))
                np_166)
              #f))))))

;;; Rule: action_sub_block [memo]
(define (peg-meta-action_sub_block ctx pos)
  (peg-ds:rule-memo ctx 'action_sub_block pos
    (lambda ()
      (let ((sp_167 (peg-ds:lit1 ctx pos #\{ "{" "'{'")))
      (if sp_167
          (let ((sv_168 (parse-ctx-res-val ctx)))
            (let ((sp_169 (let ((np_171 (let rloop_172 ((rcur_173 sp_167) (racc_174 '()))
                            (let ((rnext_175 (peg-meta-action_piece ctx rcur_173)))
                              (if (and rnext_175 (> rnext_175 rcur_173))
                                  (rloop_172 rnext_175 (cons (parse-ctx-res-val ctx) racc_174))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_174)) rcur_173))))))
                      (if np_171
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'pieces (parse-ctx-res-val ctx)))
                            np_171)
                          #f))))
                (if sp_169
                    (let ((sv_170 (parse-ctx-res-val ctx)))
                      (let ((sp_176 (peg-ds:lit1 ctx sp_169 #\} "}" "'}'")))
                          (if sp_176
                              (let ((sv_177 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_168 sv_170 sv_177))
                                    sp_176))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: ident [memo]
(define (peg-meta-ident ctx pos)
  (peg-ds:rule-memo ctx 'ident pos
    (lambda ()
      (let ((sp_178 (let ((np_180 (peg-ds:meta-ident ctx pos)))
            (if np_180
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_180)
                #f))))
      (if sp_178
          (let ((sv_179 (parse-ctx-res-val ctx)))
            (let ((sp_181 (peg-meta-ws ctx sp_178)))
                (if sp_181
                    (let ((sv_182 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_179 sv_182))
                          sp_181))
                    #f)))
          #f)))))

;;; Rule: str_dq [memo]
(define (peg-meta-str_dq ctx pos)
  (peg-ds:rule-memo ctx 'str_dq pos
    (lambda ()
      (let ((sp_183 (let ((np_185 (peg-meta-raw_str_dq ctx pos)))
            (if np_185
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
                  np_185)
                #f))))
      (if sp_183
          (let ((sv_184 (parse-ctx-res-val ctx)))
            (let ((sp_186 (peg-meta-ws ctx sp_183)))
                (if sp_186
                    (let ((sv_187 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_184 sv_187))
                          sp_186))
                    #f)))
          #f)))))

;;; Rule: str_sq [memo]
(define (peg-meta-str_sq ctx pos)
  (peg-ds:rule-memo ctx 'str_sq pos
    (lambda ()
      (let ((sp_188 (let ((np_190 (peg-meta-raw_str_sq ctx pos)))
            (if np_190
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
                  np_190)
                #f))))
      (if sp_188
          (let ((sv_189 (parse-ctx-res-val ctx)))
            (let ((sp_191 (peg-meta-ws ctx sp_188)))
                (if sp_191
                    (let ((sv_192 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_189 sv_192))
                          sp_191))
                    #f)))
          #f)))))

;;; Rule: regex_tok [memo]
(define (peg-meta-regex_tok ctx pos)
  (peg-ds:rule-memo ctx 'regex_tok pos
    (lambda ()
      (let ((sp_193 (let ((np_195 (peg-ds:meta-regex-lit ctx pos)))
            (if np_195
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'r (parse-ctx-res-val ctx)))
                  np_195)
                #f))))
      (if sp_193
          (let ((sv_194 (parse-ctx-res-val ctx)))
            (let ((sp_196 (peg-meta-ws ctx sp_193)))
                (if sp_196
                    (let ((sv_197 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_194 sv_197))
                          sp_196))
                    #f)))
          #f)))))

;;; Rule: char_class_tok [memo]
(define (peg-meta-char_class_tok ctx pos)
  (peg-ds:rule-memo ctx 'char_class_tok pos
    (lambda ()
      (let ((sp_198 (let ((np_200 (peg-ds:meta-char-class ctx pos)))
            (if np_200
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
                  np_200)
                #f))))
      (if sp_198
          (let ((sv_199 (parse-ctx-res-val ctx)))
            (let ((sp_201 (peg-meta-ws ctx sp_198)))
                (if sp_201
                    (let ((sv_202 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_199 sv_202))
                          sp_201))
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

(define (peg-meta-parse-result text)
  (peg-ds:parse-result peg-meta-grammar_file text))
