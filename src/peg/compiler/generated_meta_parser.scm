;;; =======================================================================
;;; Auto-generated Direct-Style Static Scheme PEG Parser (Issue #948)
;;; Grammar: MetaGrammar | Prefix: peg-meta- | Entry: grammar_file
;;; Zero CPS combinators, zero closure chains, zero local set!.
;;; =======================================================================

;;; Hoisted Character Class Predicates
(define *peg-meta-cc-0* (make-char-class-pred "{}\"'\\\\" #t))

;;; Rule: grammar_file [memo]
(define (peg-meta-grammar_file ctx pos)
  (peg-ds:rule-memo ctx 'grammar_file pos
    (lambda ()
      (let ((sp_0 (peg-meta-ws ctx pos)))
      (if sp_0
          (let ((sv_1 (parse-ctx-res-val ctx)))
            (let ((sp_2 (let ((np_4 (let ((opt_5 (peg-meta-grammar_decl ctx sp_0)))
                            (if opt_5
                                opt_5
                                (begin (parse-ctx-res-val-set! ctx #f) sp_0)))))
                      (if np_4
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'g_decl (parse-ctx-res-val ctx)))
                            np_4)
                          #f))))
                (if sp_2
                    (let ((sv_3 (parse-ctx-res-val ctx)))
                      (let ((sp_6 (let ((np_8 (let ((opt_9 (peg-meta-header_decl ctx sp_2)))
                                      (if opt_9
                                          opt_9
                                          (begin (parse-ctx-res-val-set! ctx #f) sp_2)))))
                                (if np_8
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'h_decl (parse-ctx-res-val ctx)))
                                      np_8)
                                    #f))))
                          (if sp_6
                              (let ((sv_7 (parse-ctx-res-val ctx)))
                                (let ((sp_10 (let ((np_12 (let ((rp1_17 (peg-meta-rule_def ctx sp_6)))
                                                (if rp1_17
                                                    (let ((rv1_18 (parse-ctx-res-val ctx)))
                                                      (if (<= rp1_17 sp_6)
                                                          (begin (parse-ctx-res-val-set! ctx (list rv1_18)) rp1_17)
                                                          (let rloop_13 ((rcur_14 rp1_17) (racc_15 (list rv1_18)))
                                                            (let ((rnext_16 (peg-meta-rule_def ctx rcur_14)))
                                                              (if (and rnext_16 (> rnext_16 rcur_14))
                                                                  (rloop_13 rnext_16 (cons (parse-ctx-res-val ctx) racc_15))
                                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_15)) rcur_14))))))
                                                    #f))))
                                          (if np_12
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'rules (parse-ctx-res-val ctx)))
                                                np_12)
                                              #f))))
                                    (if sp_10
                                        (let ((sv_11 (parse-ctx-res-val ctx)))
                                          (let ((sp_19 (let ((opt_21 (peg-meta-ws ctx sp_10)))
                                                    (if opt_21
                                                        opt_21
                                                        (begin (parse-ctx-res-val-set! ctx #f) sp_10)))))
                                              (if sp_19
                                                  (let ((sv_20 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_1 sv_3 sv_7 sv_11 sv_20))
                                                        sp_19))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: grammar_decl [memo]
(define (peg-meta-grammar_decl ctx pos)
  (peg-ds:rule-memo ctx 'grammar_decl pos
    (lambda ()
      (let ((sp_22 (peg-ds:lit ctx pos "grammar" 7 #\g "'grammar'")))
      (if sp_22
          (let ((sv_23 (parse-ctx-res-val ctx)))
            (let ((sp_24 (peg-meta-ws ctx sp_22)))
                (if sp_24
                    (let ((sv_25 (parse-ctx-res-val ctx)))
                      (let ((sp_26 (let ((np_28 (peg-meta-ident ctx sp_24)))
                                (if np_28
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                                      np_28)
                                    #f))))
                          (if sp_26
                              (let ((sv_27 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_23 sv_25 sv_27))
                                    sp_26))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: header_decl [memo]
(define (peg-meta-header_decl ctx pos)
  (peg-ds:rule-memo ctx 'header_decl pos
    (lambda ()
      (let ((sp_29 (peg-ds:lit ctx pos "@header" 7 #\@ "'@header'")))
      (if sp_29
          (let ((sv_30 (parse-ctx-res-val ctx)))
            (let ((sp_31 (peg-meta-ws ctx sp_29)))
                (if sp_31
                    (let ((sv_32 (parse-ctx-res-val ctx)))
                      (let ((sp_33 (let ((np_35 (peg-meta-action_block ctx sp_31)))
                                (if np_35
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                                      np_35)
                                    #f))))
                          (if sp_33
                              (let ((sv_34 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_30 sv_32 sv_34))
                                    sp_33))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_def [memo]
(define (peg-meta-rule_def ctx pos)
  (peg-ds:rule-memo ctx 'rule_def pos
    (lambda ()
      (let ((sp_36 (let ((np_38 (peg-meta-ident ctx pos)))
            (if np_38
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_38)
                #f))))
      (if sp_36
          (let ((sv_37 (parse-ctx-res-val ctx)))
            (let ((sp_39 (or
                      (peg-ds:lit1 ctx sp_36 #\: ":" "':'")
                      (peg-ds:lit ctx sp_36 "<-" 2 #\< "'<-'")
                      (peg-ds:lit1 ctx sp_36 #\= "=" "'='"))))
                (if sp_39
                    (let ((sv_40 (parse-ctx-res-val ctx)))
                      (let ((sp_41 (peg-meta-ws ctx sp_39)))
                          (if sp_41
                              (let ((sv_42 (parse-ctx-res-val ctx)))
                                (let ((sp_43 (let ((np_45 (peg-meta-choice_expr ctx sp_41)))
                                          (if np_45
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                                np_45)
                                              #f))))
                                    (if sp_43
                                        (let ((sv_44 (parse-ctx-res-val ctx)))
                                          (let ((sp_46 (let ((np_48 (let ((opt_49 (peg-meta-action_block ctx sp_43)))
                                                          (if opt_49
                                                              opt_49
                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_43)))))
                                                    (if np_48
                                                        (begin
                                                          (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                                                          np_48)
                                                        #f))))
                                              (if sp_46
                                                  (let ((sv_47 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_37 sv_40 sv_42 sv_44 sv_47))
                                                        sp_46))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: choice_expr [memo]
(define (peg-meta-choice_expr ctx pos)
  (peg-ds:rule-memo ctx 'choice_expr pos
    (lambda ()
      (let ((pos (peg-ds:meta-opt-lead-pipe ctx pos)))
      (let ((sp_50 (let ((np_52 (peg-meta-alt_expr ctx pos)))
              (if np_52
                  (begin
                    (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                    np_52)
                  #f))))
        (if sp_50
            (let ((sv_51 (parse-ctx-res-val ctx)))
              (let ((sp_53 (let ((np_55 (let rloop_56 ((rcur_57 sp_50) (racc_58 '()))
                              (let ((rnext_59 (peg-meta-choice_rest ctx rcur_57)))
                                (if (and rnext_59 (> rnext_59 rcur_57))
                                    (rloop_56 rnext_59 (cons (parse-ctx-res-val ctx) racc_58))
                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_58)) rcur_57))))))
                        (if np_55
                            (begin
                              (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                              np_55)
                            #f))))
                  (if sp_53
                      (let ((sv_54 (parse-ctx-res-val ctx)))
                        (begin
                            (parse-ctx-res-val-set! ctx (list sv_51 sv_54))
                            sp_53))
                      #f)))
            #f))))))

;;; Rule: choice_rest [memo]
(define (peg-meta-choice_rest ctx pos)
  (peg-ds:rule-memo ctx 'choice_rest pos
    (lambda ()
      (let ((sp_60 (or
            (peg-ds:lit1 ctx pos #\| "|" "'|'")
            (peg-ds:lit1 ctx pos #\/ "/" "'/'"))))
      (if sp_60
          (let ((sv_61 (parse-ctx-res-val ctx)))
            (let ((sp_62 (peg-meta-ws ctx sp_60)))
                (if sp_62
                    (let ((sv_63 (parse-ctx-res-val ctx)))
                      (let ((sp_64 (let ((np_66 (peg-meta-alt_expr ctx sp_62)))
                                (if np_66
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'alt (parse-ctx-res-val ctx)))
                                      np_66)
                                    #f))))
                          (if sp_64
                              (let ((sv_65 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_61 sv_63 sv_65))
                                    sp_64))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: alt_expr [memo]
(define (peg-meta-alt_expr ctx pos)
  (peg-ds:rule-memo ctx 'alt_expr pos
    (lambda ()
      (let ((sp_67 (let ((np_69 (peg-meta-seq_expr ctx pos)))
            (if np_69
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'seq (parse-ctx-res-val ctx)))
                  np_69)
                #f))))
      (if sp_67
          (let ((sv_68 (parse-ctx-res-val ctx)))
            (let ((sp_70 (let ((np_72 (let ((opt_73 (peg-meta-action_block ctx sp_67)))
                            (if opt_73
                                opt_73
                                (begin (parse-ctx-res-val-set! ctx #f) sp_67)))))
                      (if np_72
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'act (parse-ctx-res-val ctx)))
                            np_72)
                          #f))))
                (if sp_70
                    (let ((sv_71 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_68 sv_71))
                          sp_70))
                    #f)))
          #f)))))

;;; Rule: seq_expr [memo]
(define (peg-meta-seq_expr ctx pos)
  (peg-ds:rule-memo ctx 'seq_expr pos
    (lambda ()
      (let ((np_74 (let ((rp1_79 (peg-meta-prefixed ctx pos)))
            (if rp1_79
                (let ((rv1_80 (parse-ctx-res-val ctx)))
                  (if (<= rp1_79 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_80)) rp1_79)
                      (let rloop_75 ((rcur_76 rp1_79) (racc_77 (list rv1_80)))
                        (let ((rnext_78 (peg-meta-prefixed ctx rcur_76)))
                          (if (and rnext_78 (> rnext_78 rcur_76))
                              (rloop_75 rnext_78 (cons (parse-ctx-res-val ctx) racc_77))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_77)) rcur_76))))))
                #f))))
      (if np_74
          (begin
            (parse-ctx-res-val-set! ctx (cons 'items (parse-ctx-res-val ctx)))
            np_74)
          #f)))))

;;; Rule: prefixed [memo]
(define (peg-meta-prefixed ctx pos)
  (peg-ds:rule-memo ctx 'prefixed pos
    (lambda ()
      (let ((sp_81 (let ((pred_83 (peg-meta-new_rule_head ctx pos)))
            (if pred_83
                #f
                (begin (parse-ctx-res-val-set! ctx #t) pos)))))
      (if sp_81
          (let ((sv_82 (parse-ctx-res-val ctx)))
            (let ((sp_84 (let ((np_86 (peg-meta-prefix_item ctx sp_81)))
                      (if np_86
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'item (parse-ctx-res-val ctx)))
                            np_86)
                          #f))))
                (if sp_84
                    (let ((sv_85 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_82 sv_85))
                          sp_84))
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
      (let ((sp_87 (peg-ds:lit1 ctx pos #\~ "~" "'~'")))
      (if sp_87
          (let ((sv_88 (parse-ctx-res-val ctx)))
            (let ((sp_89 (peg-meta-ws ctx sp_87)))
                (if sp_89
                    (let ((sv_90 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_88 sv_90))
                          sp_89))
                    #f)))
          #f)))))

;;; Rule: named_expr [memo]
(define (peg-meta-named_expr ctx pos)
  (peg-ds:rule-memo ctx 'named_expr pos
    (lambda ()
      (let ((sp_91 (let ((np_93 (peg-meta-ident ctx pos)))
            (if np_93
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
                  np_93)
                #f))))
      (if sp_91
          (let ((sv_92 (parse-ctx-res-val ctx)))
            (let ((sp_94 (or
                      (peg-ds:lit1 ctx sp_91 #\= "=" "'='")
                      (peg-ds:lit1 ctx sp_91 #\: ":" "':'"))))
                (if sp_94
                    (let ((sv_95 (parse-ctx-res-val ctx)))
                      (let ((sp_96 (peg-meta-ws ctx sp_94)))
                          (if sp_96
                              (let ((sv_97 (parse-ctx-res-val ctx)))
                                (let ((sp_98 (let ((np_100 (peg-meta-suffixed ctx sp_96)))
                                          (if np_100
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                                np_100)
                                              #f))))
                                    (if sp_98
                                        (let ((sv_99 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_92 sv_95 sv_97 sv_99))
                                              sp_98))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: pos_pred [memo]
(define (peg-meta-pos_pred ctx pos)
  (peg-ds:rule-memo ctx 'pos_pred pos
    (lambda ()
      (let ((sp_101 (peg-ds:lit1 ctx pos #\& "&" "'&'")))
      (if sp_101
          (let ((sv_102 (parse-ctx-res-val ctx)))
            (let ((sp_103 (peg-meta-ws ctx sp_101)))
                (if sp_103
                    (let ((sv_104 (parse-ctx-res-val ctx)))
                      (let ((sp_105 (let ((np_107 (peg-meta-suffixed ctx sp_103)))
                                (if np_107
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_107)
                                    #f))))
                          (if sp_105
                              (let ((sv_106 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_102 sv_104 sv_106))
                                    sp_105))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: neg_pred [memo]
(define (peg-meta-neg_pred ctx pos)
  (peg-ds:rule-memo ctx 'neg_pred pos
    (lambda ()
      (let ((sp_108 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
      (if sp_108
          (let ((sv_109 (parse-ctx-res-val ctx)))
            (let ((sp_110 (peg-meta-ws ctx sp_108)))
                (if sp_110
                    (let ((sv_111 (parse-ctx-res-val ctx)))
                      (let ((sp_112 (let ((np_114 (peg-meta-suffixed ctx sp_110)))
                                (if np_114
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                                      np_114)
                                    #f))))
                          (if sp_112
                              (let ((sv_113 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_109 sv_111 sv_113))
                                    sp_112))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffixed [memo]
(define (peg-meta-suffixed ctx pos)
  (peg-ds:rule-memo ctx 'suffixed pos
    (lambda ()
      (or
      (peg-meta-gather_expr ctx pos)
      (let ((sp_115 (let ((np_117 (peg-meta-primary ctx pos)))
                (if np_117
                    (begin
                      (parse-ctx-res-val-set! ctx (cons 'expr (parse-ctx-res-val ctx)))
                      np_117)
                    #f))))
          (if sp_115
              (let ((sv_116 (parse-ctx-res-val ctx)))
                (let ((sp_118 (let ((np_120 (let ((opt_121 (peg-meta-suffix_op ctx sp_115)))
                                (if opt_121
                                    opt_121
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_115)))))
                          (if np_120
                              (begin
                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                np_120)
                              #f))))
                    (if sp_118
                        (let ((sv_119 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_116 sv_119))
                              sp_118))
                        #f)))
              #f))))))

;;; Rule: gather_expr [memo]
(define (peg-meta-gather_expr ctx pos)
  (peg-ds:rule-memo ctx 'gather_expr pos
    (lambda ()
      (let ((sp_122 (let ((np_124 (peg-meta-primary ctx pos)))
            (if np_124
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'sep (parse-ctx-res-val ctx)))
                  np_124)
                #f))))
      (if sp_122
          (let ((sv_123 (parse-ctx-res-val ctx)))
            (let ((sp_125 (peg-ds:lit1 ctx sp_122 #\. "." "'.'")))
                (if sp_125
                    (let ((sv_126 (parse-ctx-res-val ctx)))
                      (let ((sp_127 (let ((np_129 (peg-meta-primary ctx sp_125)))
                                (if np_129
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'elem (parse-ctx-res-val ctx)))
                                      np_129)
                                    #f))))
                          (if sp_127
                              (let ((sv_128 (parse-ctx-res-val ctx)))
                                (let ((sp_130 (let ((np_132 (or
                                                (peg-ds:lit1 ctx sp_127 #\+ "+" "'+'")
                                                (peg-ds:lit1 ctx sp_127 #\* "*" "'*'"))))
                                          (if np_132
                                              (begin
                                                (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                                                np_132)
                                              #f))))
                                    (if sp_130
                                        (let ((sv_131 (parse-ctx-res-val ctx)))
                                          (let ((sp_133 (peg-meta-ws ctx sp_130)))
                                              (if sp_133
                                                  (let ((sv_134 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_123 sv_126 sv_128 sv_131 sv_134))
                                                        sp_133))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: suffix_op [memo]
(define (peg-meta-suffix_op ctx pos)
  (peg-ds:rule-memo ctx 'suffix_op pos
    (lambda ()
      (let ((sp_135 (let ((np_137 (or
                  (peg-ds:lit1 ctx pos #\* "*" "'*'")
                  (peg-ds:lit1 ctx pos #\+ "+" "'+'")
                  (peg-ds:lit1 ctx pos #\? "?" "'?'"))))
            (if np_137
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'op (parse-ctx-res-val ctx)))
                  np_137)
                #f))))
      (if sp_135
          (let ((sv_136 (parse-ctx-res-val ctx)))
            (let ((sp_138 (peg-meta-ws ctx sp_135)))
                (if sp_138
                    (let ((sv_139 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_136 sv_139))
                          sp_138))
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
      (let ((sp_140 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
      (if sp_140
          (let ((sv_141 (parse-ctx-res-val ctx)))
            (let ((sp_142 (peg-meta-ws ctx sp_140)))
                (if sp_142
                    (let ((sv_143 (parse-ctx-res-val ctx)))
                      (let ((sp_144 (let ((np_146 (peg-meta-choice_expr ctx sp_142)))
                                (if np_146
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_146)
                                    #f))))
                          (if sp_144
                              (let ((sv_145 (parse-ctx-res-val ctx)))
                                (let ((sp_147 (peg-ds:lit1 ctx sp_144 #\] "]" "']'")))
                                    (if sp_147
                                        (let ((sv_148 (parse-ctx-res-val ctx)))
                                          (let ((sp_149 (peg-meta-ws ctx sp_147)))
                                              (if sp_149
                                                  (let ((sv_150 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_141 sv_143 sv_145 sv_148 sv_150))
                                                        sp_149))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: lit_str [memo]
(define (peg-meta-lit_str ctx pos)
  (peg-ds:rule-memo ctx 'lit_str pos
    (lambda ()
      (let ((np_151 (or
            (peg-meta-str_dq ctx pos)
            (peg-meta-str_sq ctx pos))))
      (if np_151
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_151)
          #f)))))

;;; Rule: regex_lit [memo]
(define (peg-meta-regex_lit ctx pos)
  (peg-ds:rule-memo ctx 'regex_lit pos
    (lambda ()
      (let ((np_152 (peg-meta-regex_tok ctx pos)))
      (if np_152
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_152)
          #f)))))

;;; Rule: char_class [memo]
(define (peg-meta-char_class ctx pos)
  (peg-ds:rule-memo ctx 'char_class pos
    (lambda ()
      (let ((np_153 (peg-meta-char_class_tok ctx pos)))
      (if np_153
          (begin
            (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
            np_153)
          #f)))))

;;; Rule: any_char [memo]
(define (peg-meta-any_char ctx pos)
  (peg-ds:rule-memo ctx 'any_char pos
    (lambda ()
      (let ((sp_154 (peg-ds:lit1 ctx pos #\. "." "'.'")))
      (if sp_154
          (let ((sv_155 (parse-ctx-res-val ctx)))
            (let ((sp_156 (peg-meta-ws ctx sp_154)))
                (if sp_156
                    (let ((sv_157 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_155 sv_157))
                          sp_156))
                    #f)))
          #f)))))

;;; Rule: group_expr [memo]
(define (peg-meta-group_expr ctx pos)
  (peg-ds:rule-memo ctx 'group_expr pos
    (lambda ()
      (let ((sp_158 (peg-ds:lit1 ctx pos #\( "(" "'('")))
      (if sp_158
          (let ((sv_159 (parse-ctx-res-val ctx)))
            (let ((sp_160 (peg-meta-ws ctx sp_158)))
                (if sp_160
                    (let ((sv_161 (parse-ctx-res-val ctx)))
                      (let ((sp_162 (let ((np_164 (peg-meta-choice_expr ctx sp_160)))
                                (if np_164
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                                      np_164)
                                    #f))))
                          (if sp_162
                              (let ((sv_163 (parse-ctx-res-val ctx)))
                                (let ((sp_165 (peg-ds:lit1 ctx sp_162 #\) ")" "')'")))
                                    (if sp_165
                                        (let ((sv_166 (parse-ctx-res-val ctx)))
                                          (let ((sp_167 (peg-meta-ws ctx sp_165)))
                                              (if sp_167
                                                  (let ((sv_168 (parse-ctx-res-val ctx)))
                                                    (begin
                                                        (parse-ctx-res-val-set! ctx (list sv_159 sv_161 sv_163 sv_166 sv_168))
                                                        sp_167))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: rule_ref [memo]
(define (peg-meta-rule_ref ctx pos)
  (peg-ds:rule-memo ctx 'rule_ref pos
    (lambda ()
      (let ((np_169 (peg-meta-ident ctx pos)))
      (if np_169
          (begin
            (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
            np_169)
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
      (let ((np_170 (peg-ds:scan-char-class-plus ctx pos *peg-meta-cc-0* "[^{}\"'\\\\]")))
          (if np_170
              (begin
                (parse-ctx-res-val-set! ctx (cons 'chunk (parse-ctx-res-val ctx)))
                np_170)
              #f))
      (let ((np_171 (peg-meta-raw_str_dq ctx pos)))
          (if np_171
              (begin
                (parse-ctx-res-val-set! ctx (cons 'dq (parse-ctx-res-val ctx)))
                np_171)
              #f))
      (let ((np_172 (peg-meta-raw_str_sq ctx pos)))
          (if np_172
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sq (parse-ctx-res-val ctx)))
                np_172)
              #f))
      (let ((np_173 (peg-ds:escape-pair ctx pos)))
          (if np_173
              (begin
                (parse-ctx-res-val-set! ctx (cons 'esc (parse-ctx-res-val ctx)))
                np_173)
              #f))
      (let ((np_174 (peg-meta-action_sub_block ctx pos)))
          (if np_174
              (begin
                (parse-ctx-res-val-set! ctx (cons 'sub (parse-ctx-res-val ctx)))
                np_174)
              #f))))))

;;; Rule: action_sub_block [memo]
(define (peg-meta-action_sub_block ctx pos)
  (peg-ds:rule-memo ctx 'action_sub_block pos
    (lambda ()
      (let ((sp_175 (peg-ds:lit1 ctx pos #\{ "{" "'{'")))
      (if sp_175
          (let ((sv_176 (parse-ctx-res-val ctx)))
            (let ((sp_177 (let ((np_179 (let rloop_180 ((rcur_181 sp_175) (racc_182 '()))
                            (let ((rnext_183 (peg-meta-action_piece ctx rcur_181)))
                              (if (and rnext_183 (> rnext_183 rcur_181))
                                  (rloop_180 rnext_183 (cons (parse-ctx-res-val ctx) racc_182))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_182)) rcur_181))))))
                      (if np_179
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'pieces (parse-ctx-res-val ctx)))
                            np_179)
                          #f))))
                (if sp_177
                    (let ((sv_178 (parse-ctx-res-val ctx)))
                      (let ((sp_184 (peg-ds:lit1 ctx sp_177 #\} "}" "'}'")))
                          (if sp_184
                              (let ((sv_185 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_176 sv_178 sv_185))
                                    sp_184))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: ident [memo]
(define (peg-meta-ident ctx pos)
  (peg-ds:rule-memo ctx 'ident pos
    (lambda ()
      (let ((sp_186 (let ((np_188 (peg-ds:meta-ident ctx pos)))
            (if np_188
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'name (parse-ctx-res-val ctx)))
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

;;; Rule: str_dq [memo]
(define (peg-meta-str_dq ctx pos)
  (peg-ds:rule-memo ctx 'str_dq pos
    (lambda ()
      (let ((sp_191 (let ((np_193 (peg-meta-raw_str_dq ctx pos)))
            (if np_193
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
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

;;; Rule: str_sq [memo]
(define (peg-meta-str_sq ctx pos)
  (peg-ds:rule-memo ctx 'str_sq pos
    (lambda ()
      (let ((sp_196 (let ((np_198 (peg-meta-raw_str_sq ctx pos)))
            (if np_198
                (begin
                  (parse-ctx-res-val-set! ctx (cons 's (parse-ctx-res-val ctx)))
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

;;; Rule: regex_tok [memo]
(define (peg-meta-regex_tok ctx pos)
  (peg-ds:rule-memo ctx 'regex_tok pos
    (lambda ()
      (let ((sp_201 (let ((np_203 (peg-ds:meta-regex-lit ctx pos)))
            (if np_203
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'r (parse-ctx-res-val ctx)))
                  np_203)
                #f))))
      (if sp_201
          (let ((sv_202 (parse-ctx-res-val ctx)))
            (let ((sp_204 (peg-meta-ws ctx sp_201)))
                (if sp_204
                    (let ((sv_205 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_202 sv_205))
                          sp_204))
                    #f)))
          #f)))))

;;; Rule: char_class_tok [memo]
(define (peg-meta-char_class_tok ctx pos)
  (peg-ds:rule-memo ctx 'char_class_tok pos
    (lambda ()
      (let ((sp_206 (let ((np_208 (peg-ds:meta-char-class ctx pos)))
            (if np_208
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'raw (parse-ctx-res-val ctx)))
                  np_208)
                #f))))
      (if sp_206
          (let ((sv_207 (parse-ctx-res-val ctx)))
            (let ((sp_209 (peg-meta-ws ctx sp_206)))
                (if sp_209
                    (let ((sv_210 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_207 sv_210))
                          sp_209))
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
