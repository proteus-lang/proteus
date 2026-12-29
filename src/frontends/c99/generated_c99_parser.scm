;;; =======================================================================
;;; Auto-generated Direct-Style Static Scheme PEG Parser (Issue #948)
;;; Grammar: C99 | Prefix: c99ds- | Entry: translation_unit
;;; Zero CPS combinators, zero closure chains, zero local set!.
;;; =======================================================================

;;; Hoisted Character Class Predicates
(define *c99ds-cc-0* (make-char-class-pred "a-zA-Z_$" #f))
(define *c99ds-cc-1* (make-char-class-pred "a-zA-Z0-9_$" #f))
(define *c99ds-cc-2* (make-char-class-pred "0-9a-fA-F" #f))
(define *c99ds-cc-3* (make-char-class-pred "0-9" #f))
(define *c99ds-cc-4* (make-char-class-pred "0-7" #f))
(define *c99ds-cc-5* (make-char-class-pred "1-9" #f))
(define *c99ds-cc-6* (make-char-class-pred "'\\\\\\r\\n" #t))
(define *c99ds-cc-7* (make-char-class-pred "\"\\\\\\r\\n" #t))
(define *c99ds-cc-8* (make-char-class-pred " \\t\\r\\n" #f))
(define *c99ds-cc-9* (make-char-class-pred "\\r\\n" #t))

;;; Rule: translation_unit [bare]
(define (c99ds-translation_unit ctx env pos)
  (c99ds-override-translation-unit ctx env pos))

;;; Rule: external_declaration [memo]
(define (c99ds-external_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'external_declaration pos
    (lambda ()
      (or
      (c99ds-static_assert_decl ctx env pos)
      (c99ds-top_asm_decl ctx env pos)
      (c99ds-function_definition ctx env pos)
      (c99ds-declaration ctx env pos)
      (c99ds-empty_external_decl ctx env pos)))))

;;; Rule: static_assert_decl [memo]
(define (c99ds-static_assert_decl ctx env pos)
  (peg-ds:rule-memo ctx 'static_assert_decl pos
    (lambda ()
      (let ((rdec_45 (let ((sp_0 (peg-ds:lit ctx pos "_Static_assert" 14 #\_ "'_Static_assert'")))
      (if sp_0
          (let ((sv_1 (parse-ctx-res-val ctx)))
            (let ((sp_2 (let ((serr_4 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_5 (c99ds-ident_cont ctx env sp_0)))
                        (parse-ctx-suppress-err?-set! ctx serr_4)
                        (if pred_5
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_0))))))
                (if sp_2
                    (let ((sv_3 (parse-ctx-res-val ctx)))
                      (let ((sp_6 (c99ds-ws ctx env sp_2)))
                          (if sp_6
                              (let ((sv_7 (parse-ctx-res-val ctx)))
                                (let ((sp_8 (peg-ds:lit1 ctx sp_6 #\( "(" "'('")))
                                    (if sp_8
                                        (let ((sv_9 (parse-ctx-res-val ctx)))
                                          (let ((sp_10 (c99ds-ws ctx env sp_8)))
                                              (if sp_10
                                                  (let ((sv_11 (parse-ctx-res-val ctx)))
                                                    (let ((sp_12 (c99ds-constant_expr ctx env sp_10)))
                                                        (if sp_12
                                                            (let ((sv_13 (parse-ctx-res-val ctx)))
                                                              (let ((sp_14 (let ((opt_16 (let ((sp_17 (peg-ds:lit1 ctx sp_12 #\, "," "','")))
                                                                              (if sp_17
                                                                                  (let ((sv_18 (parse-ctx-res-val ctx)))
                                                                                    (let ((sp_19 (c99ds-ws ctx env sp_17)))
                                                                                        (if sp_19
                                                                                            (let ((sv_20 (parse-ctx-res-val ctx)))
                                                                                              (let ((sp_21 (let ((rp1_27 (let ((sp_29 (c99ds-string_literal ctx env sp_19)))
                                                                                                              (if sp_29
                                                                                                                  (let ((sv_30 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_31 (c99ds-ws ctx env sp_29)))
                                                                                                                        (if sp_31
                                                                                                                            (let ((sv_32 (parse-ctx-res-val ctx)))
                                                                                                                              (begin
                                                                                                                                  (parse-ctx-res-val-set! ctx (list sv_30 sv_32))
                                                                                                                                  sp_31))
                                                                                                                            #f)))
                                                                                                                  #f))))
                                                                                                        (if rp1_27
                                                                                                            (let ((rv1_28 (parse-ctx-res-val ctx)))
                                                                                                              (if (<= rp1_27 sp_19)
                                                                                                                  (begin (parse-ctx-res-val-set! ctx (list rv1_28)) rp1_27)
                                                                                                                  (let rloop_23 ((rcur_24 rp1_27) (racc_25 (list rv1_28)))
                                                                                                                    (let ((rnext_26 (let ((sp_33 (c99ds-string_literal ctx env rcur_24)))
                                                                                                                      (if sp_33
                                                                                                                          (let ((sv_34 (parse-ctx-res-val ctx)))
                                                                                                                            (let ((sp_35 (c99ds-ws ctx env sp_33)))
                                                                                                                                (if sp_35
                                                                                                                                    (let ((sv_36 (parse-ctx-res-val ctx)))
                                                                                                                                      (begin
                                                                                                                                          (parse-ctx-res-val-set! ctx (list sv_34 sv_36))
                                                                                                                                          sp_35))
                                                                                                                                    #f)))
                                                                                                                          #f))))
                                                                                                                      (if (and rnext_26 (> rnext_26 rcur_24))
                                                                                                                          (rloop_23 rnext_26 (cons (parse-ctx-res-val ctx) racc_25))
                                                                                                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_25)) rcur_24))))))
                                                                                                            #f))))
                                                                                                  (if sp_21
                                                                                                      (let ((sv_22 (parse-ctx-res-val ctx)))
                                                                                                        (begin
                                                                                                            (parse-ctx-res-val-set! ctx (list sv_18 sv_20 sv_22))
                                                                                                            sp_21))
                                                                                                      #f)))
                                                                                            #f)))
                                                                                  #f))))
                                                                        (if opt_16
                                                                            opt_16
                                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_12)))))
                                                                  (if sp_14
                                                                      (let ((sv_15 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_37 (peg-ds:lit1 ctx sp_14 #\) ")" "')'")))
                                                                            (if sp_37
                                                                                (let ((sv_38 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_39 (c99ds-ws ctx env sp_37)))
                                                                                      (if sp_39
                                                                                          (let ((sv_40 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_41 (peg-ds:lit1 ctx sp_39 #\; ";" "';'")))
                                                                                                (if sp_41
                                                                                                    (let ((sv_42 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_43 (c99ds-ws ctx env sp_41)))
                                                                                                          (if sp_43
                                                                                                              (let ((sv_44 (parse-ctx-res-val ctx)))
                                                                                                                (begin
                                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1 sv_3 sv_7 sv_9 sv_11 sv_13 sv_15 sv_38 sv_40 sv_42 sv_44))
                                                                                                                    sp_43))
                                                                                                              #f)))
                                                                                                    #f)))
                                                                                          #f)))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_45
          (c99ds-decorate-rule 'static_assert_decl ctx env pos rdec_45 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: empty_external_decl [memo]
(define (c99ds-empty_external_decl ctx env pos)
  (peg-ds:rule-memo ctx 'empty_external_decl pos
    (lambda ()
      (let ((rdec_50 (let ((sp_46 (peg-ds:lit1 ctx pos #\; ";" "';'")))
      (if sp_46
          (let ((sv_47 (parse-ctx-res-val ctx)))
            (let ((sp_48 (c99ds-ws ctx env sp_46)))
                (if sp_48
                    (let ((sv_49 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_47 sv_49))
                          sp_48))
                    #f)))
          #f))))
      (if rdec_50
          (c99ds-decorate-rule 'empty_external_decl ctx env pos rdec_50 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: top_asm_decl [memo]
(define (c99ds-top_asm_decl ctx env pos)
  (peg-ds:rule-memo ctx 'top_asm_decl pos
    (lambda ()
      (let ((rdec_73 (let ((sp_51 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_51
          (let ((sv_52 (parse-ctx-res-val ctx)))
            (let ((sp_53 (let ((serr_55 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_56 (c99ds-ident_cont ctx env sp_51)))
                        (parse-ctx-suppress-err?-set! ctx serr_55)
                        (if pred_56
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_51))))))
                (if sp_53
                    (let ((sv_54 (parse-ctx-res-val ctx)))
                      (let ((sp_57 (c99ds-ws ctx env sp_53)))
                          (if sp_57
                              (let ((sv_58 (parse-ctx-res-val ctx)))
                                (let ((sp_59 (peg-ds:lit1 ctx sp_57 #\( "(" "'('")))
                                    (if sp_59
                                        (let ((sv_60 (parse-ctx-res-val ctx)))
                                          (let ((sp_61 (c99ds-ws ctx env sp_59)))
                                              (if sp_61
                                                  (let ((sv_62 (parse-ctx-res-val ctx)))
                                                    (let ((sp_63 (c99ds-asm_template ctx env sp_61)))
                                                        (if sp_63
                                                            (let ((sv_64 (parse-ctx-res-val ctx)))
                                                              (let ((sp_65 (peg-ds:lit1 ctx sp_63 #\) ")" "')'")))
                                                                  (if sp_65
                                                                      (let ((sv_66 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_67 (c99ds-ws ctx env sp_65)))
                                                                            (if sp_67
                                                                                (let ((sv_68 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_69 (peg-ds:lit1 ctx sp_67 #\; ";" "';'")))
                                                                                      (if sp_69
                                                                                          (let ((sv_70 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_71 (c99ds-ws ctx env sp_69)))
                                                                                                (if sp_71
                                                                                                    (let ((sv_72 (parse-ctx-res-val ctx)))
                                                                                                      (begin
                                                                                                          (parse-ctx-res-val-set! ctx (list sv_52 sv_54 sv_58 sv_60 sv_62 sv_64 sv_66 sv_68 sv_70 sv_72))
                                                                                                          sp_71))
                                                                                                    #f)))
                                                                                          #f)))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_73
          (c99ds-decorate-rule 'top_asm_decl ctx env pos rdec_73 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: function_definition [bare]
(define (c99ds-function_definition ctx env pos)
  (c99ds-override-function-definition ctx env pos))

;;; Rule: declaration_list [memo]
(define (c99ds-declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'declaration_list pos
    (lambda ()
      (let ((rp1_78 (c99ds-declaration ctx env pos)))
      (if rp1_78
          (let ((rv1_79 (parse-ctx-res-val ctx)))
            (if (<= rp1_78 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_79)) rp1_78)
                (let rloop_74 ((rcur_75 rp1_78) (racc_76 (list rv1_79)))
                  (let ((rnext_77 (c99ds-declaration ctx env rcur_75)))
                    (if (and rnext_77 (> rnext_77 rcur_75))
                        (rloop_74 rnext_77 (cons (parse-ctx-res-val ctx) racc_76))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_76)) rcur_75))))))
          #f)))))

;;; Rule: declaration [memo]
(define (c99ds-declaration ctx env pos)
  (peg-ds:rule-memo ctx 'declaration pos
    (lambda ()
      (or
      (c99ds-explicit_declaration ctx env pos)
      (c99ds-typedef_declaration ctx env pos)))))

;;; Rule: explicit_declaration [memo]
(define (c99ds-explicit_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'explicit_declaration pos
    (lambda ()
      (let ((rdec_89 (let ((sp_80 (c99ds-explicit_declaration_specifiers ctx env pos)))
      (if sp_80
          (let ((sv_81 (parse-ctx-res-val ctx)))
            (let ((sp_82 (let ((opt_84 (c99ds-init_declarator_list ctx env sp_80)))
                      (if opt_84
                          opt_84
                          (begin (parse-ctx-res-val-set! ctx #f) sp_80)))))
                (if sp_82
                    (let ((sv_83 (parse-ctx-res-val ctx)))
                      (let ((sp_85 (peg-ds:lit1 ctx sp_82 #\; ";" "';'")))
                          (if sp_85
                              (let ((sv_86 (parse-ctx-res-val ctx)))
                                (let ((sp_87 (c99ds-ws ctx env sp_85)))
                                    (if sp_87
                                        (let ((sv_88 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_81 sv_83 sv_86 sv_88))
                                              sp_87))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_89
          (c99ds-decorate-rule 'explicit_declaration ctx env pos rdec_89 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration [memo]
(define (c99ds-typedef_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration pos
    (lambda ()
      (let ((rdec_98 (let ((sp_90 (c99ds-typedef_declaration_specifiers ctx env pos)))
      (if sp_90
          (let ((sv_91 (parse-ctx-res-val ctx)))
            (let ((sp_92 (c99ds-typedef_init_declarator_list ctx env sp_90)))
                (if sp_92
                    (let ((sv_93 (parse-ctx-res-val ctx)))
                      (let ((sp_94 (peg-ds:lit1 ctx sp_92 #\; ";" "';'")))
                          (if sp_94
                              (let ((sv_95 (parse-ctx-res-val ctx)))
                                (let ((sp_96 (c99ds-ws ctx env sp_94)))
                                    (if sp_96
                                        (let ((sv_97 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_91 sv_93 sv_95 sv_97))
                                              sp_96))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_98
          (c99ds-decorate-rule 'typedef_declaration ctx env pos rdec_98 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: declaration_specifiers [memo]
(define (c99ds-declaration_specifiers ctx env pos)
  (peg-ds:rule-memo ctx 'declaration_specifiers pos
    (lambda ()
      (or
      (c99ds-explicit_declaration_specifiers ctx env pos)
      (c99ds-typedef_declaration_specifiers ctx env pos)))))

;;; Rule: explicit_declaration_specifiers [memo]
(define (c99ds-explicit_declaration_specifiers ctx env pos)
  (peg-ds:rule-memo ctx 'explicit_declaration_specifiers pos
    (lambda ()
      (let ((rdec_137 (let ((sp_99 (let rloop_101 ((rcur_102 pos) (racc_103 '()))
            (let ((rnext_104 (let ((sp_105 (c99ds-decl_prefix ctx env rcur_102)))
                  (if sp_105
                      (let ((sv_106 (parse-ctx-res-val ctx)))
                        (let ((sp_107 (c99ds-ws ctx env sp_105)))
                            (if sp_107
                                (let ((sv_108 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_106 sv_108))
                                      sp_107))
                                #f)))
                      #f))))
              (if (and rnext_104 (> rnext_104 rcur_102))
                  (rloop_101 rnext_104 (cons (parse-ctx-res-val ctx) racc_103))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_103)) rcur_102))))))
      (if sp_99
          (let ((sv_100 (parse-ctx-res-val ctx)))
            (let ((sp_109 (or
                      (let ((sp_111 (c99ds-builtin_type_specifier ctx env sp_99)))
                          (if sp_111
                              (let ((sv_112 (parse-ctx-res-val ctx)))
                                (let ((sp_113 (let rloop_115 ((rcur_116 sp_111) (racc_117 '()))
                                          (let ((rnext_118 (let ((sp_119 (c99ds-ws ctx env rcur_116)))
                                                (if sp_119
                                                    (let ((sv_120 (parse-ctx-res-val ctx)))
                                                      (let ((sp_121 (or
                                                                (c99ds-decl_prefix ctx env sp_119)
                                                                (c99ds-builtin_type_specifier ctx env sp_119))))
                                                          (if sp_121
                                                              (let ((sv_122 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_120 sv_122))
                                                                    sp_121))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_118 (> rnext_118 rcur_116))
                                                (rloop_115 rnext_118 (cons (parse-ctx-res-val ctx) racc_117))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_117)) rcur_116))))))
                                    (if sp_113
                                        (let ((sv_114 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_112 sv_114))
                                              sp_113))
                                        #f)))
                              #f))
                      (let ((sp_123 (or
                                (c99ds-aggregate_or_enum_specifier ctx env sp_99)
                                (c99ds-typeof_specifier ctx env sp_99)
                                (c99ds-atomic_type_specifier ctx env sp_99))))
                          (if sp_123
                              (let ((sv_124 (parse-ctx-res-val ctx)))
                                (let ((sp_125 (let rloop_127 ((rcur_128 sp_123) (racc_129 '()))
                                          (let ((rnext_130 (let ((sp_131 (c99ds-ws ctx env rcur_128)))
                                                (if sp_131
                                                    (let ((sv_132 (parse-ctx-res-val ctx)))
                                                      (let ((sp_133 (c99ds-decl_prefix ctx env sp_131)))
                                                          (if sp_133
                                                              (let ((sv_134 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_132 sv_134))
                                                                    sp_133))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_130 (> rnext_130 rcur_128))
                                                (rloop_127 rnext_130 (cons (parse-ctx-res-val ctx) racc_129))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_129)) rcur_128))))))
                                    (if sp_125
                                        (let ((sv_126 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_124 sv_126))
                                              sp_125))
                                        #f)))
                              #f)))))
                (if sp_109
                    (let ((sv_110 (parse-ctx-res-val ctx)))
                      (let ((sp_135 (c99ds-ws ctx env sp_109)))
                          (if sp_135
                              (let ((sv_136 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_100 sv_110 sv_136))
                                    sp_135))
                              #f)))
                    #f)))
          #f))))
      (if rdec_137
          (c99ds-decorate-rule 'explicit_declaration_specifiers ctx env pos rdec_137 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration_specifiers [memo]
(define (c99ds-typedef_declaration_specifiers ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration_specifiers pos
    (lambda ()
      (let ((rdec_162 (let ((sp_138 (let rloop_140 ((rcur_141 pos) (racc_142 '()))
            (let ((rnext_143 (let ((sp_144 (c99ds-decl_prefix ctx env rcur_141)))
                  (if sp_144
                      (let ((sv_145 (parse-ctx-res-val ctx)))
                        (let ((sp_146 (c99ds-ws ctx env sp_144)))
                            (if sp_146
                                (let ((sv_147 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_145 sv_147))
                                      sp_146))
                                #f)))
                      #f))))
              (if (and rnext_143 (> rnext_143 rcur_141))
                  (rloop_140 rnext_143 (cons (parse-ctx-res-val ctx) racc_142))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_142)) rcur_141))))))
      (if sp_138
          (let ((sv_139 (parse-ctx-res-val ctx)))
            (let ((sp_148 (c99ds-typedef_name ctx env sp_138)))
                (if sp_148
                    (let ((sv_149 (parse-ctx-res-val ctx)))
                      (let ((sp_150 (let rloop_152 ((rcur_153 sp_148) (racc_154 '()))
                                (let ((rnext_155 (let ((sp_156 (c99ds-ws ctx env rcur_153)))
                                      (if sp_156
                                          (let ((sv_157 (parse-ctx-res-val ctx)))
                                            (let ((sp_158 (c99ds-decl_prefix ctx env sp_156)))
                                                (if sp_158
                                                    (let ((sv_159 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_157 sv_159))
                                                          sp_158))
                                                    #f)))
                                          #f))))
                                  (if (and rnext_155 (> rnext_155 rcur_153))
                                      (rloop_152 rnext_155 (cons (parse-ctx-res-val ctx) racc_154))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_154)) rcur_153))))))
                          (if sp_150
                              (let ((sv_151 (parse-ctx-res-val ctx)))
                                (let ((sp_160 (c99ds-ws ctx env sp_150)))
                                    (if sp_160
                                        (let ((sv_161 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_139 sv_149 sv_151 sv_161))
                                              sp_160))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_162
          (c99ds-decorate-rule 'typedef_declaration_specifiers ctx env pos rdec_162 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: decl_prefix [memo]
(define (c99ds-decl_prefix ctx env pos)
  (peg-ds:rule-memo ctx 'decl_prefix pos
    (lambda ()
      (or
      (c99ds-storage_class_specifier ctx env pos)
      (c99ds-type_qualifier ctx env pos)
      (c99ds-function_specifier ctx env pos)
      (c99ds-alignment_specifier ctx env pos)
      (let ((sp_163 (peg-ds:lit ctx pos "__extension__" 13 #\_ "'__extension__'")))
          (if sp_163
              (let ((sv_164 (parse-ctx-res-val ctx)))
                (let ((sp_165 (let ((serr_167 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_168 (c99ds-ident_cont ctx env sp_163)))
                            (parse-ctx-suppress-err?-set! ctx serr_167)
                            (if pred_168
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_163))))))
                    (if sp_165
                        (let ((sv_166 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_164 sv_166))
                              sp_165))
                        #f)))
              #f))
      (c99ds-gnu_attribute ctx env pos)))))

;;; Rule: alignment_specifier [memo]
(define (c99ds-alignment_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'alignment_specifier pos
    (lambda ()
      (let ((rdec_187 (let ((sp_169 (peg-ds:lit ctx pos "_Alignas" 8 #\_ "'_Alignas'")))
      (if sp_169
          (let ((sv_170 (parse-ctx-res-val ctx)))
            (let ((sp_171 (let ((serr_173 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_174 (c99ds-ident_cont ctx env sp_169)))
                        (parse-ctx-suppress-err?-set! ctx serr_173)
                        (if pred_174
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_169))))))
                (if sp_171
                    (let ((sv_172 (parse-ctx-res-val ctx)))
                      (let ((sp_175 (c99ds-ws ctx env sp_171)))
                          (if sp_175
                              (let ((sv_176 (parse-ctx-res-val ctx)))
                                (let ((sp_177 (peg-ds:lit1 ctx sp_175 #\( "(" "'('")))
                                    (if sp_177
                                        (let ((sv_178 (parse-ctx-res-val ctx)))
                                          (let ((sp_179 (c99ds-ws ctx env sp_177)))
                                              (if sp_179
                                                  (let ((sv_180 (parse-ctx-res-val ctx)))
                                                    (let ((sp_181 (or
                                                              (c99ds-type_name ctx env sp_179)
                                                              (c99ds-constant_expr ctx env sp_179))))
                                                        (if sp_181
                                                            (let ((sv_182 (parse-ctx-res-val ctx)))
                                                              (let ((sp_183 (peg-ds:lit1 ctx sp_181 #\) ")" "')'")))
                                                                  (if sp_183
                                                                      (let ((sv_184 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_185 (c99ds-ws ctx env sp_183)))
                                                                            (if sp_185
                                                                                (let ((sv_186 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_170 sv_172 sv_176 sv_178 sv_180 sv_182 sv_184 sv_186))
                                                                                      sp_185))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_187
          (c99ds-decorate-rule 'alignment_specifier ctx env pos rdec_187 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typeof_specifier [memo]
(define (c99ds-typeof_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'typeof_specifier pos
    (lambda ()
      (let ((rdec_206 (let ((sp_188 (or
            (peg-ds:lit ctx pos "__typeof__" 10 #\_ "'__typeof__'")
            (peg-ds:lit ctx pos "__typeof" 8 #\_ "'__typeof'")
            (peg-ds:lit ctx pos "typeof" 6 #\t "'typeof'"))))
      (if sp_188
          (let ((sv_189 (parse-ctx-res-val ctx)))
            (let ((sp_190 (let ((serr_192 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_193 (c99ds-ident_cont ctx env sp_188)))
                        (parse-ctx-suppress-err?-set! ctx serr_192)
                        (if pred_193
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_188))))))
                (if sp_190
                    (let ((sv_191 (parse-ctx-res-val ctx)))
                      (let ((sp_194 (c99ds-ws ctx env sp_190)))
                          (if sp_194
                              (let ((sv_195 (parse-ctx-res-val ctx)))
                                (let ((sp_196 (peg-ds:lit1 ctx sp_194 #\( "(" "'('")))
                                    (if sp_196
                                        (let ((sv_197 (parse-ctx-res-val ctx)))
                                          (let ((sp_198 (c99ds-ws ctx env sp_196)))
                                              (if sp_198
                                                  (let ((sv_199 (parse-ctx-res-val ctx)))
                                                    (let ((sp_200 (or
                                                              (c99ds-type_name ctx env sp_198)
                                                              (c99ds-expr ctx env sp_198))))
                                                        (if sp_200
                                                            (let ((sv_201 (parse-ctx-res-val ctx)))
                                                              (let ((sp_202 (peg-ds:lit1 ctx sp_200 #\) ")" "')'")))
                                                                  (if sp_202
                                                                      (let ((sv_203 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_204 (c99ds-ws ctx env sp_202)))
                                                                            (if sp_204
                                                                                (let ((sv_205 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_189 sv_191 sv_195 sv_197 sv_199 sv_201 sv_203 sv_205))
                                                                                      sp_204))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_206
          (c99ds-decorate-rule 'typeof_specifier ctx env pos rdec_206 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: atomic_type_specifier [memo]
(define (c99ds-atomic_type_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'atomic_type_specifier pos
    (lambda ()
      (let ((rdec_225 (let ((sp_207 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
      (if sp_207
          (let ((sv_208 (parse-ctx-res-val ctx)))
            (let ((sp_209 (let ((serr_211 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_212 (c99ds-ident_cont ctx env sp_207)))
                        (parse-ctx-suppress-err?-set! ctx serr_211)
                        (if pred_212
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_207))))))
                (if sp_209
                    (let ((sv_210 (parse-ctx-res-val ctx)))
                      (let ((sp_213 (c99ds-ws ctx env sp_209)))
                          (if sp_213
                              (let ((sv_214 (parse-ctx-res-val ctx)))
                                (let ((sp_215 (peg-ds:lit1 ctx sp_213 #\( "(" "'('")))
                                    (if sp_215
                                        (let ((sv_216 (parse-ctx-res-val ctx)))
                                          (let ((sp_217 (c99ds-ws ctx env sp_215)))
                                              (if sp_217
                                                  (let ((sv_218 (parse-ctx-res-val ctx)))
                                                    (let ((sp_219 (c99ds-type_name ctx env sp_217)))
                                                        (if sp_219
                                                            (let ((sv_220 (parse-ctx-res-val ctx)))
                                                              (let ((sp_221 (peg-ds:lit1 ctx sp_219 #\) ")" "')'")))
                                                                  (if sp_221
                                                                      (let ((sv_222 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_223 (c99ds-ws ctx env sp_221)))
                                                                            (if sp_223
                                                                                (let ((sv_224 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_208 sv_210 sv_214 sv_216 sv_218 sv_220 sv_222 sv_224))
                                                                                      sp_223))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_225
          (c99ds-decorate-rule 'atomic_type_specifier ctx env pos rdec_225 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: gnu_attribute [memo]
(define (c99ds-gnu_attribute ctx env pos)
  (peg-ds:rule-memo ctx 'gnu_attribute pos
    (lambda ()
      (let ((rdec_253 (let ((sp_226 (or
            (peg-ds:lit ctx pos "__attribute__" 13 #\_ "'__attribute__'")
            (peg-ds:lit ctx pos "__attribute" 11 #\_ "'__attribute'"))))
      (if sp_226
          (let ((sv_227 (parse-ctx-res-val ctx)))
            (let ((sp_228 (let ((serr_230 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_231 (c99ds-ident_cont ctx env sp_226)))
                        (parse-ctx-suppress-err?-set! ctx serr_230)
                        (if pred_231
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_226))))))
                (if sp_228
                    (let ((sv_229 (parse-ctx-res-val ctx)))
                      (let ((sp_232 (c99ds-ws ctx env sp_228)))
                          (if sp_232
                              (let ((sv_233 (parse-ctx-res-val ctx)))
                                (let ((sp_234 (peg-ds:lit1 ctx sp_232 #\( "(" "'('")))
                                    (if sp_234
                                        (let ((sv_235 (parse-ctx-res-val ctx)))
                                          (let ((sp_236 (c99ds-ws ctx env sp_234)))
                                              (if sp_236
                                                  (let ((sv_237 (parse-ctx-res-val ctx)))
                                                    (let ((sp_238 (peg-ds:lit1 ctx sp_236 #\( "(" "'('")))
                                                        (if sp_238
                                                            (let ((sv_239 (parse-ctx-res-val ctx)))
                                                              (let ((sp_240 (c99ds-ws ctx env sp_238)))
                                                                  (if sp_240
                                                                      (let ((sv_241 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_242 (let ((opt_244 (c99ds-attr_arg_list ctx env sp_240)))
                                                                                  (if opt_244
                                                                                      opt_244
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_240)))))
                                                                            (if sp_242
                                                                                (let ((sv_243 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_245 (peg-ds:lit1 ctx sp_242 #\) ")" "')'")))
                                                                                      (if sp_245
                                                                                          (let ((sv_246 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_247 (c99ds-ws ctx env sp_245)))
                                                                                                (if sp_247
                                                                                                    (let ((sv_248 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_249 (peg-ds:lit1 ctx sp_247 #\) ")" "')'")))
                                                                                                          (if sp_249
                                                                                                              (let ((sv_250 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_251 (c99ds-ws ctx env sp_249)))
                                                                                                                    (if sp_251
                                                                                                                        (let ((sv_252 (parse-ctx-res-val ctx)))
                                                                                                                          (begin
                                                                                                                              (parse-ctx-res-val-set! ctx (list sv_227 sv_229 sv_233 sv_235 sv_237 sv_239 sv_241 sv_243 sv_246 sv_248 sv_250 sv_252))
                                                                                                                              sp_251))
                                                                                                                        #f)))
                                                                                                              #f)))
                                                                                                    #f)))
                                                                                          #f)))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_253
          (c99ds-decorate-rule 'gnu_attribute ctx env pos rdec_253 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg_list [memo]
(define (c99ds-attr_arg_list ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg_list pos
    (lambda ()
      (let ((rdec_270 (let ((sp_254 (let ((np_256 (c99ds-attr_arg ctx env pos)))
            (if np_256
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_256)
                #f))))
      (if sp_254
          (let ((sv_255 (parse-ctx-res-val ctx)))
            (let ((sp_257 (let ((np_259 (let rloop_260 ((rcur_261 sp_254) (racc_262 '()))
                            (let ((rnext_263 (let ((sp_264 (peg-ds:lit1 ctx rcur_261 #\, "," "','")))
                                  (if sp_264
                                      (let ((sv_265 (parse-ctx-res-val ctx)))
                                        (let ((sp_266 (c99ds-ws ctx env sp_264)))
                                            (if sp_266
                                                (let ((sv_267 (parse-ctx-res-val ctx)))
                                                  (let ((sp_268 (c99ds-attr_arg ctx env sp_266)))
                                                      (if sp_268
                                                          (let ((sv_269 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_265 sv_267 sv_269))
                                                                sp_268))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_263 (> rnext_263 rcur_261))
                                  (rloop_260 rnext_263 (cons (parse-ctx-res-val ctx) racc_262))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_262)) rcur_261))))))
                      (if np_259
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_259)
                          #f))))
                (if sp_257
                    (let ((sv_258 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_255 sv_258))
                          sp_257))
                    #f)))
          #f))))
      (if rdec_270
          (c99ds-decorate-rule 'attr_arg_list ctx env pos rdec_270 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg [memo]
(define (c99ds-attr_arg ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg pos
    (lambda ()
      (let ((rdec_277 (let ((rp1_275 (c99ds-attr_token ctx env pos)))
      (if rp1_275
          (let ((rv1_276 (parse-ctx-res-val ctx)))
            (if (<= rp1_275 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_276)) rp1_275)
                (let rloop_271 ((rcur_272 rp1_275) (racc_273 (list rv1_276)))
                  (let ((rnext_274 (c99ds-attr_token ctx env rcur_272)))
                    (if (and rnext_274 (> rnext_274 rcur_272))
                        (rloop_271 rnext_274 (cons (parse-ctx-res-val ctx) racc_273))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_273)) rcur_272))))))
          #f))))
      (if rdec_277
          (c99ds-decorate-rule 'attr_arg ctx env pos rdec_277 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_token [memo]
(define (c99ds-attr_token ctx env pos)
  (peg-ds:rule-memo ctx 'attr_token pos
    (lambda ()
      (or
      (let ((sp_278 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_278
              (let ((sv_279 (parse-ctx-res-val ctx)))
                (let ((sp_280 (c99ds-ws ctx env sp_278)))
                    (if sp_280
                        (let ((sv_281 (parse-ctx-res-val ctx)))
                          (let ((sp_282 (let rloop_284 ((rcur_285 sp_280) (racc_286 '()))
                                    (let ((rnext_287 (c99ds-attr_balanced ctx env rcur_285)))
                                      (if (and rnext_287 (> rnext_287 rcur_285))
                                          (rloop_284 rnext_287 (cons (parse-ctx-res-val ctx) racc_286))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_286)) rcur_285))))))
                              (if sp_282
                                  (let ((sv_283 (parse-ctx-res-val ctx)))
                                    (let ((sp_288 (peg-ds:lit1 ctx sp_282 #\) ")" "')'")))
                                        (if sp_288
                                            (let ((sv_289 (parse-ctx-res-val ctx)))
                                              (let ((sp_290 (c99ds-ws ctx env sp_288)))
                                                  (if sp_290
                                                      (let ((sv_291 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_279 sv_281 sv_283 sv_289 sv_291))
                                                            sp_290))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_292 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_292
              (let ((sv_293 (parse-ctx-res-val ctx)))
                (let ((sp_294 (c99ds-ws ctx env sp_292)))
                    (if sp_294
                        (let ((sv_295 (parse-ctx-res-val ctx)))
                          (let ((sp_296 (let rloop_298 ((rcur_299 sp_294) (racc_300 '()))
                                    (let ((rnext_301 (c99ds-attr_balanced ctx env rcur_299)))
                                      (if (and rnext_301 (> rnext_301 rcur_299))
                                          (rloop_298 rnext_301 (cons (parse-ctx-res-val ctx) racc_300))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_300)) rcur_299))))))
                              (if sp_296
                                  (let ((sv_297 (parse-ctx-res-val ctx)))
                                    (let ((sp_302 (peg-ds:lit1 ctx sp_296 #\] "]" "']'")))
                                        (if sp_302
                                            (let ((sv_303 (parse-ctx-res-val ctx)))
                                              (let ((sp_304 (c99ds-ws ctx env sp_302)))
                                                  (if sp_304
                                                      (let ((sv_305 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_293 sv_295 sv_297 sv_303 sv_305))
                                                            sp_304))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_306 (c99ds-string_literal ctx env pos)))
          (if sp_306
              (let ((sv_307 (parse-ctx-res-val ctx)))
                (let ((sp_308 (c99ds-ws ctx env sp_306)))
                    (if sp_308
                        (let ((sv_309 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_307 sv_309))
                              sp_308))
                        #f)))
              #f))
      (let ((sp_310 (c99ds-constant ctx env pos)))
          (if sp_310
              (let ((sv_311 (parse-ctx-res-val ctx)))
                (let ((sp_312 (c99ds-ws ctx env sp_310)))
                    (if sp_312
                        (let ((sv_313 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_311 sv_313))
                              sp_312))
                        #f)))
              #f))
      (let ((sp_314 (c99ds-c99_keyword ctx env pos)))
          (if sp_314
              (let ((sv_315 (parse-ctx-res-val ctx)))
                (let ((sp_316 (c99ds-ws ctx env sp_314)))
                    (if sp_316
                        (let ((sv_317 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_315 sv_317))
                              sp_316))
                        #f)))
              #f))
      (let ((sp_318 (c99ds-identifier ctx env pos)))
          (if sp_318
              (let ((sv_319 (parse-ctx-res-val ctx)))
                (let ((sp_320 (c99ds-ws ctx env sp_318)))
                    (if sp_320
                        (let ((sv_321 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_319 sv_321))
                              sp_320))
                        #f)))
              #f))
      (let ((sp_322 (let ((serr_324 (parse-ctx-suppress-err? ctx)))
                (parse-ctx-suppress-err?-set! ctx #t)
                (let ((pred_325 (or
                        (peg-ds:lit1 ctx pos #\( "(" "'('")
                        (peg-ds:lit1 ctx pos #\) ")" "')'")
                        (peg-ds:lit1 ctx pos #\[ "[" "'['")
                        (peg-ds:lit1 ctx pos #\] "]" "']'")
                        (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                        (peg-ds:lit1 ctx pos #\} "}" "'}'")
                        (peg-ds:lit1 ctx pos #\, "," "','"))))
                  (parse-ctx-suppress-err?-set! ctx serr_324)
                  (if pred_325
                      #f
                      (begin (parse-ctx-res-val-set! ctx #t) pos))))))
          (if sp_322
              (let ((sv_323 (parse-ctx-res-val ctx)))
                (let ((sp_326 (c99ds-c99_punctuator ctx env sp_322)))
                    (if sp_326
                        (let ((sv_327 (parse-ctx-res-val ctx)))
                          (let ((sp_328 (c99ds-ws ctx env sp_326)))
                              (if sp_328
                                  (let ((sv_329 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_323 sv_327 sv_329))
                                        sp_328))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: attr_balanced [memo]
(define (c99ds-attr_balanced ctx env pos)
  (peg-ds:rule-memo ctx 'attr_balanced pos
    (lambda ()
      (or
      (let ((sp_330 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_330
              (let ((sv_331 (parse-ctx-res-val ctx)))
                (let ((sp_332 (c99ds-ws ctx env sp_330)))
                    (if sp_332
                        (let ((sv_333 (parse-ctx-res-val ctx)))
                          (let ((sp_334 (let rloop_336 ((rcur_337 sp_332) (racc_338 '()))
                                    (let ((rnext_339 (c99ds-attr_balanced ctx env rcur_337)))
                                      (if (and rnext_339 (> rnext_339 rcur_337))
                                          (rloop_336 rnext_339 (cons (parse-ctx-res-val ctx) racc_338))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_338)) rcur_337))))))
                              (if sp_334
                                  (let ((sv_335 (parse-ctx-res-val ctx)))
                                    (let ((sp_340 (peg-ds:lit1 ctx sp_334 #\) ")" "')'")))
                                        (if sp_340
                                            (let ((sv_341 (parse-ctx-res-val ctx)))
                                              (let ((sp_342 (c99ds-ws ctx env sp_340)))
                                                  (if sp_342
                                                      (let ((sv_343 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_331 sv_333 sv_335 sv_341 sv_343))
                                                            sp_342))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_344 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_344
              (let ((sv_345 (parse-ctx-res-val ctx)))
                (let ((sp_346 (c99ds-ws ctx env sp_344)))
                    (if sp_346
                        (let ((sv_347 (parse-ctx-res-val ctx)))
                          (let ((sp_348 (let rloop_350 ((rcur_351 sp_346) (racc_352 '()))
                                    (let ((rnext_353 (c99ds-attr_balanced ctx env rcur_351)))
                                      (if (and rnext_353 (> rnext_353 rcur_351))
                                          (rloop_350 rnext_353 (cons (parse-ctx-res-val ctx) racc_352))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_352)) rcur_351))))))
                              (if sp_348
                                  (let ((sv_349 (parse-ctx-res-val ctx)))
                                    (let ((sp_354 (peg-ds:lit1 ctx sp_348 #\] "]" "']'")))
                                        (if sp_354
                                            (let ((sv_355 (parse-ctx-res-val ctx)))
                                              (let ((sp_356 (c99ds-ws ctx env sp_354)))
                                                  (if sp_356
                                                      (let ((sv_357 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_345 sv_347 sv_349 sv_355 sv_357))
                                                            sp_356))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_358 (c99ds-string_literal ctx env pos)))
          (if sp_358
              (let ((sv_359 (parse-ctx-res-val ctx)))
                (let ((sp_360 (c99ds-ws ctx env sp_358)))
                    (if sp_360
                        (let ((sv_361 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_359 sv_361))
                              sp_360))
                        #f)))
              #f))
      (let ((sp_362 (c99ds-constant ctx env pos)))
          (if sp_362
              (let ((sv_363 (parse-ctx-res-val ctx)))
                (let ((sp_364 (c99ds-ws ctx env sp_362)))
                    (if sp_364
                        (let ((sv_365 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_363 sv_365))
                              sp_364))
                        #f)))
              #f))
      (let ((sp_366 (c99ds-c99_keyword ctx env pos)))
          (if sp_366
              (let ((sv_367 (parse-ctx-res-val ctx)))
                (let ((sp_368 (c99ds-ws ctx env sp_366)))
                    (if sp_368
                        (let ((sv_369 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_367 sv_369))
                              sp_368))
                        #f)))
              #f))
      (let ((sp_370 (c99ds-identifier ctx env pos)))
          (if sp_370
              (let ((sv_371 (parse-ctx-res-val ctx)))
                (let ((sp_372 (c99ds-ws ctx env sp_370)))
                    (if sp_372
                        (let ((sv_373 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_371 sv_373))
                              sp_372))
                        #f)))
              #f))
      (let ((sp_374 (peg-ds:lit1 ctx pos #\, "," "','")))
          (if sp_374
              (let ((sv_375 (parse-ctx-res-val ctx)))
                (let ((sp_376 (c99ds-ws ctx env sp_374)))
                    (if sp_376
                        (let ((sv_377 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_375 sv_377))
                              sp_376))
                        #f)))
              #f))
      (let ((sp_378 (let ((serr_380 (parse-ctx-suppress-err? ctx)))
                (parse-ctx-suppress-err?-set! ctx #t)
                (let ((pred_381 (or
                        (peg-ds:lit1 ctx pos #\( "(" "'('")
                        (peg-ds:lit1 ctx pos #\) ")" "')'")
                        (peg-ds:lit1 ctx pos #\[ "[" "'['")
                        (peg-ds:lit1 ctx pos #\] "]" "']'")
                        (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                        (peg-ds:lit1 ctx pos #\} "}" "'}'")
                        (peg-ds:lit1 ctx pos #\, "," "','"))))
                  (parse-ctx-suppress-err?-set! ctx serr_380)
                  (if pred_381
                      #f
                      (begin (parse-ctx-res-val-set! ctx #t) pos))))))
          (if sp_378
              (let ((sv_379 (parse-ctx-res-val ctx)))
                (let ((sp_382 (c99ds-c99_punctuator ctx env sp_378)))
                    (if sp_382
                        (let ((sv_383 (parse-ctx-res-val ctx)))
                          (let ((sp_384 (c99ds-ws ctx env sp_382)))
                              (if sp_384
                                  (let ((sv_385 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_379 sv_383 sv_385))
                                        sp_384))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: decl_asm_label [bare]
(define (c99ds-decl_asm_label ctx env pos)
  (let ((rdec_404 (let ((sp_386 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_386
          (let ((sv_387 (parse-ctx-res-val ctx)))
            (let ((sp_388 (let ((serr_390 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_391 (c99ds-ident_cont ctx env sp_386)))
                        (parse-ctx-suppress-err?-set! ctx serr_390)
                        (if pred_391
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_386))))))
                (if sp_388
                    (let ((sv_389 (parse-ctx-res-val ctx)))
                      (let ((sp_392 (c99ds-ws ctx env sp_388)))
                          (if sp_392
                              (let ((sv_393 (parse-ctx-res-val ctx)))
                                (let ((sp_394 (peg-ds:lit1 ctx sp_392 #\( "(" "'('")))
                                    (if sp_394
                                        (let ((sv_395 (parse-ctx-res-val ctx)))
                                          (let ((sp_396 (c99ds-ws ctx env sp_394)))
                                              (if sp_396
                                                  (let ((sv_397 (parse-ctx-res-val ctx)))
                                                    (let ((sp_398 (c99ds-asm_template ctx env sp_396)))
                                                        (if sp_398
                                                            (let ((sv_399 (parse-ctx-res-val ctx)))
                                                              (let ((sp_400 (peg-ds:lit1 ctx sp_398 #\) ")" "')'")))
                                                                  (if sp_400
                                                                      (let ((sv_401 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_402 (c99ds-ws ctx env sp_400)))
                                                                            (if sp_402
                                                                                (let ((sv_403 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_387 sv_389 sv_393 sv_395 sv_397 sv_399 sv_401 sv_403))
                                                                                      sp_402))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_404
          (c99ds-decorate-rule 'decl_asm_label ctx env pos rdec_404 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: init_declarator_list [memo]
(define (c99ds-init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator_list pos
    (lambda ()
      (let ((rdec_421 (let ((sp_405 (let ((np_407 (c99ds-init_declarator ctx env pos)))
            (if np_407
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_407)
                #f))))
      (if sp_405
          (let ((sv_406 (parse-ctx-res-val ctx)))
            (let ((sp_408 (let ((np_410 (let rloop_411 ((rcur_412 sp_405) (racc_413 '()))
                            (let ((rnext_414 (let ((sp_415 (peg-ds:lit1 ctx rcur_412 #\, "," "','")))
                                  (if sp_415
                                      (let ((sv_416 (parse-ctx-res-val ctx)))
                                        (let ((sp_417 (c99ds-ws ctx env sp_415)))
                                            (if sp_417
                                                (let ((sv_418 (parse-ctx-res-val ctx)))
                                                  (let ((sp_419 (c99ds-init_declarator ctx env sp_417)))
                                                      (if sp_419
                                                          (let ((sv_420 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_416 sv_418 sv_420))
                                                                sp_419))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_414 (> rnext_414 rcur_412))
                                  (rloop_411 rnext_414 (cons (parse-ctx-res-val ctx) racc_413))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_413)) rcur_412))))))
                      (if np_410
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_410)
                          #f))))
                (if sp_408
                    (let ((sv_409 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_406 sv_409))
                          sp_408))
                    #f)))
          #f))))
      (if rdec_421
          (c99ds-decorate-rule 'init_declarator_list ctx env pos rdec_421 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator_list [memo]
(define (c99ds-typedef_init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_init_declarator_list pos
    (lambda ()
      (let ((rdec_438 (let ((sp_422 (let ((np_424 (c99ds-typedef_init_declarator ctx env pos)))
            (if np_424
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_424)
                #f))))
      (if sp_422
          (let ((sv_423 (parse-ctx-res-val ctx)))
            (let ((sp_425 (let ((np_427 (let rloop_428 ((rcur_429 sp_422) (racc_430 '()))
                            (let ((rnext_431 (let ((sp_432 (peg-ds:lit1 ctx rcur_429 #\, "," "','")))
                                  (if sp_432
                                      (let ((sv_433 (parse-ctx-res-val ctx)))
                                        (let ((sp_434 (c99ds-ws ctx env sp_432)))
                                            (if sp_434
                                                (let ((sv_435 (parse-ctx-res-val ctx)))
                                                  (let ((sp_436 (c99ds-init_declarator ctx env sp_434)))
                                                      (if sp_436
                                                          (let ((sv_437 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_433 sv_435 sv_437))
                                                                sp_436))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_431 (> rnext_431 rcur_429))
                                  (rloop_428 rnext_431 (cons (parse-ctx-res-val ctx) racc_430))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_430)) rcur_429))))))
                      (if np_427
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_427)
                          #f))))
                (if sp_425
                    (let ((sv_426 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_423 sv_426))
                          sp_425))
                    #f)))
          #f))))
      (if rdec_438
          (c99ds-decorate-rule 'typedef_init_declarator_list ctx env pos rdec_438 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: init_declarator [memo]
(define (c99ds-init_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator pos
    (lambda ()
      (let ((rdec_459 (let ((sp_439 (c99ds-declarator ctx env pos)))
      (if sp_439
          (let ((sv_440 (parse-ctx-res-val ctx)))
            (let ((sp_441 (let ((opt_443 (c99ds-decl_asm_label ctx env sp_439)))
                      (if opt_443
                          opt_443
                          (begin (parse-ctx-res-val-set! ctx #f) sp_439)))))
                (if sp_441
                    (let ((sv_442 (parse-ctx-res-val ctx)))
                      (let ((sp_444 (let rloop_446 ((rcur_447 sp_441) (racc_448 '()))
                                (let ((rnext_449 (c99ds-gnu_attribute ctx env rcur_447)))
                                  (if (and rnext_449 (> rnext_449 rcur_447))
                                      (rloop_446 rnext_449 (cons (parse-ctx-res-val ctx) racc_448))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_448)) rcur_447))))))
                          (if sp_444
                              (let ((sv_445 (parse-ctx-res-val ctx)))
                                (let ((sp_450 (let ((opt_452 (let ((sp_453 (peg-ds:lit1 ctx sp_444 #\= "=" "'='")))
                                                (if sp_453
                                                    (let ((sv_454 (parse-ctx-res-val ctx)))
                                                      (let ((sp_455 (c99ds-ws ctx env sp_453)))
                                                          (if sp_455
                                                              (let ((sv_456 (parse-ctx-res-val ctx)))
                                                                (let ((sp_457 (c99ds-initializer ctx env sp_455)))
                                                                    (if sp_457
                                                                        (let ((sv_458 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_454 sv_456 sv_458))
                                                                              sp_457))
                                                                        #f)))
                                                              #f)))
                                                    #f))))
                                          (if opt_452
                                              opt_452
                                              (begin (parse-ctx-res-val-set! ctx #f) sp_444)))))
                                    (if sp_450
                                        (let ((sv_451 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_440 sv_442 sv_445 sv_451))
                                              sp_450))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_459
          (c99ds-decorate-rule 'init_declarator ctx env pos rdec_459 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator [bare]
(define (c99ds-typedef_init_declarator ctx env pos)
  (c99ds-override-typedef-init-declarator ctx env pos))

;;; Rule: storage_class_specifier [bare]
(define (c99ds-storage_class_specifier ctx env pos)
  (let ((rdec_466 (let ((sp_460 (or
            (peg-ds:lit ctx pos "typedef" 7 #\t "'typedef'")
            (peg-ds:lit ctx pos "extern" 6 #\e "'extern'")
            (peg-ds:lit ctx pos "static" 6 #\s "'static'")
            (peg-ds:lit ctx pos "_Thread_local" 13 #\_ "'_Thread_local'")
            (peg-ds:lit ctx pos "__thread" 8 #\_ "'__thread'")
            (peg-ds:lit ctx pos "auto" 4 #\a "'auto'")
            (peg-ds:lit ctx pos "register" 8 #\r "'register'"))))
      (if sp_460
          (let ((sv_461 (parse-ctx-res-val ctx)))
            (let ((sp_462 (let ((serr_464 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_465 (c99ds-ident_cont ctx env sp_460)))
                        (parse-ctx-suppress-err?-set! ctx serr_464)
                        (if pred_465
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_460))))))
                (if sp_462
                    (let ((sv_463 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_461 sv_463))
                          sp_462))
                    #f)))
          #f))))
      (if rdec_466
          (c99ds-decorate-rule 'storage_class_specifier ctx env pos rdec_466 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: builtin_type_specifier [bare]
(define (c99ds-builtin_type_specifier ctx env pos)
  (let ((rdec_473 (let ((sp_467 (or
            (peg-ds:lit ctx pos "void" 4 #\v "'void'")
            (peg-ds:lit ctx pos "char" 4 #\c "'char'")
            (peg-ds:lit ctx pos "short" 5 #\s "'short'")
            (peg-ds:lit ctx pos "int" 3 #\i "'int'")
            (peg-ds:lit ctx pos "long" 4 #\l "'long'")
            (peg-ds:lit ctx pos "float" 5 #\f "'float'")
            (peg-ds:lit ctx pos "double" 6 #\d "'double'")
            (peg-ds:lit ctx pos "__signed__" 10 #\_ "'__signed__'")
            (peg-ds:lit ctx pos "__signed" 8 #\_ "'__signed'")
            (peg-ds:lit ctx pos "signed" 6 #\s "'signed'")
            (peg-ds:lit ctx pos "unsigned" 8 #\u "'unsigned'")
            (peg-ds:lit ctx pos "_Bool" 5 #\_ "'_Bool'")
            (peg-ds:lit ctx pos "_Complex" 8 #\_ "'_Complex'")
            (peg-ds:lit ctx pos "_Imaginary" 10 #\_ "'_Imaginary'"))))
      (if sp_467
          (let ((sv_468 (parse-ctx-res-val ctx)))
            (let ((sp_469 (let ((serr_471 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_472 (c99ds-ident_cont ctx env sp_467)))
                        (parse-ctx-suppress-err?-set! ctx serr_471)
                        (if pred_472
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_467))))))
                (if sp_469
                    (let ((sv_470 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_468 sv_470))
                          sp_469))
                    #f)))
          #f))))
      (if rdec_473
          (c99ds-decorate-rule 'builtin_type_specifier ctx env pos rdec_473 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: type_qualifier [bare]
(define (c99ds-type_qualifier ctx env pos)
  (let ((rdec_494 (or
      (let ((sp_474 (or
                (peg-ds:lit ctx pos "__const__" 9 #\_ "'__const__'")
                (peg-ds:lit ctx pos "__const" 7 #\_ "'__const'")
                (peg-ds:lit ctx pos "const" 5 #\c "'const'")
                (peg-ds:lit ctx pos "__restrict__" 12 #\_ "'__restrict__'")
                (peg-ds:lit ctx pos "__restrict" 10 #\_ "'__restrict'")
                (peg-ds:lit ctx pos "restrict" 8 #\r "'restrict'")
                (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
                (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
                (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'"))))
          (if sp_474
              (let ((sv_475 (parse-ctx-res-val ctx)))
                (let ((sp_476 (let ((serr_478 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_479 (c99ds-ident_cont ctx env sp_474)))
                            (parse-ctx-suppress-err?-set! ctx serr_478)
                            (if pred_479
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_474))))))
                    (if sp_476
                        (let ((sv_477 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_475 sv_477))
                              sp_476))
                        #f)))
              #f))
      (let ((sp_480 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
          (if sp_480
              (let ((sv_481 (parse-ctx-res-val ctx)))
                (let ((sp_482 (let ((serr_484 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_485 (c99ds-ident_cont ctx env sp_480)))
                            (parse-ctx-suppress-err?-set! ctx serr_484)
                            (if pred_485
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_480))))))
                    (if sp_482
                        (let ((sv_483 (parse-ctx-res-val ctx)))
                          (let ((sp_486 (let ((serr_488 (parse-ctx-suppress-err? ctx)))
                                    (parse-ctx-suppress-err?-set! ctx #t)
                                    (let ((pred_489 (let ((sp_490 (c99ds-ws ctx env sp_482)))
                                            (if sp_490
                                                (let ((sv_491 (parse-ctx-res-val ctx)))
                                                  (let ((sp_492 (peg-ds:lit1 ctx sp_490 #\( "(" "'('")))
                                                      (if sp_492
                                                          (let ((sv_493 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_491 sv_493))
                                                                sp_492))
                                                          #f)))
                                                #f))))
                                      (parse-ctx-suppress-err?-set! ctx serr_488)
                                      (if pred_489
                                          #f
                                          (begin (parse-ctx-res-val-set! ctx #t) sp_482))))))
                              (if sp_486
                                  (let ((sv_487 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_481 sv_483 sv_487))
                                        sp_486))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_494
          (c99ds-decorate-rule 'type_qualifier ctx env pos rdec_494 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: function_specifier [bare]
(define (c99ds-function_specifier ctx env pos)
  (let ((rdec_501 (let ((sp_495 (or
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'")
            (peg-ds:lit ctx pos "_Noreturn" 9 #\_ "'_Noreturn'"))))
      (if sp_495
          (let ((sv_496 (parse-ctx-res-val ctx)))
            (let ((sp_497 (let ((serr_499 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_500 (c99ds-ident_cont ctx env sp_495)))
                        (parse-ctx-suppress-err?-set! ctx serr_499)
                        (if pred_500
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_495))))))
                (if sp_497
                    (let ((sv_498 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_496 sv_498))
                          sp_497))
                    #f)))
          #f))))
      (if rdec_501
          (c99ds-decorate-rule 'function_specifier ctx env pos rdec_501 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: aggregate_or_enum_specifier [memo]
(define (c99ds-aggregate_or_enum_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'aggregate_or_enum_specifier pos
    (lambda ()
      (or
      (c99ds-struct_or_union_specifier ctx env pos)
      (c99ds-enum_specifier ctx env pos)))))

;;; Rule: struct_or_union_specifier [memo]
(define (c99ds-struct_or_union_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'struct_or_union_specifier pos
    (lambda ()
      (let ((rdec_550 (or
      (let ((sp_502 (c99ds-struct_or_union ctx env pos)))
          (if sp_502
              (let ((sv_503 (parse-ctx-res-val ctx)))
                (let ((sp_504 (c99ds-ws ctx env sp_502)))
                    (if sp_504
                        (let ((sv_505 (parse-ctx-res-val ctx)))
                          (let ((sp_506 (let rloop_508 ((rcur_509 sp_504) (racc_510 '()))
                                    (let ((rnext_511 (c99ds-gnu_attribute ctx env rcur_509)))
                                      (if (and rnext_511 (> rnext_511 rcur_509))
                                          (rloop_508 rnext_511 (cons (parse-ctx-res-val ctx) racc_510))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_510)) rcur_509))))))
                              (if sp_506
                                  (let ((sv_507 (parse-ctx-res-val ctx)))
                                    (let ((sp_512 (let ((opt_514 (c99ds-identifier ctx env sp_506)))
                                              (if opt_514
                                                  opt_514
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_506)))))
                                        (if sp_512
                                            (let ((sv_513 (parse-ctx-res-val ctx)))
                                              (let ((sp_515 (c99ds-ws ctx env sp_512)))
                                                  (if sp_515
                                                      (let ((sv_516 (parse-ctx-res-val ctx)))
                                                        (let ((sp_517 (peg-ds:lit1 ctx sp_515 #\{ "{" "'{'")))
                                                            (if sp_517
                                                                (let ((sv_518 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_519 (c99ds-ws ctx env sp_517)))
                                                                      (if sp_519
                                                                          (let ((sv_520 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_521 (let ((opt_523 (c99ds-struct_declaration_list ctx env sp_519)))
                                                                                      (if opt_523
                                                                                          opt_523
                                                                                          (begin (parse-ctx-res-val-set! ctx #f) sp_519)))))
                                                                                (if sp_521
                                                                                    (let ((sv_522 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_524 (c99ds-ws ctx env sp_521)))
                                                                                          (if sp_524
                                                                                              (let ((sv_525 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_526 (peg-ds:lit1 ctx sp_524 #\} "}" "'}'")))
                                                                                                    (if sp_526
                                                                                                        (let ((sv_527 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_528 (c99ds-ws ctx env sp_526)))
                                                                                                              (if sp_528
                                                                                                                  (let ((sv_529 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_530 (let rloop_532 ((rcur_533 sp_528) (racc_534 '()))
                                                                                                                              (let ((rnext_535 (c99ds-gnu_attribute ctx env rcur_533)))
                                                                                                                                (if (and rnext_535 (> rnext_535 rcur_533))
                                                                                                                                    (rloop_532 rnext_535 (cons (parse-ctx-res-val ctx) racc_534))
                                                                                                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_534)) rcur_533))))))
                                                                                                                        (if sp_530
                                                                                                                            (let ((sv_531 (parse-ctx-res-val ctx)))
                                                                                                                              (begin
                                                                                                                                  (parse-ctx-res-val-set! ctx (list sv_503 sv_505 sv_507 sv_513 sv_516 sv_518 sv_520 sv_522 sv_525 sv_527 sv_529 sv_531))
                                                                                                                                  sp_530))
                                                                                                                            #f)))
                                                                                                                  #f)))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_536 (c99ds-struct_or_union ctx env pos)))
          (if sp_536
              (let ((sv_537 (parse-ctx-res-val ctx)))
                (let ((sp_538 (c99ds-ws ctx env sp_536)))
                    (if sp_538
                        (let ((sv_539 (parse-ctx-res-val ctx)))
                          (let ((sp_540 (let rloop_542 ((rcur_543 sp_538) (racc_544 '()))
                                    (let ((rnext_545 (c99ds-gnu_attribute ctx env rcur_543)))
                                      (if (and rnext_545 (> rnext_545 rcur_543))
                                          (rloop_542 rnext_545 (cons (parse-ctx-res-val ctx) racc_544))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_544)) rcur_543))))))
                              (if sp_540
                                  (let ((sv_541 (parse-ctx-res-val ctx)))
                                    (let ((sp_546 (c99ds-identifier ctx env sp_540)))
                                        (if sp_546
                                            (let ((sv_547 (parse-ctx-res-val ctx)))
                                              (let ((sp_548 (c99ds-ws ctx env sp_546)))
                                                  (if sp_548
                                                      (let ((sv_549 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_537 sv_539 sv_541 sv_547 sv_549))
                                                            sp_548))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_550
          (c99ds-decorate-rule 'struct_or_union_specifier ctx env pos rdec_550 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_or_union [bare]
(define (c99ds-struct_or_union ctx env pos)
  (let ((rdec_557 (let ((sp_551 (or
            (peg-ds:lit ctx pos "struct" 6 #\s "'struct'")
            (peg-ds:lit ctx pos "union" 5 #\u "'union'"))))
      (if sp_551
          (let ((sv_552 (parse-ctx-res-val ctx)))
            (let ((sp_553 (let ((serr_555 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_556 (c99ds-ident_cont ctx env sp_551)))
                        (parse-ctx-suppress-err?-set! ctx serr_555)
                        (if pred_556
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_551))))))
                (if sp_553
                    (let ((sv_554 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_552 sv_554))
                          sp_553))
                    #f)))
          #f))))
      (if rdec_557
          (c99ds-decorate-rule 'struct_or_union ctx env pos rdec_557 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: struct_declaration_list [memo]
(define (c99ds-struct_declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration_list pos
    (lambda ()
      (let ((rp1_562 (c99ds-struct_declaration ctx env pos)))
      (if rp1_562
          (let ((rv1_563 (parse-ctx-res-val ctx)))
            (if (<= rp1_562 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_563)) rp1_562)
                (let rloop_558 ((rcur_559 rp1_562) (racc_560 (list rv1_563)))
                  (let ((rnext_561 (c99ds-struct_declaration ctx env rcur_559)))
                    (if (and rnext_561 (> rnext_561 rcur_559))
                        (rloop_558 rnext_561 (cons (parse-ctx-res-val ctx) racc_560))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_560)) rcur_559))))))
          #f)))))

;;; Rule: struct_declaration [memo]
(define (c99ds-struct_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration pos
    (lambda ()
      (let ((rdec_573 (or
      (c99ds-static_assert_decl ctx env pos)
      (let ((sp_564 (c99ds-specifier_qualifier_list ctx env pos)))
          (if sp_564
              (let ((sv_565 (parse-ctx-res-val ctx)))
                (let ((sp_566 (let ((opt_568 (c99ds-struct_declarator_list ctx env sp_564)))
                          (if opt_568
                              opt_568
                              (begin (parse-ctx-res-val-set! ctx #f) sp_564)))))
                    (if sp_566
                        (let ((sv_567 (parse-ctx-res-val ctx)))
                          (let ((sp_569 (peg-ds:lit1 ctx sp_566 #\; ";" "';'")))
                              (if sp_569
                                  (let ((sv_570 (parse-ctx-res-val ctx)))
                                    (let ((sp_571 (c99ds-ws ctx env sp_569)))
                                        (if sp_571
                                            (let ((sv_572 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_565 sv_567 sv_570 sv_572))
                                                  sp_571))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_573
          (c99ds-decorate-rule 'struct_declaration ctx env pos rdec_573 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: specifier_qualifier_list [memo]
(define (c99ds-specifier_qualifier_list ctx env pos)
  (peg-ds:rule-memo ctx 'specifier_qualifier_list pos
    (lambda ()
      (let ((rdec_638 (or
      (let ((sp_574 (let rloop_576 ((rcur_577 pos) (racc_578 '()))
                (let ((rnext_579 (or
                      (let ((sp_580 (c99ds-type_qualifier ctx env rcur_577)))
                          (if sp_580
                              (let ((sv_581 (parse-ctx-res-val ctx)))
                                (let ((sp_582 (c99ds-ws ctx env sp_580)))
                                    (if sp_582
                                        (let ((sv_583 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_581 sv_583))
                                              sp_582))
                                        #f)))
                              #f))
                      (c99ds-gnu_attribute ctx env rcur_577)
                      (c99ds-alignment_specifier ctx env rcur_577))))
                  (if (and rnext_579 (> rnext_579 rcur_577))
                      (rloop_576 rnext_579 (cons (parse-ctx-res-val ctx) racc_578))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_578)) rcur_577))))))
          (if sp_574
              (let ((sv_575 (parse-ctx-res-val ctx)))
                (let ((sp_584 (or
                          (let ((sp_586 (c99ds-builtin_type_specifier ctx env sp_574)))
                              (if sp_586
                                  (let ((sv_587 (parse-ctx-res-val ctx)))
                                    (let ((sp_588 (let rloop_590 ((rcur_591 sp_586) (racc_592 '()))
                                              (let ((rnext_593 (let ((sp_594 (c99ds-ws ctx env rcur_591)))
                                                    (if sp_594
                                                        (let ((sv_595 (parse-ctx-res-val ctx)))
                                                          (let ((sp_596 (or
                                                                    (c99ds-type_qualifier ctx env sp_594)
                                                                    (c99ds-builtin_type_specifier ctx env sp_594)
                                                                    (c99ds-gnu_attribute ctx env sp_594)
                                                                    (c99ds-alignment_specifier ctx env sp_594))))
                                                              (if sp_596
                                                                  (let ((sv_597 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_595 sv_597))
                                                                        sp_596))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_593 (> rnext_593 rcur_591))
                                                    (rloop_590 rnext_593 (cons (parse-ctx-res-val ctx) racc_592))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_592)) rcur_591))))))
                                        (if sp_588
                                            (let ((sv_589 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_587 sv_589))
                                                  sp_588))
                                            #f)))
                                  #f))
                          (let ((sp_598 (or
                                    (c99ds-aggregate_or_enum_specifier ctx env sp_574)
                                    (c99ds-typeof_specifier ctx env sp_574)
                                    (c99ds-atomic_type_specifier ctx env sp_574))))
                              (if sp_598
                                  (let ((sv_599 (parse-ctx-res-val ctx)))
                                    (let ((sp_600 (let rloop_602 ((rcur_603 sp_598) (racc_604 '()))
                                              (let ((rnext_605 (let ((sp_606 (c99ds-ws ctx env rcur_603)))
                                                    (if sp_606
                                                        (let ((sv_607 (parse-ctx-res-val ctx)))
                                                          (let ((sp_608 (or
                                                                    (c99ds-type_qualifier ctx env sp_606)
                                                                    (c99ds-gnu_attribute ctx env sp_606)
                                                                    (c99ds-alignment_specifier ctx env sp_606))))
                                                              (if sp_608
                                                                  (let ((sv_609 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_607 sv_609))
                                                                        sp_608))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_605 (> rnext_605 rcur_603))
                                                    (rloop_602 rnext_605 (cons (parse-ctx-res-val ctx) racc_604))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_604)) rcur_603))))))
                                        (if sp_600
                                            (let ((sv_601 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_599 sv_601))
                                                  sp_600))
                                            #f)))
                                  #f))
                          (let ((sp_610 (c99ds-typedef_name ctx env sp_574)))
                              (if sp_610
                                  (let ((sv_611 (parse-ctx-res-val ctx)))
                                    (let ((sp_612 (let rloop_614 ((rcur_615 sp_610) (racc_616 '()))
                                              (let ((rnext_617 (let ((sp_618 (c99ds-ws ctx env rcur_615)))
                                                    (if sp_618
                                                        (let ((sv_619 (parse-ctx-res-val ctx)))
                                                          (let ((sp_620 (or
                                                                    (c99ds-type_qualifier ctx env sp_618)
                                                                    (c99ds-gnu_attribute ctx env sp_618)
                                                                    (c99ds-alignment_specifier ctx env sp_618))))
                                                              (if sp_620
                                                                  (let ((sv_621 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_619 sv_621))
                                                                        sp_620))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_617 (> rnext_617 rcur_615))
                                                    (rloop_614 rnext_617 (cons (parse-ctx-res-val ctx) racc_616))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_616)) rcur_615))))))
                                        (if sp_612
                                            (let ((sv_613 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_611 sv_613))
                                                  sp_612))
                                            #f)))
                                  #f)))))
                    (if sp_584
                        (let ((sv_585 (parse-ctx-res-val ctx)))
                          (let ((sp_622 (c99ds-ws ctx env sp_584)))
                              (if sp_622
                                  (let ((sv_623 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_575 sv_585 sv_623))
                                        sp_622))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_624 (or
                (c99ds-type_qualifier ctx env pos)
                (c99ds-gnu_attribute ctx env pos)
                (c99ds-alignment_specifier ctx env pos))))
          (if sp_624
              (let ((sv_625 (parse-ctx-res-val ctx)))
                (let ((sp_626 (let rloop_628 ((rcur_629 sp_624) (racc_630 '()))
                          (let ((rnext_631 (let ((sp_632 (c99ds-ws ctx env rcur_629)))
                                (if sp_632
                                    (let ((sv_633 (parse-ctx-res-val ctx)))
                                      (let ((sp_634 (or
                                                (c99ds-type_qualifier ctx env sp_632)
                                                (c99ds-gnu_attribute ctx env sp_632)
                                                (c99ds-alignment_specifier ctx env sp_632))))
                                          (if sp_634
                                              (let ((sv_635 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_633 sv_635))
                                                    sp_634))
                                              #f)))
                                    #f))))
                            (if (and rnext_631 (> rnext_631 rcur_629))
                                (rloop_628 rnext_631 (cons (parse-ctx-res-val ctx) racc_630))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_630)) rcur_629))))))
                    (if sp_626
                        (let ((sv_627 (parse-ctx-res-val ctx)))
                          (let ((sp_636 (c99ds-ws ctx env sp_626)))
                              (if sp_636
                                  (let ((sv_637 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_625 sv_627 sv_637))
                                        sp_636))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_638
          (c99ds-decorate-rule 'specifier_qualifier_list ctx env pos rdec_638 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator_list [memo]
(define (c99ds-struct_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator_list pos
    (lambda ()
      (let ((rdec_655 (let ((sp_639 (let ((np_641 (c99ds-struct_declarator ctx env pos)))
            (if np_641
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_641)
                #f))))
      (if sp_639
          (let ((sv_640 (parse-ctx-res-val ctx)))
            (let ((sp_642 (let ((np_644 (let rloop_645 ((rcur_646 sp_639) (racc_647 '()))
                            (let ((rnext_648 (let ((sp_649 (peg-ds:lit1 ctx rcur_646 #\, "," "','")))
                                  (if sp_649
                                      (let ((sv_650 (parse-ctx-res-val ctx)))
                                        (let ((sp_651 (c99ds-ws ctx env sp_649)))
                                            (if sp_651
                                                (let ((sv_652 (parse-ctx-res-val ctx)))
                                                  (let ((sp_653 (c99ds-struct_declarator ctx env sp_651)))
                                                      (if sp_653
                                                          (let ((sv_654 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_650 sv_652 sv_654))
                                                                sp_653))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_648 (> rnext_648 rcur_646))
                                  (rloop_645 rnext_648 (cons (parse-ctx-res-val ctx) racc_647))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_647)) rcur_646))))))
                      (if np_644
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_644)
                          #f))))
                (if sp_642
                    (let ((sv_643 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_640 sv_643))
                          sp_642))
                    #f)))
          #f))))
      (if rdec_655
          (c99ds-decorate-rule 'struct_declarator_list ctx env pos rdec_655 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator [memo]
(define (c99ds-struct_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator pos
    (lambda ()
      (let ((rdec_679 (or
      (let ((sp_656 (let ((opt_658 (c99ds-declarator ctx env pos)))
                (if opt_658
                    opt_658
                    (begin (parse-ctx-res-val-set! ctx #f) pos)))))
          (if sp_656
              (let ((sv_657 (parse-ctx-res-val ctx)))
                (let ((sp_659 (peg-ds:lit1 ctx sp_656 #\: ":" "':'")))
                    (if sp_659
                        (let ((sv_660 (parse-ctx-res-val ctx)))
                          (let ((sp_661 (c99ds-ws ctx env sp_659)))
                              (if sp_661
                                  (let ((sv_662 (parse-ctx-res-val ctx)))
                                    (let ((sp_663 (c99ds-constant_expr ctx env sp_661)))
                                        (if sp_663
                                            (let ((sv_664 (parse-ctx-res-val ctx)))
                                              (let ((sp_665 (let rloop_667 ((rcur_668 sp_663) (racc_669 '()))
                                                        (let ((rnext_670 (c99ds-gnu_attribute ctx env rcur_668)))
                                                          (if (and rnext_670 (> rnext_670 rcur_668))
                                                              (rloop_667 rnext_670 (cons (parse-ctx-res-val ctx) racc_669))
                                                              (begin (parse-ctx-res-val-set! ctx (reverse racc_669)) rcur_668))))))
                                                  (if sp_665
                                                      (let ((sv_666 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_657 sv_660 sv_662 sv_664 sv_666))
                                                            sp_665))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_671 (c99ds-declarator ctx env pos)))
          (if sp_671
              (let ((sv_672 (parse-ctx-res-val ctx)))
                (let ((sp_673 (let rloop_675 ((rcur_676 sp_671) (racc_677 '()))
                          (let ((rnext_678 (c99ds-gnu_attribute ctx env rcur_676)))
                            (if (and rnext_678 (> rnext_678 rcur_676))
                                (rloop_675 rnext_678 (cons (parse-ctx-res-val ctx) racc_677))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_677)) rcur_676))))))
                    (if sp_673
                        (let ((sv_674 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_672 sv_674))
                              sp_673))
                        #f)))
              #f)))))
      (if rdec_679
          (c99ds-decorate-rule 'struct_declarator ctx env pos rdec_679 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enum_specifier [memo]
(define (c99ds-enum_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'enum_specifier pos
    (lambda ()
      (let ((rdec_722 (or
      (let ((sp_680 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_680
              (let ((sv_681 (parse-ctx-res-val ctx)))
                (let ((sp_682 (let ((serr_684 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_685 (c99ds-ident_cont ctx env sp_680)))
                            (parse-ctx-suppress-err?-set! ctx serr_684)
                            (if pred_685
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_680))))))
                    (if sp_682
                        (let ((sv_683 (parse-ctx-res-val ctx)))
                          (let ((sp_686 (c99ds-ws ctx env sp_682)))
                              (if sp_686
                                  (let ((sv_687 (parse-ctx-res-val ctx)))
                                    (let ((sp_688 (let ((opt_690 (c99ds-identifier ctx env sp_686)))
                                              (if opt_690
                                                  opt_690
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_686)))))
                                        (if sp_688
                                            (let ((sv_689 (parse-ctx-res-val ctx)))
                                              (let ((sp_691 (c99ds-ws ctx env sp_688)))
                                                  (if sp_691
                                                      (let ((sv_692 (parse-ctx-res-val ctx)))
                                                        (let ((sp_693 (peg-ds:lit1 ctx sp_691 #\{ "{" "'{'")))
                                                            (if sp_693
                                                                (let ((sv_694 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_695 (c99ds-ws ctx env sp_693)))
                                                                      (if sp_695
                                                                          (let ((sv_696 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_697 (c99ds-enumerator_list ctx env sp_695)))
                                                                                (if sp_697
                                                                                    (let ((sv_698 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_699 (let ((opt_701 (let ((sp_702 (peg-ds:lit1 ctx sp_697 #\, "," "','")))
                                                                                                      (if sp_702
                                                                                                          (let ((sv_703 (parse-ctx-res-val ctx)))
                                                                                                            (let ((sp_704 (c99ds-ws ctx env sp_702)))
                                                                                                                (if sp_704
                                                                                                                    (let ((sv_705 (parse-ctx-res-val ctx)))
                                                                                                                      (begin
                                                                                                                          (parse-ctx-res-val-set! ctx (list sv_703 sv_705))
                                                                                                                          sp_704))
                                                                                                                    #f)))
                                                                                                          #f))))
                                                                                                (if opt_701
                                                                                                    opt_701
                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_697)))))
                                                                                          (if sp_699
                                                                                              (let ((sv_700 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_706 (peg-ds:lit1 ctx sp_699 #\} "}" "'}'")))
                                                                                                    (if sp_706
                                                                                                        (let ((sv_707 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_708 (c99ds-ws ctx env sp_706)))
                                                                                                              (if sp_708
                                                                                                                  (let ((sv_709 (parse-ctx-res-val ctx)))
                                                                                                                    (begin
                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_681 sv_683 sv_687 sv_689 sv_692 sv_694 sv_696 sv_698 sv_700 sv_707 sv_709))
                                                                                                                        sp_708))
                                                                                                                  #f)))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_710 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_710
              (let ((sv_711 (parse-ctx-res-val ctx)))
                (let ((sp_712 (let ((serr_714 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_715 (c99ds-ident_cont ctx env sp_710)))
                            (parse-ctx-suppress-err?-set! ctx serr_714)
                            (if pred_715
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_710))))))
                    (if sp_712
                        (let ((sv_713 (parse-ctx-res-val ctx)))
                          (let ((sp_716 (c99ds-ws ctx env sp_712)))
                              (if sp_716
                                  (let ((sv_717 (parse-ctx-res-val ctx)))
                                    (let ((sp_718 (c99ds-identifier ctx env sp_716)))
                                        (if sp_718
                                            (let ((sv_719 (parse-ctx-res-val ctx)))
                                              (let ((sp_720 (c99ds-ws ctx env sp_718)))
                                                  (if sp_720
                                                      (let ((sv_721 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_711 sv_713 sv_717 sv_719 sv_721))
                                                            sp_720))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_722
          (c99ds-decorate-rule 'enum_specifier ctx env pos rdec_722 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator_list [memo]
(define (c99ds-enumerator_list ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator_list pos
    (lambda ()
      (let ((rdec_743 (let ((sp_723 (let ((np_725 (c99ds-enumerator ctx env pos)))
            (if np_725
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_725)
                #f))))
      (if sp_723
          (let ((sv_724 (parse-ctx-res-val ctx)))
            (let ((sp_726 (let ((np_728 (let rloop_729 ((rcur_730 sp_723) (racc_731 '()))
                            (let ((rnext_732 (let ((sp_733 (peg-ds:lit1 ctx rcur_730 #\, "," "','")))
                                  (if sp_733
                                      (let ((sv_734 (parse-ctx-res-val ctx)))
                                        (let ((sp_735 (c99ds-ws ctx env sp_733)))
                                            (if sp_735
                                                (let ((sv_736 (parse-ctx-res-val ctx)))
                                                  (let ((sp_737 (let ((serr_739 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_740 (peg-ds:lit1 ctx sp_735 #\} "}" "'}'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_739)
                                                              (if pred_740
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_735))))))
                                                      (if sp_737
                                                          (let ((sv_738 (parse-ctx-res-val ctx)))
                                                            (let ((sp_741 (c99ds-enumerator ctx env sp_737)))
                                                                (if sp_741
                                                                    (let ((sv_742 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_734 sv_736 sv_738 sv_742))
                                                                          sp_741))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_732 (> rnext_732 rcur_730))
                                  (rloop_729 rnext_732 (cons (parse-ctx-res-val ctx) racc_731))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_731)) rcur_730))))))
                      (if np_728
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_728)
                          #f))))
                (if sp_726
                    (let ((sv_727 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_724 sv_727))
                          sp_726))
                    #f)))
          #f))))
      (if rdec_743
          (c99ds-decorate-rule 'enumerator_list ctx env pos rdec_743 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator [memo]
(define (c99ds-enumerator ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator pos
    (lambda ()
      (let ((rdec_755 (let ((sp_744 (c99ds-enumeration_constant ctx env pos)))
      (if sp_744
          (let ((sv_745 (parse-ctx-res-val ctx)))
            (let ((sp_746 (let ((opt_748 (let ((sp_749 (peg-ds:lit1 ctx sp_744 #\= "=" "'='")))
                            (if sp_749
                                (let ((sv_750 (parse-ctx-res-val ctx)))
                                  (let ((sp_751 (c99ds-ws ctx env sp_749)))
                                      (if sp_751
                                          (let ((sv_752 (parse-ctx-res-val ctx)))
                                            (let ((sp_753 (c99ds-constant_expr ctx env sp_751)))
                                                (if sp_753
                                                    (let ((sv_754 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_750 sv_752 sv_754))
                                                          sp_753))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_748
                          opt_748
                          (begin (parse-ctx-res-val-set! ctx #f) sp_744)))))
                (if sp_746
                    (let ((sv_747 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_745 sv_747))
                          sp_746))
                    #f)))
          #f))))
      (if rdec_755
          (c99ds-decorate-rule 'enumerator ctx env pos rdec_755 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumeration_constant [bare]
(define (c99ds-enumeration_constant ctx env pos)
  (let ((sp_756 (c99ds-identifier ctx env pos)))
      (if sp_756
          (let ((sv_757 (parse-ctx-res-val ctx)))
            (let ((sp_758 (c99ds-ws ctx env sp_756)))
                (if sp_758
                    (let ((sv_759 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_757 sv_759))
                          sp_758))
                    #f)))
          #f)))

;;; Rule: typedef_name [bare]
(define (c99ds-typedef_name ctx env pos)
  (let ((rdec_760 (c99ds-identifier ctx env pos)))
      (if rdec_760
          (c99ds-decorate-rule 'typedef_name ctx env pos rdec_760 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: declarator [memo]
(define (c99ds-declarator ctx env pos)
  (peg-ds:rule-memo ctx 'declarator pos
    (lambda ()
      (let ((rdec_766 (let ((sp_761 (let ((opt_763 (c99ds-pointer ctx env pos)))
            (if opt_763
                opt_763
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_761
          (let ((sv_762 (parse-ctx-res-val ctx)))
            (let ((sp_764 (c99ds-direct_declarator ctx env sp_761)))
                (if sp_764
                    (let ((sv_765 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_762 sv_765))
                          sp_764))
                    #f)))
          #f))))
      (if rdec_766
          (c99ds-decorate-rule 'declarator ctx env pos rdec_766 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: direct_declarator [lr]
(define (c99ds-direct_declarator ctx env pos)
  (peg-ds:rule-lr ctx 'direct_declarator pos
    (lambda ()
      (let ((rdec_884 (or
      (let ((sp_767 (c99ds-direct_declarator ctx env pos)))
          (if sp_767
              (let ((sv_768 (parse-ctx-res-val ctx)))
                (let ((sp_769 (peg-ds:lit1 ctx sp_767 #\[ "[" "'['")))
                    (if sp_769
                        (let ((sv_770 (parse-ctx-res-val ctx)))
                          (let ((sp_771 (c99ds-ws ctx env sp_769)))
                              (if sp_771
                                  (let ((sv_772 (parse-ctx-res-val ctx)))
                                    (let ((sp_773 (peg-ds:lit ctx sp_771 "static" 6 #\s "'static'")))
                                        (if sp_773
                                            (let ((sv_774 (parse-ctx-res-val ctx)))
                                              (let ((sp_775 (let ((serr_777 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_778 (c99ds-ident_cont ctx env sp_773)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_777)
                                                          (if pred_778
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_773))))))
                                                  (if sp_775
                                                      (let ((sv_776 (parse-ctx-res-val ctx)))
                                                        (let ((sp_779 (c99ds-ws ctx env sp_775)))
                                                            (if sp_779
                                                                (let ((sv_780 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_781 (let ((opt_783 (c99ds-type_qualifier_list ctx env sp_779)))
                                                                            (if opt_783
                                                                                opt_783
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_779)))))
                                                                      (if sp_781
                                                                          (let ((sv_782 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_784 (c99ds-assignment_expr ctx env sp_781)))
                                                                                (if sp_784
                                                                                    (let ((sv_785 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_786 (peg-ds:lit1 ctx sp_784 #\] "]" "']'")))
                                                                                          (if sp_786
                                                                                              (let ((sv_787 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_788 (c99ds-ws ctx env sp_786)))
                                                                                                    (if sp_788
                                                                                                        (let ((sv_789 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_768 sv_770 sv_772 sv_774 sv_776 sv_780 sv_782 sv_785 sv_787 sv_789))
                                                                                                              sp_788))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_790 (c99ds-direct_declarator ctx env pos)))
          (if sp_790
              (let ((sv_791 (parse-ctx-res-val ctx)))
                (let ((sp_792 (peg-ds:lit1 ctx sp_790 #\[ "[" "'['")))
                    (if sp_792
                        (let ((sv_793 (parse-ctx-res-val ctx)))
                          (let ((sp_794 (c99ds-ws ctx env sp_792)))
                              (if sp_794
                                  (let ((sv_795 (parse-ctx-res-val ctx)))
                                    (let ((sp_796 (c99ds-type_qualifier_list ctx env sp_794)))
                                        (if sp_796
                                            (let ((sv_797 (parse-ctx-res-val ctx)))
                                              (let ((sp_798 (peg-ds:lit ctx sp_796 "static" 6 #\s "'static'")))
                                                  (if sp_798
                                                      (let ((sv_799 (parse-ctx-res-val ctx)))
                                                        (let ((sp_800 (let ((serr_802 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_803 (c99ds-ident_cont ctx env sp_798)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_802)
                                                                    (if pred_803
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_798))))))
                                                            (if sp_800
                                                                (let ((sv_801 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_804 (c99ds-ws ctx env sp_800)))
                                                                      (if sp_804
                                                                          (let ((sv_805 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_806 (c99ds-assignment_expr ctx env sp_804)))
                                                                                (if sp_806
                                                                                    (let ((sv_807 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_808 (peg-ds:lit1 ctx sp_806 #\] "]" "']'")))
                                                                                          (if sp_808
                                                                                              (let ((sv_809 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_810 (c99ds-ws ctx env sp_808)))
                                                                                                    (if sp_810
                                                                                                        (let ((sv_811 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_791 sv_793 sv_795 sv_797 sv_799 sv_801 sv_805 sv_807 sv_809 sv_811))
                                                                                                              sp_810))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_812 (c99ds-direct_declarator ctx env pos)))
          (if sp_812
              (let ((sv_813 (parse-ctx-res-val ctx)))
                (let ((sp_814 (peg-ds:lit1 ctx sp_812 #\[ "[" "'['")))
                    (if sp_814
                        (let ((sv_815 (parse-ctx-res-val ctx)))
                          (let ((sp_816 (c99ds-ws ctx env sp_814)))
                              (if sp_816
                                  (let ((sv_817 (parse-ctx-res-val ctx)))
                                    (let ((sp_818 (let ((opt_820 (c99ds-type_qualifier_list ctx env sp_816)))
                                              (if opt_820
                                                  opt_820
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_816)))))
                                        (if sp_818
                                            (let ((sv_819 (parse-ctx-res-val ctx)))
                                              (let ((sp_821 (peg-ds:lit1 ctx sp_818 #\* "*" "'*'")))
                                                  (if sp_821
                                                      (let ((sv_822 (parse-ctx-res-val ctx)))
                                                        (let ((sp_823 (c99ds-ws ctx env sp_821)))
                                                            (if sp_823
                                                                (let ((sv_824 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_825 (peg-ds:lit1 ctx sp_823 #\] "]" "']'")))
                                                                      (if sp_825
                                                                          (let ((sv_826 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_827 (c99ds-ws ctx env sp_825)))
                                                                                (if sp_827
                                                                                    (let ((sv_828 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_813 sv_815 sv_817 sv_819 sv_822 sv_824 sv_826 sv_828))
                                                                                          sp_827))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_829 (c99ds-direct_declarator ctx env pos)))
          (if sp_829
              (let ((sv_830 (parse-ctx-res-val ctx)))
                (let ((sp_831 (peg-ds:lit1 ctx sp_829 #\[ "[" "'['")))
                    (if sp_831
                        (let ((sv_832 (parse-ctx-res-val ctx)))
                          (let ((sp_833 (c99ds-ws ctx env sp_831)))
                              (if sp_833
                                  (let ((sv_834 (parse-ctx-res-val ctx)))
                                    (let ((sp_835 (let ((opt_837 (c99ds-type_qualifier_list ctx env sp_833)))
                                              (if opt_837
                                                  opt_837
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_833)))))
                                        (if sp_835
                                            (let ((sv_836 (parse-ctx-res-val ctx)))
                                              (let ((sp_838 (let ((opt_840 (c99ds-assignment_expr ctx env sp_835)))
                                                        (if opt_840
                                                            opt_840
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_835)))))
                                                  (if sp_838
                                                      (let ((sv_839 (parse-ctx-res-val ctx)))
                                                        (let ((sp_841 (peg-ds:lit1 ctx sp_838 #\] "]" "']'")))
                                                            (if sp_841
                                                                (let ((sv_842 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_843 (c99ds-ws ctx env sp_841)))
                                                                      (if sp_843
                                                                          (let ((sv_844 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_830 sv_832 sv_834 sv_836 sv_839 sv_842 sv_844))
                                                                                sp_843))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_845 (c99ds-direct_declarator ctx env pos)))
          (if sp_845
              (let ((sv_846 (parse-ctx-res-val ctx)))
                (let ((sp_847 (peg-ds:lit1 ctx sp_845 #\( "(" "'('")))
                    (if sp_847
                        (let ((sv_848 (parse-ctx-res-val ctx)))
                          (let ((sp_849 (c99ds-ws ctx env sp_847)))
                              (if sp_849
                                  (let ((sv_850 (parse-ctx-res-val ctx)))
                                    (let ((sp_851 (c99ds-parameter_type_list ctx env sp_849)))
                                        (if sp_851
                                            (let ((sv_852 (parse-ctx-res-val ctx)))
                                              (let ((sp_853 (peg-ds:lit1 ctx sp_851 #\) ")" "')'")))
                                                  (if sp_853
                                                      (let ((sv_854 (parse-ctx-res-val ctx)))
                                                        (let ((sp_855 (c99ds-ws ctx env sp_853)))
                                                            (if sp_855
                                                                (let ((sv_856 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_846 sv_848 sv_850 sv_852 sv_854 sv_856))
                                                                      sp_855))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_857 (c99ds-direct_declarator ctx env pos)))
          (if sp_857
              (let ((sv_858 (parse-ctx-res-val ctx)))
                (let ((sp_859 (peg-ds:lit1 ctx sp_857 #\( "(" "'('")))
                    (if sp_859
                        (let ((sv_860 (parse-ctx-res-val ctx)))
                          (let ((sp_861 (c99ds-ws ctx env sp_859)))
                              (if sp_861
                                  (let ((sv_862 (parse-ctx-res-val ctx)))
                                    (let ((sp_863 (let ((opt_865 (c99ds-identifier_list ctx env sp_861)))
                                              (if opt_865
                                                  opt_865
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_861)))))
                                        (if sp_863
                                            (let ((sv_864 (parse-ctx-res-val ctx)))
                                              (let ((sp_866 (peg-ds:lit1 ctx sp_863 #\) ")" "')'")))
                                                  (if sp_866
                                                      (let ((sv_867 (parse-ctx-res-val ctx)))
                                                        (let ((sp_868 (c99ds-ws ctx env sp_866)))
                                                            (if sp_868
                                                                (let ((sv_869 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_858 sv_860 sv_862 sv_864 sv_867 sv_869))
                                                                      sp_868))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_870 (c99ds-identifier ctx env pos)))
          (if sp_870
              (let ((sv_871 (parse-ctx-res-val ctx)))
                (let ((sp_872 (c99ds-ws ctx env sp_870)))
                    (if sp_872
                        (let ((sv_873 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_871 sv_873))
                              sp_872))
                        #f)))
              #f))
      (let ((sp_874 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_874
              (let ((sv_875 (parse-ctx-res-val ctx)))
                (let ((sp_876 (c99ds-ws ctx env sp_874)))
                    (if sp_876
                        (let ((sv_877 (parse-ctx-res-val ctx)))
                          (let ((sp_878 (c99ds-declarator ctx env sp_876)))
                              (if sp_878
                                  (let ((sv_879 (parse-ctx-res-val ctx)))
                                    (let ((sp_880 (peg-ds:lit1 ctx sp_878 #\) ")" "')'")))
                                        (if sp_880
                                            (let ((sv_881 (parse-ctx-res-val ctx)))
                                              (let ((sp_882 (c99ds-ws ctx env sp_880)))
                                                  (if sp_882
                                                      (let ((sv_883 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_875 sv_877 sv_879 sv_881 sv_883))
                                                            sp_882))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_884
          (c99ds-decorate-rule 'direct_declarator ctx env pos rdec_884 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: pointer [memo]
(define (c99ds-pointer ctx env pos)
  (peg-ds:rule-memo ctx 'pointer pos
    (lambda ()
      (let ((rdec_905 (let ((rp1_889 (let ((sp_891 (peg-ds:lit1 ctx pos #\* "*" "'*'")))
            (if sp_891
                (let ((sv_892 (parse-ctx-res-val ctx)))
                  (let ((sp_893 (c99ds-ws ctx env sp_891)))
                      (if sp_893
                          (let ((sv_894 (parse-ctx-res-val ctx)))
                            (let ((sp_895 (let ((opt_897 (c99ds-type_qualifier_list ctx env sp_893)))
                                      (if opt_897
                                          opt_897
                                          (begin (parse-ctx-res-val-set! ctx #f) sp_893)))))
                                (if sp_895
                                    (let ((sv_896 (parse-ctx-res-val ctx)))
                                      (begin
                                          (parse-ctx-res-val-set! ctx (list sv_892 sv_894 sv_896))
                                          sp_895))
                                    #f)))
                          #f)))
                #f))))
      (if rp1_889
          (let ((rv1_890 (parse-ctx-res-val ctx)))
            (if (<= rp1_889 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_890)) rp1_889)
                (let rloop_885 ((rcur_886 rp1_889) (racc_887 (list rv1_890)))
                  (let ((rnext_888 (let ((sp_898 (peg-ds:lit1 ctx rcur_886 #\* "*" "'*'")))
                    (if sp_898
                        (let ((sv_899 (parse-ctx-res-val ctx)))
                          (let ((sp_900 (c99ds-ws ctx env sp_898)))
                              (if sp_900
                                  (let ((sv_901 (parse-ctx-res-val ctx)))
                                    (let ((sp_902 (let ((opt_904 (c99ds-type_qualifier_list ctx env sp_900)))
                                              (if opt_904
                                                  opt_904
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_900)))))
                                        (if sp_902
                                            (let ((sv_903 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_899 sv_901 sv_903))
                                                  sp_902))
                                            #f)))
                                  #f)))
                        #f))))
                    (if (and rnext_888 (> rnext_888 rcur_886))
                        (rloop_885 rnext_888 (cons (parse-ctx-res-val ctx) racc_887))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_887)) rcur_886))))))
          #f))))
      (if rdec_905
          (c99ds-decorate-rule 'pointer ctx env pos rdec_905 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: type_qualifier_list [bare]
(define (c99ds-type_qualifier_list ctx env pos)
  (let ((rp1_910 (let ((sp_912 (c99ds-type_qualifier ctx env pos)))
            (if sp_912
                (let ((sv_913 (parse-ctx-res-val ctx)))
                  (let ((sp_914 (c99ds-ws ctx env sp_912)))
                      (if sp_914
                          (let ((sv_915 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_913 sv_915))
                                sp_914))
                          #f)))
                #f))))
      (if rp1_910
          (let ((rv1_911 (parse-ctx-res-val ctx)))
            (if (<= rp1_910 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_911)) rp1_910)
                (let rloop_906 ((rcur_907 rp1_910) (racc_908 (list rv1_911)))
                  (let ((rnext_909 (let ((sp_916 (c99ds-type_qualifier ctx env rcur_907)))
                    (if sp_916
                        (let ((sv_917 (parse-ctx-res-val ctx)))
                          (let ((sp_918 (c99ds-ws ctx env sp_916)))
                              (if sp_918
                                  (let ((sv_919 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_917 sv_919))
                                        sp_918))
                                  #f)))
                        #f))))
                    (if (and rnext_909 (> rnext_909 rcur_907))
                        (rloop_906 rnext_909 (cons (parse-ctx-res-val ctx) racc_908))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_908)) rcur_907))))))
          #f)))

;;; Rule: parameter_type_list [memo]
(define (c99ds-parameter_type_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_type_list pos
    (lambda ()
      (let ((rdec_933 (let ((sp_920 (c99ds-parameter_list ctx env pos)))
      (if sp_920
          (let ((sv_921 (parse-ctx-res-val ctx)))
            (let ((sp_922 (let ((opt_924 (let ((sp_925 (peg-ds:lit1 ctx sp_920 #\, "," "','")))
                            (if sp_925
                                (let ((sv_926 (parse-ctx-res-val ctx)))
                                  (let ((sp_927 (c99ds-ws ctx env sp_925)))
                                      (if sp_927
                                          (let ((sv_928 (parse-ctx-res-val ctx)))
                                            (let ((sp_929 (peg-ds:lit ctx sp_927 "..." 3 #\. "'...'")))
                                                (if sp_929
                                                    (let ((sv_930 (parse-ctx-res-val ctx)))
                                                      (let ((sp_931 (c99ds-ws ctx env sp_929)))
                                                          (if sp_931
                                                              (let ((sv_932 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_926 sv_928 sv_930 sv_932))
                                                                    sp_931))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_924
                          opt_924
                          (begin (parse-ctx-res-val-set! ctx #f) sp_920)))))
                (if sp_922
                    (let ((sv_923 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_921 sv_923))
                          sp_922))
                    #f)))
          #f))))
      (if rdec_933
          (c99ds-decorate-rule 'parameter_type_list ctx env pos rdec_933 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_list [memo]
(define (c99ds-parameter_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_list pos
    (lambda ()
      (let ((rdec_954 (let ((sp_934 (let ((np_936 (c99ds-parameter_declaration ctx env pos)))
            (if np_936
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_936)
                #f))))
      (if sp_934
          (let ((sv_935 (parse-ctx-res-val ctx)))
            (let ((sp_937 (let ((np_939 (let rloop_940 ((rcur_941 sp_934) (racc_942 '()))
                            (let ((rnext_943 (let ((sp_944 (peg-ds:lit1 ctx rcur_941 #\, "," "','")))
                                  (if sp_944
                                      (let ((sv_945 (parse-ctx-res-val ctx)))
                                        (let ((sp_946 (c99ds-ws ctx env sp_944)))
                                            (if sp_946
                                                (let ((sv_947 (parse-ctx-res-val ctx)))
                                                  (let ((sp_948 (let ((serr_950 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_951 (peg-ds:lit ctx sp_946 "..." 3 #\. "'...'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_950)
                                                              (if pred_951
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_946))))))
                                                      (if sp_948
                                                          (let ((sv_949 (parse-ctx-res-val ctx)))
                                                            (let ((sp_952 (c99ds-parameter_declaration ctx env sp_948)))
                                                                (if sp_952
                                                                    (let ((sv_953 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_945 sv_947 sv_949 sv_953))
                                                                          sp_952))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_943 (> rnext_943 rcur_941))
                                  (rloop_940 rnext_943 (cons (parse-ctx-res-val ctx) racc_942))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_942)) rcur_941))))))
                      (if np_939
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_939)
                          #f))))
                (if sp_937
                    (let ((sv_938 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_935 sv_938))
                          sp_937))
                    #f)))
          #f))))
      (if rdec_954
          (c99ds-decorate-rule 'parameter_list ctx env pos rdec_954 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_declaration [memo]
(define (c99ds-parameter_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_declaration pos
    (lambda ()
      (let ((rdec_976 (let ((sp_955 (c99ds-declaration_specifiers ctx env pos)))
      (if sp_955
          (let ((sv_956 (parse-ctx-res-val ctx)))
            (let ((sp_957 (let ((opt_959 (or
                            (let ((sp_960 (c99ds-declarator ctx env sp_955)))
                                (if sp_960
                                    (let ((sv_961 (parse-ctx-res-val ctx)))
                                      (let ((sp_962 (let rloop_964 ((rcur_965 sp_960) (racc_966 '()))
                                                (let ((rnext_967 (c99ds-gnu_attribute ctx env rcur_965)))
                                                  (if (and rnext_967 (> rnext_967 rcur_965))
                                                      (rloop_964 rnext_967 (cons (parse-ctx-res-val ctx) racc_966))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_966)) rcur_965))))))
                                          (if sp_962
                                              (let ((sv_963 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_961 sv_963))
                                                    sp_962))
                                              #f)))
                                    #f))
                            (let ((sp_968 (c99ds-abstract_declarator ctx env sp_955)))
                                (if sp_968
                                    (let ((sv_969 (parse-ctx-res-val ctx)))
                                      (let ((sp_970 (let rloop_972 ((rcur_973 sp_968) (racc_974 '()))
                                                (let ((rnext_975 (c99ds-gnu_attribute ctx env rcur_973)))
                                                  (if (and rnext_975 (> rnext_975 rcur_973))
                                                      (rloop_972 rnext_975 (cons (parse-ctx-res-val ctx) racc_974))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_974)) rcur_973))))))
                                          (if sp_970
                                              (let ((sv_971 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_969 sv_971))
                                                    sp_970))
                                              #f)))
                                    #f)))))
                      (if opt_959
                          opt_959
                          (begin (parse-ctx-res-val-set! ctx #f) sp_955)))))
                (if sp_957
                    (let ((sv_958 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_956 sv_958))
                          sp_957))
                    #f)))
          #f))))
      (if rdec_976
          (c99ds-decorate-rule 'parameter_declaration ctx env pos rdec_976 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: identifier_list [bare]
(define (c99ds-identifier_list ctx env pos)
  (let ((sp_977 (let ((np_979 (c99ds-identifier ctx env pos)))
            (if np_979
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_979)
                #f))))
      (if sp_977
          (let ((sv_978 (parse-ctx-res-val ctx)))
            (let ((sp_980 (c99ds-ws ctx env sp_977)))
                (if sp_980
                    (let ((sv_981 (parse-ctx-res-val ctx)))
                      (let ((sp_982 (let ((np_984 (let rloop_985 ((rcur_986 sp_980) (racc_987 '()))
                                      (let ((rnext_988 (let ((sp_989 (peg-ds:lit1 ctx rcur_986 #\, "," "','")))
                                            (if sp_989
                                                (let ((sv_990 (parse-ctx-res-val ctx)))
                                                  (let ((sp_991 (c99ds-ws ctx env sp_989)))
                                                      (if sp_991
                                                          (let ((sv_992 (parse-ctx-res-val ctx)))
                                                            (let ((sp_993 (c99ds-identifier ctx env sp_991)))
                                                                (if sp_993
                                                                    (let ((sv_994 (parse-ctx-res-val ctx)))
                                                                      (let ((sp_995 (c99ds-ws ctx env sp_993)))
                                                                          (if sp_995
                                                                              (let ((sv_996 (parse-ctx-res-val ctx)))
                                                                                (begin
                                                                                    (parse-ctx-res-val-set! ctx (list sv_990 sv_992 sv_994 sv_996))
                                                                                    sp_995))
                                                                              #f)))
                                                                    #f)))
                                                          #f)))
                                                #f))))
                                        (if (and rnext_988 (> rnext_988 rcur_986))
                                            (rloop_985 rnext_988 (cons (parse-ctx-res-val ctx) racc_987))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_987)) rcur_986))))))
                                (if np_984
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                                      np_984)
                                    #f))))
                          (if sp_982
                              (let ((sv_983 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_978 sv_981 sv_983))
                                    sp_982))
                              #f)))
                    #f)))
          #f)))

;;; Rule: type_name [bare]
(define (c99ds-type_name ctx env pos)
  (c99ds-override-type-name ctx env pos))

;;; Rule: abstract_declarator [bare]
(define (c99ds-abstract_declarator ctx env pos)
  (c99ds-override-abstract-declarator ctx env pos))

;;; Rule: direct_abstract_declarator [lr]
(define (c99ds-direct_abstract_declarator ctx env pos)
  (peg-ds:rule-lr ctx 'direct_abstract_declarator pos
    (lambda ()
      (let ((rdec_1179 (or
      (let ((sp_997 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_997
              (let ((sv_998 (parse-ctx-res-val ctx)))
                (let ((sp_999 (peg-ds:lit1 ctx sp_997 #\[ "[" "'['")))
                    (if sp_999
                        (let ((sv_1000 (parse-ctx-res-val ctx)))
                          (let ((sp_1001 (c99ds-ws ctx env sp_999)))
                              (if sp_1001
                                  (let ((sv_1002 (parse-ctx-res-val ctx)))
                                    (let ((sp_1003 (peg-ds:lit ctx sp_1001 "static" 6 #\s "'static'")))
                                        (if sp_1003
                                            (let ((sv_1004 (parse-ctx-res-val ctx)))
                                              (let ((sp_1005 (let ((serr_1007 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1008 (c99ds-ident_cont ctx env sp_1003)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1007)
                                                          (if pred_1008
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1003))))))
                                                  (if sp_1005
                                                      (let ((sv_1006 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1009 (c99ds-ws ctx env sp_1005)))
                                                            (if sp_1009
                                                                (let ((sv_1010 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1011 (let ((opt_1013 (c99ds-type_qualifier_list ctx env sp_1009)))
                                                                            (if opt_1013
                                                                                opt_1013
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1009)))))
                                                                      (if sp_1011
                                                                          (let ((sv_1012 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1014 (c99ds-assignment_expr ctx env sp_1011)))
                                                                                (if sp_1014
                                                                                    (let ((sv_1015 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1016 (peg-ds:lit1 ctx sp_1014 #\] "]" "']'")))
                                                                                          (if sp_1016
                                                                                              (let ((sv_1017 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1018 (c99ds-ws ctx env sp_1016)))
                                                                                                    (if sp_1018
                                                                                                        (let ((sv_1019 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_998 sv_1000 sv_1002 sv_1004 sv_1006 sv_1010 sv_1012 sv_1015 sv_1017 sv_1019))
                                                                                                              sp_1018))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1020 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1020
              (let ((sv_1021 (parse-ctx-res-val ctx)))
                (let ((sp_1022 (peg-ds:lit1 ctx sp_1020 #\[ "[" "'['")))
                    (if sp_1022
                        (let ((sv_1023 (parse-ctx-res-val ctx)))
                          (let ((sp_1024 (c99ds-ws ctx env sp_1022)))
                              (if sp_1024
                                  (let ((sv_1025 (parse-ctx-res-val ctx)))
                                    (let ((sp_1026 (c99ds-type_qualifier_list ctx env sp_1024)))
                                        (if sp_1026
                                            (let ((sv_1027 (parse-ctx-res-val ctx)))
                                              (let ((sp_1028 (peg-ds:lit ctx sp_1026 "static" 6 #\s "'static'")))
                                                  (if sp_1028
                                                      (let ((sv_1029 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1030 (let ((serr_1032 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1033 (c99ds-ident_cont ctx env sp_1028)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1032)
                                                                    (if pred_1033
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1028))))))
                                                            (if sp_1030
                                                                (let ((sv_1031 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1034 (c99ds-ws ctx env sp_1030)))
                                                                      (if sp_1034
                                                                          (let ((sv_1035 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1036 (c99ds-assignment_expr ctx env sp_1034)))
                                                                                (if sp_1036
                                                                                    (let ((sv_1037 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1038 (peg-ds:lit1 ctx sp_1036 #\] "]" "']'")))
                                                                                          (if sp_1038
                                                                                              (let ((sv_1039 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1040 (c99ds-ws ctx env sp_1038)))
                                                                                                    (if sp_1040
                                                                                                        (let ((sv_1041 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1021 sv_1023 sv_1025 sv_1027 sv_1029 sv_1031 sv_1035 sv_1037 sv_1039 sv_1041))
                                                                                                              sp_1040))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1042 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1042
              (let ((sv_1043 (parse-ctx-res-val ctx)))
                (let ((sp_1044 (peg-ds:lit1 ctx sp_1042 #\[ "[" "'['")))
                    (if sp_1044
                        (let ((sv_1045 (parse-ctx-res-val ctx)))
                          (let ((sp_1046 (c99ds-ws ctx env sp_1044)))
                              (if sp_1046
                                  (let ((sv_1047 (parse-ctx-res-val ctx)))
                                    (let ((sp_1048 (let ((opt_1050 (c99ds-type_qualifier_list ctx env sp_1046)))
                                              (if opt_1050
                                                  opt_1050
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1046)))))
                                        (if sp_1048
                                            (let ((sv_1049 (parse-ctx-res-val ctx)))
                                              (let ((sp_1051 (peg-ds:lit1 ctx sp_1048 #\* "*" "'*'")))
                                                  (if sp_1051
                                                      (let ((sv_1052 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1053 (c99ds-ws ctx env sp_1051)))
                                                            (if sp_1053
                                                                (let ((sv_1054 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1055 (peg-ds:lit1 ctx sp_1053 #\] "]" "']'")))
                                                                      (if sp_1055
                                                                          (let ((sv_1056 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1057 (c99ds-ws ctx env sp_1055)))
                                                                                (if sp_1057
                                                                                    (let ((sv_1058 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_1043 sv_1045 sv_1047 sv_1049 sv_1052 sv_1054 sv_1056 sv_1058))
                                                                                          sp_1057))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1059 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1059
              (let ((sv_1060 (parse-ctx-res-val ctx)))
                (let ((sp_1061 (peg-ds:lit1 ctx sp_1059 #\[ "[" "'['")))
                    (if sp_1061
                        (let ((sv_1062 (parse-ctx-res-val ctx)))
                          (let ((sp_1063 (c99ds-ws ctx env sp_1061)))
                              (if sp_1063
                                  (let ((sv_1064 (parse-ctx-res-val ctx)))
                                    (let ((sp_1065 (let ((opt_1067 (c99ds-type_qualifier_list ctx env sp_1063)))
                                              (if opt_1067
                                                  opt_1067
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1063)))))
                                        (if sp_1065
                                            (let ((sv_1066 (parse-ctx-res-val ctx)))
                                              (let ((sp_1068 (let ((opt_1070 (c99ds-assignment_expr ctx env sp_1065)))
                                                        (if opt_1070
                                                            opt_1070
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1065)))))
                                                  (if sp_1068
                                                      (let ((sv_1069 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1071 (peg-ds:lit1 ctx sp_1068 #\] "]" "']'")))
                                                            (if sp_1071
                                                                (let ((sv_1072 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1073 (c99ds-ws ctx env sp_1071)))
                                                                      (if sp_1073
                                                                          (let ((sv_1074 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1060 sv_1062 sv_1064 sv_1066 sv_1069 sv_1072 sv_1074))
                                                                                sp_1073))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1075 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1075
              (let ((sv_1076 (parse-ctx-res-val ctx)))
                (let ((sp_1077 (peg-ds:lit1 ctx sp_1075 #\( "(" "'('")))
                    (if sp_1077
                        (let ((sv_1078 (parse-ctx-res-val ctx)))
                          (let ((sp_1079 (c99ds-ws ctx env sp_1077)))
                              (if sp_1079
                                  (let ((sv_1080 (parse-ctx-res-val ctx)))
                                    (let ((sp_1081 (let ((opt_1083 (c99ds-parameter_type_list ctx env sp_1079)))
                                              (if opt_1083
                                                  opt_1083
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1079)))))
                                        (if sp_1081
                                            (let ((sv_1082 (parse-ctx-res-val ctx)))
                                              (let ((sp_1084 (peg-ds:lit1 ctx sp_1081 #\) ")" "')'")))
                                                  (if sp_1084
                                                      (let ((sv_1085 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1086 (c99ds-ws ctx env sp_1084)))
                                                            (if sp_1086
                                                                (let ((sv_1087 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1076 sv_1078 sv_1080 sv_1082 sv_1085 sv_1087))
                                                                      sp_1086))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1088 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1088
              (let ((sv_1089 (parse-ctx-res-val ctx)))
                (let ((sp_1090 (c99ds-ws ctx env sp_1088)))
                    (if sp_1090
                        (let ((sv_1091 (parse-ctx-res-val ctx)))
                          (let ((sp_1092 (c99ds-abstract_declarator ctx env sp_1090)))
                              (if sp_1092
                                  (let ((sv_1093 (parse-ctx-res-val ctx)))
                                    (let ((sp_1094 (peg-ds:lit1 ctx sp_1092 #\) ")" "')'")))
                                        (if sp_1094
                                            (let ((sv_1095 (parse-ctx-res-val ctx)))
                                              (let ((sp_1096 (c99ds-ws ctx env sp_1094)))
                                                  (if sp_1096
                                                      (let ((sv_1097 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1089 sv_1091 sv_1093 sv_1095 sv_1097))
                                                            sp_1096))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1098 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1098
              (let ((sv_1099 (parse-ctx-res-val ctx)))
                (let ((sp_1100 (c99ds-ws ctx env sp_1098)))
                    (if sp_1100
                        (let ((sv_1101 (parse-ctx-res-val ctx)))
                          (let ((sp_1102 (peg-ds:lit ctx sp_1100 "static" 6 #\s "'static'")))
                              (if sp_1102
                                  (let ((sv_1103 (parse-ctx-res-val ctx)))
                                    (let ((sp_1104 (let ((serr_1106 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1107 (c99ds-ident_cont ctx env sp_1102)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1106)
                                                (if pred_1107
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1102))))))
                                        (if sp_1104
                                            (let ((sv_1105 (parse-ctx-res-val ctx)))
                                              (let ((sp_1108 (c99ds-ws ctx env sp_1104)))
                                                  (if sp_1108
                                                      (let ((sv_1109 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1110 (let ((opt_1112 (c99ds-type_qualifier_list ctx env sp_1108)))
                                                                  (if opt_1112
                                                                      opt_1112
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1108)))))
                                                            (if sp_1110
                                                                (let ((sv_1111 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1113 (c99ds-assignment_expr ctx env sp_1110)))
                                                                      (if sp_1113
                                                                          (let ((sv_1114 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1115 (peg-ds:lit1 ctx sp_1113 #\] "]" "']'")))
                                                                                (if sp_1115
                                                                                    (let ((sv_1116 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1117 (c99ds-ws ctx env sp_1115)))
                                                                                          (if sp_1117
                                                                                              (let ((sv_1118 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1099 sv_1101 sv_1103 sv_1105 sv_1109 sv_1111 sv_1114 sv_1116 sv_1118))
                                                                                                    sp_1117))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1119 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1119
              (let ((sv_1120 (parse-ctx-res-val ctx)))
                (let ((sp_1121 (c99ds-ws ctx env sp_1119)))
                    (if sp_1121
                        (let ((sv_1122 (parse-ctx-res-val ctx)))
                          (let ((sp_1123 (c99ds-type_qualifier_list ctx env sp_1121)))
                              (if sp_1123
                                  (let ((sv_1124 (parse-ctx-res-val ctx)))
                                    (let ((sp_1125 (peg-ds:lit ctx sp_1123 "static" 6 #\s "'static'")))
                                        (if sp_1125
                                            (let ((sv_1126 (parse-ctx-res-val ctx)))
                                              (let ((sp_1127 (let ((serr_1129 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1130 (c99ds-ident_cont ctx env sp_1125)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1129)
                                                          (if pred_1130
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1125))))))
                                                  (if sp_1127
                                                      (let ((sv_1128 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1131 (c99ds-ws ctx env sp_1127)))
                                                            (if sp_1131
                                                                (let ((sv_1132 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1133 (c99ds-assignment_expr ctx env sp_1131)))
                                                                      (if sp_1133
                                                                          (let ((sv_1134 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1135 (peg-ds:lit1 ctx sp_1133 #\] "]" "']'")))
                                                                                (if sp_1135
                                                                                    (let ((sv_1136 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1137 (c99ds-ws ctx env sp_1135)))
                                                                                          (if sp_1137
                                                                                              (let ((sv_1138 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1120 sv_1122 sv_1124 sv_1126 sv_1128 sv_1132 sv_1134 sv_1136 sv_1138))
                                                                                                    sp_1137))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1139 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1139
              (let ((sv_1140 (parse-ctx-res-val ctx)))
                (let ((sp_1141 (c99ds-ws ctx env sp_1139)))
                    (if sp_1141
                        (let ((sv_1142 (parse-ctx-res-val ctx)))
                          (let ((sp_1143 (let ((opt_1145 (c99ds-type_qualifier_list ctx env sp_1141)))
                                    (if opt_1145
                                        opt_1145
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1141)))))
                              (if sp_1143
                                  (let ((sv_1144 (parse-ctx-res-val ctx)))
                                    (let ((sp_1146 (peg-ds:lit1 ctx sp_1143 #\* "*" "'*'")))
                                        (if sp_1146
                                            (let ((sv_1147 (parse-ctx-res-val ctx)))
                                              (let ((sp_1148 (c99ds-ws ctx env sp_1146)))
                                                  (if sp_1148
                                                      (let ((sv_1149 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1150 (peg-ds:lit1 ctx sp_1148 #\] "]" "']'")))
                                                            (if sp_1150
                                                                (let ((sv_1151 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1152 (c99ds-ws ctx env sp_1150)))
                                                                      (if sp_1152
                                                                          (let ((sv_1153 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1140 sv_1142 sv_1144 sv_1147 sv_1149 sv_1151 sv_1153))
                                                                                sp_1152))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1154 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1154
              (let ((sv_1155 (parse-ctx-res-val ctx)))
                (let ((sp_1156 (c99ds-ws ctx env sp_1154)))
                    (if sp_1156
                        (let ((sv_1157 (parse-ctx-res-val ctx)))
                          (let ((sp_1158 (let ((opt_1160 (c99ds-type_qualifier_list ctx env sp_1156)))
                                    (if opt_1160
                                        opt_1160
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1156)))))
                              (if sp_1158
                                  (let ((sv_1159 (parse-ctx-res-val ctx)))
                                    (let ((sp_1161 (let ((opt_1163 (c99ds-assignment_expr ctx env sp_1158)))
                                              (if opt_1163
                                                  opt_1163
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1158)))))
                                        (if sp_1161
                                            (let ((sv_1162 (parse-ctx-res-val ctx)))
                                              (let ((sp_1164 (peg-ds:lit1 ctx sp_1161 #\] "]" "']'")))
                                                  (if sp_1164
                                                      (let ((sv_1165 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1166 (c99ds-ws ctx env sp_1164)))
                                                            (if sp_1166
                                                                (let ((sv_1167 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1155 sv_1157 sv_1159 sv_1162 sv_1165 sv_1167))
                                                                      sp_1166))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1168 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1168
              (let ((sv_1169 (parse-ctx-res-val ctx)))
                (let ((sp_1170 (c99ds-ws ctx env sp_1168)))
                    (if sp_1170
                        (let ((sv_1171 (parse-ctx-res-val ctx)))
                          (let ((sp_1172 (let ((opt_1174 (c99ds-parameter_type_list ctx env sp_1170)))
                                    (if opt_1174
                                        opt_1174
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1170)))))
                              (if sp_1172
                                  (let ((sv_1173 (parse-ctx-res-val ctx)))
                                    (let ((sp_1175 (peg-ds:lit1 ctx sp_1172 #\) ")" "')'")))
                                        (if sp_1175
                                            (let ((sv_1176 (parse-ctx-res-val ctx)))
                                              (let ((sp_1177 (c99ds-ws ctx env sp_1175)))
                                                  (if sp_1177
                                                      (let ((sv_1178 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1169 sv_1171 sv_1173 sv_1176 sv_1178))
                                                            sp_1177))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1179
          (c99ds-decorate-rule 'direct_abstract_declarator ctx env pos rdec_1179 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: initializer [bare]
(define (c99ds-initializer ctx env pos)
  (c99ds-override-initializer ctx env pos))

;;; Rule: initializer_list [bare]
(define (c99ds-initializer_list ctx env pos)
  (c99ds-override-initializer-list ctx env pos))

;;; Rule: initializer_item [bare]
(define (c99ds-initializer_item ctx env pos)
  (c99ds-override-initializer-item ctx env pos))

;;; Rule: designation [memo]
(define (c99ds-designation ctx env pos)
  (peg-ds:rule-memo ctx 'designation pos
    (lambda ()
      (let ((rdec_1192 (let ((sp_1180 (let ((rp1_1186 (c99ds-designator ctx env pos)))
            (if rp1_1186
                (let ((rv1_1187 (parse-ctx-res-val ctx)))
                  (if (<= rp1_1186 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_1187)) rp1_1186)
                      (let rloop_1182 ((rcur_1183 rp1_1186) (racc_1184 (list rv1_1187)))
                        (let ((rnext_1185 (c99ds-designator ctx env rcur_1183)))
                          (if (and rnext_1185 (> rnext_1185 rcur_1183))
                              (rloop_1182 rnext_1185 (cons (parse-ctx-res-val ctx) racc_1184))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_1184)) rcur_1183))))))
                #f))))
      (if sp_1180
          (let ((sv_1181 (parse-ctx-res-val ctx)))
            (let ((sp_1188 (peg-ds:lit1 ctx sp_1180 #\= "=" "'='")))
                (if sp_1188
                    (let ((sv_1189 (parse-ctx-res-val ctx)))
                      (let ((sp_1190 (c99ds-ws ctx env sp_1188)))
                          (if sp_1190
                              (let ((sv_1191 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1181 sv_1189 sv_1191))
                                    sp_1190))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1192
          (c99ds-decorate-rule 'designation ctx env pos rdec_1192 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: designator [memo]
(define (c99ds-designator ctx env pos)
  (peg-ds:rule-memo ctx 'designator pos
    (lambda ()
      (let ((rdec_1211 (or
      (let ((sp_1193 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1193
              (let ((sv_1194 (parse-ctx-res-val ctx)))
                (let ((sp_1195 (c99ds-ws ctx env sp_1193)))
                    (if sp_1195
                        (let ((sv_1196 (parse-ctx-res-val ctx)))
                          (let ((sp_1197 (c99ds-constant_expr ctx env sp_1195)))
                              (if sp_1197
                                  (let ((sv_1198 (parse-ctx-res-val ctx)))
                                    (let ((sp_1199 (peg-ds:lit1 ctx sp_1197 #\] "]" "']'")))
                                        (if sp_1199
                                            (let ((sv_1200 (parse-ctx-res-val ctx)))
                                              (let ((sp_1201 (c99ds-ws ctx env sp_1199)))
                                                  (if sp_1201
                                                      (let ((sv_1202 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1194 sv_1196 sv_1198 sv_1200 sv_1202))
                                                            sp_1201))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1203 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1203
              (let ((sv_1204 (parse-ctx-res-val ctx)))
                (let ((sp_1205 (c99ds-ws ctx env sp_1203)))
                    (if sp_1205
                        (let ((sv_1206 (parse-ctx-res-val ctx)))
                          (let ((sp_1207 (c99ds-identifier ctx env sp_1205)))
                              (if sp_1207
                                  (let ((sv_1208 (parse-ctx-res-val ctx)))
                                    (let ((sp_1209 (c99ds-ws ctx env sp_1207)))
                                        (if sp_1209
                                            (let ((sv_1210 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1204 sv_1206 sv_1208 sv_1210))
                                                  sp_1209))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1211
          (c99ds-decorate-rule 'designator ctx env pos rdec_1211 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: stmt [memo]
(define (c99ds-stmt ctx env pos)
  (peg-ds:rule-memo ctx 'stmt pos
    (lambda ()
      (or
      (c99ds-labeled_stmt ctx env pos)
      (c99ds-compound_stmt ctx env pos)
      (c99ds-selection_stmt ctx env pos)
      (c99ds-iteration_stmt ctx env pos)
      (c99ds-jump_stmt ctx env pos)
      (c99ds-asm_stmt ctx env pos)
      (c99ds-expr_stmt ctx env pos)))))

;;; Rule: asm_qual [bare]
(define (c99ds-asm_qual ctx env pos)
  (let ((sp_1212 (or
            (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
            (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
            (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'")
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'")
            (peg-ds:lit ctx pos "goto" 4 #\g "'goto'"))))
      (if sp_1212
          (let ((sv_1213 (parse-ctx-res-val ctx)))
            (let ((sp_1214 (let ((serr_1216 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1217 (c99ds-ident_cont ctx env sp_1212)))
                        (parse-ctx-suppress-err?-set! ctx serr_1216)
                        (if pred_1217
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1212))))))
                (if sp_1214
                    (let ((sv_1215 (parse-ctx-res-val ctx)))
                      (let ((sp_1218 (c99ds-ws ctx env sp_1214)))
                          (if sp_1218
                              (let ((sv_1219 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1213 sv_1215 sv_1219))
                                    sp_1218))
                              #f)))
                    #f)))
          #f)))

;;; Rule: asm_goto_labels [memo]
(define (c99ds-asm_goto_labels ctx env pos)
  (peg-ds:rule-memo ctx 'asm_goto_labels pos
    (lambda ()
      (let ((sp_1220 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1220
          (let ((sv_1221 (parse-ctx-res-val ctx)))
            (let ((sp_1222 (c99ds-ws ctx env sp_1220)))
                (if sp_1222
                    (let ((sv_1223 (parse-ctx-res-val ctx)))
                      (let ((sp_1224 (let ((opt_1226 (let ((sp_1227 (c99ds-identifier ctx env sp_1222)))
                                      (if sp_1227
                                          (let ((sv_1228 (parse-ctx-res-val ctx)))
                                            (let ((sp_1229 (c99ds-ws ctx env sp_1227)))
                                                (if sp_1229
                                                    (let ((sv_1230 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1231 (let rloop_1233 ((rcur_1234 sp_1229) (racc_1235 '()))
                                                                (let ((rnext_1236 (let ((sp_1237 (peg-ds:lit1 ctx rcur_1234 #\, "," "','")))
                                                                      (if sp_1237
                                                                          (let ((sv_1238 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1239 (c99ds-ws ctx env sp_1237)))
                                                                                (if sp_1239
                                                                                    (let ((sv_1240 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1241 (c99ds-identifier ctx env sp_1239)))
                                                                                          (if sp_1241
                                                                                              (let ((sv_1242 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1243 (c99ds-ws ctx env sp_1241)))
                                                                                                    (if sp_1243
                                                                                                        (let ((sv_1244 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1238 sv_1240 sv_1242 sv_1244))
                                                                                                              sp_1243))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f))))
                                                                  (if (and rnext_1236 (> rnext_1236 rcur_1234))
                                                                      (rloop_1233 rnext_1236 (cons (parse-ctx-res-val ctx) racc_1235))
                                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1235)) rcur_1234))))))
                                                          (if sp_1231
                                                              (let ((sv_1232 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_1228 sv_1230 sv_1232))
                                                                    sp_1231))
                                                              #f)))
                                                    #f)))
                                          #f))))
                                (if opt_1226
                                    opt_1226
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1222)))))
                          (if sp_1224
                              (let ((sv_1225 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1221 sv_1223 sv_1225))
                                    sp_1224))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: asm_stmt [memo]
(define (c99ds-asm_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'asm_stmt pos
    (lambda ()
      (let ((rdec_1285 (let ((sp_1245 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_1245
          (let ((sv_1246 (parse-ctx-res-val ctx)))
            (let ((sp_1247 (let ((serr_1249 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1250 (c99ds-ident_cont ctx env sp_1245)))
                        (parse-ctx-suppress-err?-set! ctx serr_1249)
                        (if pred_1250
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1245))))))
                (if sp_1247
                    (let ((sv_1248 (parse-ctx-res-val ctx)))
                      (let ((sp_1251 (c99ds-ws ctx env sp_1247)))
                          (if sp_1251
                              (let ((sv_1252 (parse-ctx-res-val ctx)))
                                (let ((sp_1253 (let rloop_1255 ((rcur_1256 sp_1251) (racc_1257 '()))
                                          (let ((rnext_1258 (c99ds-asm_qual ctx env rcur_1256)))
                                            (if (and rnext_1258 (> rnext_1258 rcur_1256))
                                                (rloop_1255 rnext_1258 (cons (parse-ctx-res-val ctx) racc_1257))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1257)) rcur_1256))))))
                                    (if sp_1253
                                        (let ((sv_1254 (parse-ctx-res-val ctx)))
                                          (let ((sp_1259 (peg-ds:lit1 ctx sp_1253 #\( "(" "'('")))
                                              (if sp_1259
                                                  (let ((sv_1260 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1261 (c99ds-ws ctx env sp_1259)))
                                                        (if sp_1261
                                                            (let ((sv_1262 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1263 (c99ds-asm_template ctx env sp_1261)))
                                                                  (if sp_1263
                                                                      (let ((sv_1264 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1265 (let ((opt_1267 (c99ds-asm_outputs ctx env sp_1263)))
                                                                                  (if opt_1267
                                                                                      opt_1267
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1263)))))
                                                                            (if sp_1265
                                                                                (let ((sv_1266 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1268 (let ((opt_1270 (c99ds-asm_inputs ctx env sp_1265)))
                                                                                            (if opt_1270
                                                                                                opt_1270
                                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1265)))))
                                                                                      (if sp_1268
                                                                                          (let ((sv_1269 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1271 (let ((opt_1273 (c99ds-asm_clobbers ctx env sp_1268)))
                                                                                                      (if opt_1273
                                                                                                          opt_1273
                                                                                                          (begin (parse-ctx-res-val-set! ctx #f) sp_1268)))))
                                                                                                (if sp_1271
                                                                                                    (let ((sv_1272 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1274 (let ((opt_1276 (c99ds-asm_goto_labels ctx env sp_1271)))
                                                                                                                (if opt_1276
                                                                                                                    opt_1276
                                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1271)))))
                                                                                                          (if sp_1274
                                                                                                              (let ((sv_1275 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_1277 (peg-ds:lit1 ctx sp_1274 #\) ")" "')'")))
                                                                                                                    (if sp_1277
                                                                                                                        (let ((sv_1278 (parse-ctx-res-val ctx)))
                                                                                                                          (let ((sp_1279 (c99ds-ws ctx env sp_1277)))
                                                                                                                              (if sp_1279
                                                                                                                                  (let ((sv_1280 (parse-ctx-res-val ctx)))
                                                                                                                                    (let ((sp_1281 (peg-ds:lit1 ctx sp_1279 #\; ";" "';'")))
                                                                                                                                        (if sp_1281
                                                                                                                                            (let ((sv_1282 (parse-ctx-res-val ctx)))
                                                                                                                                              (let ((sp_1283 (c99ds-ws ctx env sp_1281)))
                                                                                                                                                  (if sp_1283
                                                                                                                                                      (let ((sv_1284 (parse-ctx-res-val ctx)))
                                                                                                                                                        (begin
                                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1246 sv_1248 sv_1252 sv_1254 sv_1260 sv_1262 sv_1264 sv_1266 sv_1269 sv_1272 sv_1275 sv_1278 sv_1280 sv_1282 sv_1284))
                                                                                                                                                            sp_1283))
                                                                                                                                                      #f)))
                                                                                                                                            #f)))
                                                                                                                                  #f)))
                                                                                                                        #f)))
                                                                                                              #f)))
                                                                                                    #f)))
                                                                                          #f)))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1285
          (c99ds-decorate-rule 'asm_stmt ctx env pos rdec_1285 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_template [memo]
(define (c99ds-asm_template ctx env pos)
  (peg-ds:rule-memo ctx 'asm_template pos
    (lambda ()
      (let ((rdec_1300 (let ((rp1_1290 (let ((sp_1292 (c99ds-string_literal ctx env pos)))
            (if sp_1292
                (let ((sv_1293 (parse-ctx-res-val ctx)))
                  (let ((sp_1294 (c99ds-ws ctx env sp_1292)))
                      (if sp_1294
                          (let ((sv_1295 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_1293 sv_1295))
                                sp_1294))
                          #f)))
                #f))))
      (if rp1_1290
          (let ((rv1_1291 (parse-ctx-res-val ctx)))
            (if (<= rp1_1290 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_1291)) rp1_1290)
                (let rloop_1286 ((rcur_1287 rp1_1290) (racc_1288 (list rv1_1291)))
                  (let ((rnext_1289 (let ((sp_1296 (c99ds-string_literal ctx env rcur_1287)))
                    (if sp_1296
                        (let ((sv_1297 (parse-ctx-res-val ctx)))
                          (let ((sp_1298 (c99ds-ws ctx env sp_1296)))
                              (if sp_1298
                                  (let ((sv_1299 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_1297 sv_1299))
                                        sp_1298))
                                  #f)))
                        #f))))
                    (if (and rnext_1289 (> rnext_1289 rcur_1287))
                        (rloop_1286 rnext_1289 (cons (parse-ctx-res-val ctx) racc_1288))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_1288)) rcur_1287))))))
          #f))))
      (if rdec_1300
          (c99ds-decorate-rule 'asm_template ctx env pos rdec_1300 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_outputs [memo]
(define (c99ds-asm_outputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_outputs pos
    (lambda ()
      (let ((rdec_1308 (let ((sp_1301 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1301
          (let ((sv_1302 (parse-ctx-res-val ctx)))
            (let ((sp_1303 (c99ds-ws ctx env sp_1301)))
                (if sp_1303
                    (let ((sv_1304 (parse-ctx-res-val ctx)))
                      (let ((sp_1305 (let ((opt_1307 (c99ds-asm_operand_list ctx env sp_1303)))
                                (if opt_1307
                                    opt_1307
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1303)))))
                          (if sp_1305
                              (let ((sv_1306 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1302 sv_1304 sv_1306))
                                    sp_1305))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1308
          (c99ds-decorate-rule 'asm_outputs ctx env pos rdec_1308 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_inputs [memo]
(define (c99ds-asm_inputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_inputs pos
    (lambda ()
      (let ((rdec_1316 (let ((sp_1309 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1309
          (let ((sv_1310 (parse-ctx-res-val ctx)))
            (let ((sp_1311 (c99ds-ws ctx env sp_1309)))
                (if sp_1311
                    (let ((sv_1312 (parse-ctx-res-val ctx)))
                      (let ((sp_1313 (let ((opt_1315 (c99ds-asm_operand_list ctx env sp_1311)))
                                (if opt_1315
                                    opt_1315
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1311)))))
                          (if sp_1313
                              (let ((sv_1314 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1310 sv_1312 sv_1314))
                                    sp_1313))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1316
          (c99ds-decorate-rule 'asm_inputs ctx env pos rdec_1316 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobbers [memo]
(define (c99ds-asm_clobbers ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobbers pos
    (lambda ()
      (let ((rdec_1324 (let ((sp_1317 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1317
          (let ((sv_1318 (parse-ctx-res-val ctx)))
            (let ((sp_1319 (c99ds-ws ctx env sp_1317)))
                (if sp_1319
                    (let ((sv_1320 (parse-ctx-res-val ctx)))
                      (let ((sp_1321 (let ((opt_1323 (c99ds-asm_clobber_list ctx env sp_1319)))
                                (if opt_1323
                                    opt_1323
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1319)))))
                          (if sp_1321
                              (let ((sv_1322 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1318 sv_1320 sv_1322))
                                    sp_1321))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1324
          (c99ds-decorate-rule 'asm_clobbers ctx env pos rdec_1324 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand_list [memo]
(define (c99ds-asm_operand_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand_list pos
    (lambda ()
      (let ((rdec_1341 (let ((sp_1325 (let ((np_1327 (c99ds-asm_operand ctx env pos)))
            (if np_1327
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1327)
                #f))))
      (if sp_1325
          (let ((sv_1326 (parse-ctx-res-val ctx)))
            (let ((sp_1328 (let ((np_1330 (let rloop_1331 ((rcur_1332 sp_1325) (racc_1333 '()))
                            (let ((rnext_1334 (let ((sp_1335 (peg-ds:lit1 ctx rcur_1332 #\, "," "','")))
                                  (if sp_1335
                                      (let ((sv_1336 (parse-ctx-res-val ctx)))
                                        (let ((sp_1337 (c99ds-ws ctx env sp_1335)))
                                            (if sp_1337
                                                (let ((sv_1338 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1339 (c99ds-asm_operand ctx env sp_1337)))
                                                      (if sp_1339
                                                          (let ((sv_1340 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1336 sv_1338 sv_1340))
                                                                sp_1339))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1334 (> rnext_1334 rcur_1332))
                                  (rloop_1331 rnext_1334 (cons (parse-ctx-res-val ctx) racc_1333))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1333)) rcur_1332))))))
                      (if np_1330
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1330)
                          #f))))
                (if sp_1328
                    (let ((sv_1329 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1326 sv_1329))
                          sp_1328))
                    #f)))
          #f))))
      (if rdec_1341
          (c99ds-decorate-rule 'asm_operand_list ctx env pos rdec_1341 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand [memo]
(define (c99ds-asm_operand ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand pos
    (lambda ()
      (let ((rdec_1369 (let ((sp_1342 (let ((opt_1344 (let ((sp_1345 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
                  (if sp_1345
                      (let ((sv_1346 (parse-ctx-res-val ctx)))
                        (let ((sp_1347 (c99ds-ws ctx env sp_1345)))
                            (if sp_1347
                                (let ((sv_1348 (parse-ctx-res-val ctx)))
                                  (let ((sp_1349 (c99ds-identifier ctx env sp_1347)))
                                      (if sp_1349
                                          (let ((sv_1350 (parse-ctx-res-val ctx)))
                                            (let ((sp_1351 (c99ds-ws ctx env sp_1349)))
                                                (if sp_1351
                                                    (let ((sv_1352 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1353 (peg-ds:lit1 ctx sp_1351 #\] "]" "']'")))
                                                          (if sp_1353
                                                              (let ((sv_1354 (parse-ctx-res-val ctx)))
                                                                (let ((sp_1355 (c99ds-ws ctx env sp_1353)))
                                                                    (if sp_1355
                                                                        (let ((sv_1356 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_1346 sv_1348 sv_1350 sv_1352 sv_1354 sv_1356))
                                                                              sp_1355))
                                                                        #f)))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f)))
                      #f))))
            (if opt_1344
                opt_1344
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1342
          (let ((sv_1343 (parse-ctx-res-val ctx)))
            (let ((sp_1357 (c99ds-asm_template ctx env sp_1342)))
                (if sp_1357
                    (let ((sv_1358 (parse-ctx-res-val ctx)))
                      (let ((sp_1359 (peg-ds:lit1 ctx sp_1357 #\( "(" "'('")))
                          (if sp_1359
                              (let ((sv_1360 (parse-ctx-res-val ctx)))
                                (let ((sp_1361 (c99ds-ws ctx env sp_1359)))
                                    (if sp_1361
                                        (let ((sv_1362 (parse-ctx-res-val ctx)))
                                          (let ((sp_1363 (c99ds-expr ctx env sp_1361)))
                                              (if sp_1363
                                                  (let ((sv_1364 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1365 (peg-ds:lit1 ctx sp_1363 #\) ")" "')'")))
                                                        (if sp_1365
                                                            (let ((sv_1366 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1367 (c99ds-ws ctx env sp_1365)))
                                                                  (if sp_1367
                                                                      (let ((sv_1368 (parse-ctx-res-val ctx)))
                                                                        (begin
                                                                            (parse-ctx-res-val-set! ctx (list sv_1343 sv_1358 sv_1360 sv_1362 sv_1364 sv_1366 sv_1368))
                                                                            sp_1367))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1369
          (c99ds-decorate-rule 'asm_operand ctx env pos rdec_1369 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobber_list [memo]
(define (c99ds-asm_clobber_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobber_list pos
    (lambda ()
      (let ((rdec_1386 (let ((sp_1370 (let ((np_1372 (c99ds-asm_template ctx env pos)))
            (if np_1372
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1372)
                #f))))
      (if sp_1370
          (let ((sv_1371 (parse-ctx-res-val ctx)))
            (let ((sp_1373 (let ((np_1375 (let rloop_1376 ((rcur_1377 sp_1370) (racc_1378 '()))
                            (let ((rnext_1379 (let ((sp_1380 (peg-ds:lit1 ctx rcur_1377 #\, "," "','")))
                                  (if sp_1380
                                      (let ((sv_1381 (parse-ctx-res-val ctx)))
                                        (let ((sp_1382 (c99ds-ws ctx env sp_1380)))
                                            (if sp_1382
                                                (let ((sv_1383 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1384 (c99ds-asm_template ctx env sp_1382)))
                                                      (if sp_1384
                                                          (let ((sv_1385 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1381 sv_1383 sv_1385))
                                                                sp_1384))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1379 (> rnext_1379 rcur_1377))
                                  (rloop_1376 rnext_1379 (cons (parse-ctx-res-val ctx) racc_1378))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1378)) rcur_1377))))))
                      (if np_1375
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1375)
                          #f))))
                (if sp_1373
                    (let ((sv_1374 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1371 sv_1374))
                          sp_1373))
                    #f)))
          #f))))
      (if rdec_1386
          (c99ds-decorate-rule 'asm_clobber_list ctx env pos rdec_1386 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: labeled_stmt [memo]
(define (c99ds-labeled_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'labeled_stmt pos
    (lambda ()
      (let ((rdec_1427 (or
      (let ((sp_1387 (peg-ds:lit ctx pos "case" 4 #\c "'case'")))
          (if sp_1387
              (let ((sv_1388 (parse-ctx-res-val ctx)))
                (let ((sp_1389 (let ((serr_1391 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1392 (c99ds-ident_cont ctx env sp_1387)))
                            (parse-ctx-suppress-err?-set! ctx serr_1391)
                            (if pred_1392
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1387))))))
                    (if sp_1389
                        (let ((sv_1390 (parse-ctx-res-val ctx)))
                          (let ((sp_1393 (c99ds-ws ctx env sp_1389)))
                              (if sp_1393
                                  (let ((sv_1394 (parse-ctx-res-val ctx)))
                                    (let ((sp_1395 (c99ds-constant_expr ctx env sp_1393)))
                                        (if sp_1395
                                            (let ((sv_1396 (parse-ctx-res-val ctx)))
                                              (let ((sp_1397 (peg-ds:lit1 ctx sp_1395 #\: ":" "':'")))
                                                  (if sp_1397
                                                      (let ((sv_1398 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1399 (c99ds-ws ctx env sp_1397)))
                                                            (if sp_1399
                                                                (let ((sv_1400 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1401 (c99ds-stmt ctx env sp_1399)))
                                                                      (if sp_1401
                                                                          (let ((sv_1402 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1388 sv_1390 sv_1394 sv_1396 sv_1398 sv_1400 sv_1402))
                                                                                sp_1401))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1403 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1403
              (let ((sv_1404 (parse-ctx-res-val ctx)))
                (let ((sp_1405 (let ((serr_1407 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1408 (c99ds-ident_cont ctx env sp_1403)))
                            (parse-ctx-suppress-err?-set! ctx serr_1407)
                            (if pred_1408
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1403))))))
                    (if sp_1405
                        (let ((sv_1406 (parse-ctx-res-val ctx)))
                          (let ((sp_1409 (c99ds-ws ctx env sp_1405)))
                              (if sp_1409
                                  (let ((sv_1410 (parse-ctx-res-val ctx)))
                                    (let ((sp_1411 (peg-ds:lit1 ctx sp_1409 #\: ":" "':'")))
                                        (if sp_1411
                                            (let ((sv_1412 (parse-ctx-res-val ctx)))
                                              (let ((sp_1413 (c99ds-ws ctx env sp_1411)))
                                                  (if sp_1413
                                                      (let ((sv_1414 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1415 (c99ds-stmt ctx env sp_1413)))
                                                            (if sp_1415
                                                                (let ((sv_1416 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1404 sv_1406 sv_1410 sv_1412 sv_1414 sv_1416))
                                                                      sp_1415))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1417 (c99ds-identifier ctx env pos)))
          (if sp_1417
              (let ((sv_1418 (parse-ctx-res-val ctx)))
                (let ((sp_1419 (c99ds-ws ctx env sp_1417)))
                    (if sp_1419
                        (let ((sv_1420 (parse-ctx-res-val ctx)))
                          (let ((sp_1421 (peg-ds:lit1 ctx sp_1419 #\: ":" "':'")))
                              (if sp_1421
                                  (let ((sv_1422 (parse-ctx-res-val ctx)))
                                    (let ((sp_1423 (c99ds-ws ctx env sp_1421)))
                                        (if sp_1423
                                            (let ((sv_1424 (parse-ctx-res-val ctx)))
                                              (let ((sp_1425 (c99ds-stmt ctx env sp_1423)))
                                                  (if sp_1425
                                                      (let ((sv_1426 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1418 sv_1420 sv_1422 sv_1424 sv_1426))
                                                            sp_1425))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1427
          (c99ds-decorate-rule 'labeled_stmt ctx env pos rdec_1427 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: compound_stmt [bare]
(define (c99ds-compound_stmt ctx env pos)
  (c99ds-override-compound-stmt ctx env pos))

;;; Rule: block_item [bare]
(define (c99ds-block_item ctx env pos)
  (c99ds-stmt_or_decl ctx env pos))

;;; Rule: stmt_or_decl [bare]
(define (c99ds-stmt_or_decl ctx env pos)
  (c99ds-override-stmt-or-decl ctx env pos))

;;; Rule: expr_stmt [bare]
(define (c99ds-expr_stmt ctx env pos)
  (c99ds-override-expr-stmt ctx env pos))

;;; Rule: selection_stmt [memo]
(define (c99ds-selection_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'selection_stmt pos
    (lambda ()
      (let ((rdec_1481 (or
      (let ((sp_1428 (peg-ds:lit ctx pos "if" 2 #\i "'if'")))
          (if sp_1428
              (let ((sv_1429 (parse-ctx-res-val ctx)))
                (let ((sp_1430 (let ((serr_1432 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1433 (c99ds-ident_cont ctx env sp_1428)))
                            (parse-ctx-suppress-err?-set! ctx serr_1432)
                            (if pred_1433
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1428))))))
                    (if sp_1430
                        (let ((sv_1431 (parse-ctx-res-val ctx)))
                          (let ((sp_1434 (c99ds-ws ctx env sp_1430)))
                              (if sp_1434
                                  (let ((sv_1435 (parse-ctx-res-val ctx)))
                                    (let ((sp_1436 (peg-ds:lit1 ctx sp_1434 #\( "(" "'('")))
                                        (if sp_1436
                                            (let ((sv_1437 (parse-ctx-res-val ctx)))
                                              (let ((sp_1438 (c99ds-ws ctx env sp_1436)))
                                                  (if sp_1438
                                                      (let ((sv_1439 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1440 (c99ds-expr ctx env sp_1438)))
                                                            (if sp_1440
                                                                (let ((sv_1441 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1442 (peg-ds:lit1 ctx sp_1440 #\) ")" "')'")))
                                                                      (if sp_1442
                                                                          (let ((sv_1443 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1444 (c99ds-ws ctx env sp_1442)))
                                                                                (if sp_1444
                                                                                    (let ((sv_1445 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1446 (c99ds-stmt ctx env sp_1444)))
                                                                                          (if sp_1446
                                                                                              (let ((sv_1447 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1448 (let ((opt_1450 (let ((sp_1451 (peg-ds:lit ctx sp_1446 "else" 4 #\e "'else'")))
                                                                                                                (if sp_1451
                                                                                                                    (let ((sv_1452 (parse-ctx-res-val ctx)))
                                                                                                                      (let ((sp_1453 (let ((serr_1455 (parse-ctx-suppress-err? ctx)))
                                                                                                                                (parse-ctx-suppress-err?-set! ctx #t)
                                                                                                                                (let ((pred_1456 (c99ds-ident_cont ctx env sp_1451)))
                                                                                                                                  (parse-ctx-suppress-err?-set! ctx serr_1455)
                                                                                                                                  (if pred_1456
                                                                                                                                      #f
                                                                                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1451))))))
                                                                                                                          (if sp_1453
                                                                                                                              (let ((sv_1454 (parse-ctx-res-val ctx)))
                                                                                                                                (let ((sp_1457 (c99ds-ws ctx env sp_1453)))
                                                                                                                                    (if sp_1457
                                                                                                                                        (let ((sv_1458 (parse-ctx-res-val ctx)))
                                                                                                                                          (let ((sp_1459 (c99ds-stmt ctx env sp_1457)))
                                                                                                                                              (if sp_1459
                                                                                                                                                  (let ((sv_1460 (parse-ctx-res-val ctx)))
                                                                                                                                                    (begin
                                                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_1452 sv_1454 sv_1458 sv_1460))
                                                                                                                                                        sp_1459))
                                                                                                                                                  #f)))
                                                                                                                                        #f)))
                                                                                                                              #f)))
                                                                                                                    #f))))
                                                                                                          (if opt_1450
                                                                                                              opt_1450
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1446)))))
                                                                                                    (if sp_1448
                                                                                                        (let ((sv_1449 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1429 sv_1431 sv_1435 sv_1437 sv_1439 sv_1441 sv_1443 sv_1445 sv_1447 sv_1449))
                                                                                                              sp_1448))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1461 (peg-ds:lit ctx pos "switch" 6 #\s "'switch'")))
          (if sp_1461
              (let ((sv_1462 (parse-ctx-res-val ctx)))
                (let ((sp_1463 (let ((serr_1465 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1466 (c99ds-ident_cont ctx env sp_1461)))
                            (parse-ctx-suppress-err?-set! ctx serr_1465)
                            (if pred_1466
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1461))))))
                    (if sp_1463
                        (let ((sv_1464 (parse-ctx-res-val ctx)))
                          (let ((sp_1467 (c99ds-ws ctx env sp_1463)))
                              (if sp_1467
                                  (let ((sv_1468 (parse-ctx-res-val ctx)))
                                    (let ((sp_1469 (peg-ds:lit1 ctx sp_1467 #\( "(" "'('")))
                                        (if sp_1469
                                            (let ((sv_1470 (parse-ctx-res-val ctx)))
                                              (let ((sp_1471 (c99ds-ws ctx env sp_1469)))
                                                  (if sp_1471
                                                      (let ((sv_1472 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1473 (c99ds-expr ctx env sp_1471)))
                                                            (if sp_1473
                                                                (let ((sv_1474 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1475 (peg-ds:lit1 ctx sp_1473 #\) ")" "')'")))
                                                                      (if sp_1475
                                                                          (let ((sv_1476 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1477 (c99ds-ws ctx env sp_1475)))
                                                                                (if sp_1477
                                                                                    (let ((sv_1478 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1479 (c99ds-stmt ctx env sp_1477)))
                                                                                          (if sp_1479
                                                                                              (let ((sv_1480 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1462 sv_1464 sv_1468 sv_1470 sv_1472 sv_1474 sv_1476 sv_1478 sv_1480))
                                                                                                    sp_1479))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1481
          (c99ds-decorate-rule 'selection_stmt ctx env pos rdec_1481 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: iteration_stmt [memo]
(define (c99ds-iteration_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'iteration_stmt pos
    (lambda ()
      (let ((rdec_1571 (or
      (let ((sp_1482 (peg-ds:lit ctx pos "while" 5 #\w "'while'")))
          (if sp_1482
              (let ((sv_1483 (parse-ctx-res-val ctx)))
                (let ((sp_1484 (let ((serr_1486 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1487 (c99ds-ident_cont ctx env sp_1482)))
                            (parse-ctx-suppress-err?-set! ctx serr_1486)
                            (if pred_1487
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1482))))))
                    (if sp_1484
                        (let ((sv_1485 (parse-ctx-res-val ctx)))
                          (let ((sp_1488 (c99ds-ws ctx env sp_1484)))
                              (if sp_1488
                                  (let ((sv_1489 (parse-ctx-res-val ctx)))
                                    (let ((sp_1490 (peg-ds:lit1 ctx sp_1488 #\( "(" "'('")))
                                        (if sp_1490
                                            (let ((sv_1491 (parse-ctx-res-val ctx)))
                                              (let ((sp_1492 (c99ds-ws ctx env sp_1490)))
                                                  (if sp_1492
                                                      (let ((sv_1493 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1494 (c99ds-expr ctx env sp_1492)))
                                                            (if sp_1494
                                                                (let ((sv_1495 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1496 (peg-ds:lit1 ctx sp_1494 #\) ")" "')'")))
                                                                      (if sp_1496
                                                                          (let ((sv_1497 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1498 (c99ds-ws ctx env sp_1496)))
                                                                                (if sp_1498
                                                                                    (let ((sv_1499 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1500 (c99ds-stmt ctx env sp_1498)))
                                                                                          (if sp_1500
                                                                                              (let ((sv_1501 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1483 sv_1485 sv_1489 sv_1491 sv_1493 sv_1495 sv_1497 sv_1499 sv_1501))
                                                                                                    sp_1500))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1502 (peg-ds:lit ctx pos "do" 2 #\d "'do'")))
          (if sp_1502
              (let ((sv_1503 (parse-ctx-res-val ctx)))
                (let ((sp_1504 (let ((serr_1506 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1507 (c99ds-ident_cont ctx env sp_1502)))
                            (parse-ctx-suppress-err?-set! ctx serr_1506)
                            (if pred_1507
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1502))))))
                    (if sp_1504
                        (let ((sv_1505 (parse-ctx-res-val ctx)))
                          (let ((sp_1508 (c99ds-ws ctx env sp_1504)))
                              (if sp_1508
                                  (let ((sv_1509 (parse-ctx-res-val ctx)))
                                    (let ((sp_1510 (c99ds-stmt ctx env sp_1508)))
                                        (if sp_1510
                                            (let ((sv_1511 (parse-ctx-res-val ctx)))
                                              (let ((sp_1512 (peg-ds:lit ctx sp_1510 "while" 5 #\w "'while'")))
                                                  (if sp_1512
                                                      (let ((sv_1513 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1514 (let ((serr_1516 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1517 (c99ds-ident_cont ctx env sp_1512)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1516)
                                                                    (if pred_1517
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1512))))))
                                                            (if sp_1514
                                                                (let ((sv_1515 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1518 (c99ds-ws ctx env sp_1514)))
                                                                      (if sp_1518
                                                                          (let ((sv_1519 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1520 (peg-ds:lit1 ctx sp_1518 #\( "(" "'('")))
                                                                                (if sp_1520
                                                                                    (let ((sv_1521 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1522 (c99ds-ws ctx env sp_1520)))
                                                                                          (if sp_1522
                                                                                              (let ((sv_1523 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1524 (c99ds-expr ctx env sp_1522)))
                                                                                                    (if sp_1524
                                                                                                        (let ((sv_1525 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1526 (peg-ds:lit1 ctx sp_1524 #\) ")" "')'")))
                                                                                                              (if sp_1526
                                                                                                                  (let ((sv_1527 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1528 (c99ds-ws ctx env sp_1526)))
                                                                                                                        (if sp_1528
                                                                                                                            (let ((sv_1529 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1530 (peg-ds:lit1 ctx sp_1528 #\; ";" "';'")))
                                                                                                                                  (if sp_1530
                                                                                                                                      (let ((sv_1531 (parse-ctx-res-val ctx)))
                                                                                                                                        (let ((sp_1532 (c99ds-ws ctx env sp_1530)))
                                                                                                                                            (if sp_1532
                                                                                                                                                (let ((sv_1533 (parse-ctx-res-val ctx)))
                                                                                                                                                  (begin
                                                                                                                                                      (parse-ctx-res-val-set! ctx (list sv_1503 sv_1505 sv_1509 sv_1511 sv_1513 sv_1515 sv_1519 sv_1521 sv_1523 sv_1525 sv_1527 sv_1529 sv_1531 sv_1533))
                                                                                                                                                      sp_1532))
                                                                                                                                                #f)))
                                                                                                                                      #f)))
                                                                                                                            #f)))
                                                                                                                  #f)))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1534 (peg-ds:lit ctx pos "for" 3 #\f "'for'")))
          (if sp_1534
              (let ((sv_1535 (parse-ctx-res-val ctx)))
                (let ((sp_1536 (let ((serr_1538 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1539 (c99ds-ident_cont ctx env sp_1534)))
                            (parse-ctx-suppress-err?-set! ctx serr_1538)
                            (if pred_1539
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1534))))))
                    (if sp_1536
                        (let ((sv_1537 (parse-ctx-res-val ctx)))
                          (let ((sp_1540 (c99ds-ws ctx env sp_1536)))
                              (if sp_1540
                                  (let ((sv_1541 (parse-ctx-res-val ctx)))
                                    (let ((sp_1542 (peg-ds:lit1 ctx sp_1540 #\( "(" "'('")))
                                        (if sp_1542
                                            (let ((sv_1543 (parse-ctx-res-val ctx)))
                                              (let ((sp_1544 (c99ds-ws ctx env sp_1542)))
                                                  (if sp_1544
                                                      (let ((sv_1545 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1546 (or
                                                                  (c99ds-declaration ctx env sp_1544)
                                                                  (let ((sp_1548 (let ((opt_1550 (c99ds-expr ctx env sp_1544)))
                                                                            (if opt_1550
                                                                                opt_1550
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1544)))))
                                                                      (if sp_1548
                                                                          (let ((sv_1549 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1551 (peg-ds:lit1 ctx sp_1548 #\; ";" "';'")))
                                                                                (if sp_1551
                                                                                    (let ((sv_1552 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1553 (c99ds-ws ctx env sp_1551)))
                                                                                          (if sp_1553
                                                                                              (let ((sv_1554 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1549 sv_1552 sv_1554))
                                                                                                    sp_1553))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))))
                                                            (if sp_1546
                                                                (let ((sv_1547 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1555 (let ((opt_1557 (c99ds-expr ctx env sp_1546)))
                                                                            (if opt_1557
                                                                                opt_1557
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1546)))))
                                                                      (if sp_1555
                                                                          (let ((sv_1556 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1558 (peg-ds:lit1 ctx sp_1555 #\; ";" "';'")))
                                                                                (if sp_1558
                                                                                    (let ((sv_1559 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1560 (c99ds-ws ctx env sp_1558)))
                                                                                          (if sp_1560
                                                                                              (let ((sv_1561 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1562 (let ((opt_1564 (c99ds-expr ctx env sp_1560)))
                                                                                                          (if opt_1564
                                                                                                              opt_1564
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1560)))))
                                                                                                    (if sp_1562
                                                                                                        (let ((sv_1563 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1565 (peg-ds:lit1 ctx sp_1562 #\) ")" "')'")))
                                                                                                              (if sp_1565
                                                                                                                  (let ((sv_1566 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1567 (c99ds-ws ctx env sp_1565)))
                                                                                                                        (if sp_1567
                                                                                                                            (let ((sv_1568 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1569 (c99ds-stmt ctx env sp_1567)))
                                                                                                                                  (if sp_1569
                                                                                                                                      (let ((sv_1570 (parse-ctx-res-val ctx)))
                                                                                                                                        (begin
                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1535 sv_1537 sv_1541 sv_1543 sv_1545 sv_1547 sv_1556 sv_1559 sv_1561 sv_1563 sv_1566 sv_1568 sv_1570))
                                                                                                                                            sp_1569))
                                                                                                                                      #f)))
                                                                                                                            #f)))
                                                                                                                  #f)))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1571
          (c99ds-decorate-rule 'iteration_stmt ctx env pos rdec_1571 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: jump_stmt [memo]
(define (c99ds-jump_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'jump_stmt pos
    (lambda ()
      (let ((rdec_1645 (or
      (let ((sp_1572 (peg-ds:lit ctx pos "goto" 4 #\g "'goto'")))
          (if sp_1572
              (let ((sv_1573 (parse-ctx-res-val ctx)))
                (let ((sp_1574 (let ((serr_1576 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1577 (c99ds-ident_cont ctx env sp_1572)))
                            (parse-ctx-suppress-err?-set! ctx serr_1576)
                            (if pred_1577
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1572))))))
                    (if sp_1574
                        (let ((sv_1575 (parse-ctx-res-val ctx)))
                          (let ((sp_1578 (c99ds-ws ctx env sp_1574)))
                              (if sp_1578
                                  (let ((sv_1579 (parse-ctx-res-val ctx)))
                                    (let ((sp_1580 (peg-ds:lit1 ctx sp_1578 #\* "*" "'*'")))
                                        (if sp_1580
                                            (let ((sv_1581 (parse-ctx-res-val ctx)))
                                              (let ((sp_1582 (c99ds-ws ctx env sp_1580)))
                                                  (if sp_1582
                                                      (let ((sv_1583 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1584 (c99ds-expr ctx env sp_1582)))
                                                            (if sp_1584
                                                                (let ((sv_1585 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1586 (peg-ds:lit1 ctx sp_1584 #\; ";" "';'")))
                                                                      (if sp_1586
                                                                          (let ((sv_1587 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1588 (c99ds-ws ctx env sp_1586)))
                                                                                (if sp_1588
                                                                                    (let ((sv_1589 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_1573 sv_1575 sv_1579 sv_1581 sv_1583 sv_1585 sv_1587 sv_1589))
                                                                                          sp_1588))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1590 (peg-ds:lit ctx pos "goto" 4 #\g "'goto'")))
          (if sp_1590
              (let ((sv_1591 (parse-ctx-res-val ctx)))
                (let ((sp_1592 (let ((serr_1594 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1595 (c99ds-ident_cont ctx env sp_1590)))
                            (parse-ctx-suppress-err?-set! ctx serr_1594)
                            (if pred_1595
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1590))))))
                    (if sp_1592
                        (let ((sv_1593 (parse-ctx-res-val ctx)))
                          (let ((sp_1596 (c99ds-ws ctx env sp_1592)))
                              (if sp_1596
                                  (let ((sv_1597 (parse-ctx-res-val ctx)))
                                    (let ((sp_1598 (c99ds-identifier ctx env sp_1596)))
                                        (if sp_1598
                                            (let ((sv_1599 (parse-ctx-res-val ctx)))
                                              (let ((sp_1600 (c99ds-ws ctx env sp_1598)))
                                                  (if sp_1600
                                                      (let ((sv_1601 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1602 (peg-ds:lit1 ctx sp_1600 #\; ";" "';'")))
                                                            (if sp_1602
                                                                (let ((sv_1603 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1604 (c99ds-ws ctx env sp_1602)))
                                                                      (if sp_1604
                                                                          (let ((sv_1605 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1591 sv_1593 sv_1597 sv_1599 sv_1601 sv_1603 sv_1605))
                                                                                sp_1604))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1606 (peg-ds:lit ctx pos "continue" 8 #\c "'continue'")))
          (if sp_1606
              (let ((sv_1607 (parse-ctx-res-val ctx)))
                (let ((sp_1608 (let ((serr_1610 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1611 (c99ds-ident_cont ctx env sp_1606)))
                            (parse-ctx-suppress-err?-set! ctx serr_1610)
                            (if pred_1611
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1606))))))
                    (if sp_1608
                        (let ((sv_1609 (parse-ctx-res-val ctx)))
                          (let ((sp_1612 (c99ds-ws ctx env sp_1608)))
                              (if sp_1612
                                  (let ((sv_1613 (parse-ctx-res-val ctx)))
                                    (let ((sp_1614 (peg-ds:lit1 ctx sp_1612 #\; ";" "';'")))
                                        (if sp_1614
                                            (let ((sv_1615 (parse-ctx-res-val ctx)))
                                              (let ((sp_1616 (c99ds-ws ctx env sp_1614)))
                                                  (if sp_1616
                                                      (let ((sv_1617 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1607 sv_1609 sv_1613 sv_1615 sv_1617))
                                                            sp_1616))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1618 (peg-ds:lit ctx pos "break" 5 #\b "'break'")))
          (if sp_1618
              (let ((sv_1619 (parse-ctx-res-val ctx)))
                (let ((sp_1620 (let ((serr_1622 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1623 (c99ds-ident_cont ctx env sp_1618)))
                            (parse-ctx-suppress-err?-set! ctx serr_1622)
                            (if pred_1623
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1618))))))
                    (if sp_1620
                        (let ((sv_1621 (parse-ctx-res-val ctx)))
                          (let ((sp_1624 (c99ds-ws ctx env sp_1620)))
                              (if sp_1624
                                  (let ((sv_1625 (parse-ctx-res-val ctx)))
                                    (let ((sp_1626 (peg-ds:lit1 ctx sp_1624 #\; ";" "';'")))
                                        (if sp_1626
                                            (let ((sv_1627 (parse-ctx-res-val ctx)))
                                              (let ((sp_1628 (c99ds-ws ctx env sp_1626)))
                                                  (if sp_1628
                                                      (let ((sv_1629 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1619 sv_1621 sv_1625 sv_1627 sv_1629))
                                                            sp_1628))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1630 (peg-ds:lit ctx pos "return" 6 #\r "'return'")))
          (if sp_1630
              (let ((sv_1631 (parse-ctx-res-val ctx)))
                (let ((sp_1632 (let ((serr_1634 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1635 (c99ds-ident_cont ctx env sp_1630)))
                            (parse-ctx-suppress-err?-set! ctx serr_1634)
                            (if pred_1635
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1630))))))
                    (if sp_1632
                        (let ((sv_1633 (parse-ctx-res-val ctx)))
                          (let ((sp_1636 (c99ds-ws ctx env sp_1632)))
                              (if sp_1636
                                  (let ((sv_1637 (parse-ctx-res-val ctx)))
                                    (let ((sp_1638 (let ((opt_1640 (c99ds-expr ctx env sp_1636)))
                                              (if opt_1640
                                                  opt_1640
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1636)))))
                                        (if sp_1638
                                            (let ((sv_1639 (parse-ctx-res-val ctx)))
                                              (let ((sp_1641 (peg-ds:lit1 ctx sp_1638 #\; ";" "';'")))
                                                  (if sp_1641
                                                      (let ((sv_1642 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1643 (c99ds-ws ctx env sp_1641)))
                                                            (if sp_1643
                                                                (let ((sv_1644 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1631 sv_1633 sv_1637 sv_1639 sv_1642 sv_1644))
                                                                      sp_1643))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1645
          (c99ds-decorate-rule 'jump_stmt ctx env pos rdec_1645 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: expr [bare]
(define (c99ds-expr ctx env pos)
  (c99ds-override-expr ctx env pos))

;;; Rule: assignment_expr [bare]
(define (c99ds-assignment_expr ctx env pos)
  (c99ds-override-assignment-expr ctx env pos))

;;; Rule: assignment_operator [bare]
(define (c99ds-assignment_operator ctx env pos)
  (let ((rdec_1652 (or
      (let ((sp_1646 (peg-ds:lit1 ctx pos #\= "=" "'='")))
          (if sp_1646
              (let ((sv_1647 (parse-ctx-res-val ctx)))
                (let ((sp_1648 (let ((serr_1650 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1651 (peg-ds:lit1 ctx sp_1646 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1650)
                            (if pred_1651
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1646))))))
                    (if sp_1648
                        (let ((sv_1649 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1647 sv_1649))
                              sp_1648))
                        #f)))
              #f))
      (peg-ds:lit ctx pos "*=" 2 #\* "'*='")
      (peg-ds:lit ctx pos "/=" 2 #\/ "'/='")
      (peg-ds:lit ctx pos "%=" 2 #\% "'%='")
      (peg-ds:lit ctx pos "+=" 2 #\+ "'+='")
      (peg-ds:lit ctx pos "-=" 2 #\- "'-='")
      (peg-ds:lit ctx pos "<<=" 3 #\< "'<<='")
      (peg-ds:lit ctx pos ">>=" 3 #\> "'>>='")
      (peg-ds:lit ctx pos "&=" 2 #\& "'&='")
      (peg-ds:lit ctx pos "^=" 2 #\^ "'^='")
      (peg-ds:lit ctx pos "|=" 2 #\| "'|='"))))
      (if rdec_1652
          (c99ds-decorate-rule 'assignment_operator ctx env pos rdec_1652 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: conditional_expr [bare]
(define (c99ds-conditional_expr ctx env pos)
  (c99ds-override-conditional-expr ctx env pos))

;;; Rule: constant_expr [bare]
(define (c99ds-constant_expr ctx env pos)
  (c99ds-conditional_expr ctx env pos))

;;; Rule: logical_or_expr [bare]
(define (c99ds-logical_or_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 1))

;;; Rule: logical_and_expr [bare]
(define (c99ds-logical_and_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 2))

;;; Rule: inclusive_or_expr [bare]
(define (c99ds-inclusive_or_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 3))

;;; Rule: exclusive_or_expr [bare]
(define (c99ds-exclusive_or_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 4))

;;; Rule: and_expr [bare]
(define (c99ds-and_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 5))

;;; Rule: equality_expr [bare]
(define (c99ds-equality_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 6))

;;; Rule: relational_expr [bare]
(define (c99ds-relational_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 7))

;;; Rule: shift_expr [bare]
(define (c99ds-shift_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 8))

;;; Rule: additive_expr [bare]
(define (c99ds-additive_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 9))

;;; Rule: multiplicative_expr [bare]
(define (c99ds-multiplicative_expr ctx env pos)
  (c99ds-pratt-binop ctx env pos 10))

;;; Rule: cast_expr [bare]
(define (c99ds-cast_expr ctx env pos)
  (c99ds-override-cast-expr ctx env pos))

;;; Rule: unary_expr [bare]
(define (c99ds-unary_expr ctx env pos)
  (c99ds-override-unary-expr ctx env pos))

;;; Rule: offsetof_member_designator [memo]
(define (c99ds-offsetof_member_designator ctx env pos)
  (peg-ds:rule-memo ctx 'offsetof_member_designator pos
    (lambda ()
      (let ((rdec_1663 (let ((sp_1653 (c99ds-identifier ctx env pos)))
      (if sp_1653
          (let ((sv_1654 (parse-ctx-res-val ctx)))
            (let ((sp_1655 (c99ds-ws ctx env sp_1653)))
                (if sp_1655
                    (let ((sv_1656 (parse-ctx-res-val ctx)))
                      (let ((sp_1657 (let rloop_1659 ((rcur_1660 sp_1655) (racc_1661 '()))
                                (let ((rnext_1662 (c99ds-offsetof_designator_suffix ctx env rcur_1660)))
                                  (if (and rnext_1662 (> rnext_1662 rcur_1660))
                                      (rloop_1659 rnext_1662 (cons (parse-ctx-res-val ctx) racc_1661))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1661)) rcur_1660))))))
                          (if sp_1657
                              (let ((sv_1658 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1654 sv_1656 sv_1658))
                                    sp_1657))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1663
          (c99ds-decorate-rule 'offsetof_member_designator ctx env pos rdec_1663 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: offsetof_designator_suffix [bare]
(define (c99ds-offsetof_designator_suffix ctx env pos)
  (let ((rdec_1682 (or
      (let ((sp_1664 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1664
              (let ((sv_1665 (parse-ctx-res-val ctx)))
                (let ((sp_1666 (c99ds-ws ctx env sp_1664)))
                    (if sp_1666
                        (let ((sv_1667 (parse-ctx-res-val ctx)))
                          (let ((sp_1668 (c99ds-identifier ctx env sp_1666)))
                              (if sp_1668
                                  (let ((sv_1669 (parse-ctx-res-val ctx)))
                                    (let ((sp_1670 (c99ds-ws ctx env sp_1668)))
                                        (if sp_1670
                                            (let ((sv_1671 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1665 sv_1667 sv_1669 sv_1671))
                                                  sp_1670))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1672 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1672
              (let ((sv_1673 (parse-ctx-res-val ctx)))
                (let ((sp_1674 (c99ds-ws ctx env sp_1672)))
                    (if sp_1674
                        (let ((sv_1675 (parse-ctx-res-val ctx)))
                          (let ((sp_1676 (c99ds-constant_expr ctx env sp_1674)))
                              (if sp_1676
                                  (let ((sv_1677 (parse-ctx-res-val ctx)))
                                    (let ((sp_1678 (peg-ds:lit1 ctx sp_1676 #\] "]" "']'")))
                                        (if sp_1678
                                            (let ((sv_1679 (parse-ctx-res-val ctx)))
                                              (let ((sp_1680 (c99ds-ws ctx env sp_1678)))
                                                  (if sp_1680
                                                      (let ((sv_1681 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1673 sv_1675 sv_1677 sv_1679 sv_1681))
                                                            sp_1680))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1682
          (c99ds-decorate-rule 'offsetof_designator_suffix ctx env pos rdec_1682 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: unary_operator [bare]
(define (c99ds-unary_operator ctx env pos)
  (let ((rdec_1707 (or
      (let ((sp_1683 (peg-ds:lit1 ctx pos #\& "&" "'&'")))
          (if sp_1683
              (let ((sv_1684 (parse-ctx-res-val ctx)))
                (let ((sp_1685 (let ((serr_1687 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1688 (peg-ds:lit1 ctx sp_1683 #\& "&" "'&'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1687)
                            (if pred_1688
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1683))))))
                    (if sp_1685
                        (let ((sv_1686 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1684 sv_1686))
                              sp_1685))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\* "*" "'*'")
      (let ((sp_1689 (peg-ds:lit1 ctx pos #\+ "+" "'+'")))
          (if sp_1689
              (let ((sv_1690 (parse-ctx-res-val ctx)))
                (let ((sp_1691 (let ((serr_1693 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1694 (peg-ds:lit1 ctx sp_1689 #\+ "+" "'+'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1693)
                            (if pred_1694
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1689))))))
                    (if sp_1691
                        (let ((sv_1692 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1690 sv_1692))
                              sp_1691))
                        #f)))
              #f))
      (let ((sp_1695 (peg-ds:lit1 ctx pos #\- "-" "'-'")))
          (if sp_1695
              (let ((sv_1696 (parse-ctx-res-val ctx)))
                (let ((sp_1697 (let ((serr_1699 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1700 (peg-ds:lit1 ctx sp_1695 #\- "-" "'-'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1699)
                            (if pred_1700
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1695))))))
                    (if sp_1697
                        (let ((sv_1698 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1696 sv_1698))
                              sp_1697))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\~ "~" "'~'")
      (let ((sp_1701 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
          (if sp_1701
              (let ((sv_1702 (parse-ctx-res-val ctx)))
                (let ((sp_1703 (let ((serr_1705 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1706 (peg-ds:lit1 ctx sp_1701 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1705)
                            (if pred_1706
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1701))))))
                    (if sp_1703
                        (let ((sv_1704 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1702 sv_1704))
                              sp_1703))
                        #f)))
              #f)))))
      (if rdec_1707
          (c99ds-decorate-rule 'unary_operator ctx env pos rdec_1707 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: postfix_expr [bare]
(define (c99ds-postfix_expr ctx env pos)
  (c99ds-override-postfix-expr ctx env pos))

;;; Rule: argument_expr_list [bare]
(define (c99ds-argument_expr_list ctx env pos)
  (c99ds-override-argument-expr-list ctx env pos))

;;; Rule: generic_selection [memo]
(define (c99ds-generic_selection ctx env pos)
  (peg-ds:rule-memo ctx 'generic_selection pos
    (lambda ()
      (let ((rdec_1732 (let ((sp_1708 (peg-ds:lit ctx pos "_Generic" 8 #\_ "'_Generic'")))
      (if sp_1708
          (let ((sv_1709 (parse-ctx-res-val ctx)))
            (let ((sp_1710 (let ((serr_1712 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1713 (c99ds-ident_cont ctx env sp_1708)))
                        (parse-ctx-suppress-err?-set! ctx serr_1712)
                        (if pred_1713
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1708))))))
                (if sp_1710
                    (let ((sv_1711 (parse-ctx-res-val ctx)))
                      (let ((sp_1714 (c99ds-ws ctx env sp_1710)))
                          (if sp_1714
                              (let ((sv_1715 (parse-ctx-res-val ctx)))
                                (let ((sp_1716 (peg-ds:lit1 ctx sp_1714 #\( "(" "'('")))
                                    (if sp_1716
                                        (let ((sv_1717 (parse-ctx-res-val ctx)))
                                          (let ((sp_1718 (c99ds-ws ctx env sp_1716)))
                                              (if sp_1718
                                                  (let ((sv_1719 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1720 (c99ds-assignment_expr ctx env sp_1718)))
                                                        (if sp_1720
                                                            (let ((sv_1721 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1722 (peg-ds:lit1 ctx sp_1720 #\, "," "','")))
                                                                  (if sp_1722
                                                                      (let ((sv_1723 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1724 (c99ds-ws ctx env sp_1722)))
                                                                            (if sp_1724
                                                                                (let ((sv_1725 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1726 (c99ds-generic_assoc_list ctx env sp_1724)))
                                                                                      (if sp_1726
                                                                                          (let ((sv_1727 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1728 (peg-ds:lit1 ctx sp_1726 #\) ")" "')'")))
                                                                                                (if sp_1728
                                                                                                    (let ((sv_1729 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1730 (c99ds-ws ctx env sp_1728)))
                                                                                                          (if sp_1730
                                                                                                              (let ((sv_1731 (parse-ctx-res-val ctx)))
                                                                                                                (begin
                                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1709 sv_1711 sv_1715 sv_1717 sv_1719 sv_1721 sv_1723 sv_1725 sv_1727 sv_1729 sv_1731))
                                                                                                                    sp_1730))
                                                                                                              #f)))
                                                                                                    #f)))
                                                                                          #f)))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1732
          (c99ds-decorate-rule 'generic_selection ctx env pos rdec_1732 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: generic_assoc_list [memo]
(define (c99ds-generic_assoc_list ctx env pos)
  (peg-ds:rule-memo ctx 'generic_assoc_list pos
    (lambda ()
      (let ((rdec_1749 (let ((sp_1733 (let ((np_1735 (c99ds-generic_association ctx env pos)))
            (if np_1735
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1735)
                #f))))
      (if sp_1733
          (let ((sv_1734 (parse-ctx-res-val ctx)))
            (let ((sp_1736 (let ((np_1738 (let rloop_1739 ((rcur_1740 sp_1733) (racc_1741 '()))
                            (let ((rnext_1742 (let ((sp_1743 (peg-ds:lit1 ctx rcur_1740 #\, "," "','")))
                                  (if sp_1743
                                      (let ((sv_1744 (parse-ctx-res-val ctx)))
                                        (let ((sp_1745 (c99ds-ws ctx env sp_1743)))
                                            (if sp_1745
                                                (let ((sv_1746 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1747 (c99ds-generic_association ctx env sp_1745)))
                                                      (if sp_1747
                                                          (let ((sv_1748 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1744 sv_1746 sv_1748))
                                                                sp_1747))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1742 (> rnext_1742 rcur_1740))
                                  (rloop_1739 rnext_1742 (cons (parse-ctx-res-val ctx) racc_1741))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1741)) rcur_1740))))))
                      (if np_1738
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1738)
                          #f))))
                (if sp_1736
                    (let ((sv_1737 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1734 sv_1737))
                          sp_1736))
                    #f)))
          #f))))
      (if rdec_1749
          (c99ds-decorate-rule 'generic_assoc_list ctx env pos rdec_1749 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: generic_association [memo]
(define (c99ds-generic_association ctx env pos)
  (peg-ds:rule-memo ctx 'generic_association pos
    (lambda ()
      (let ((rdec_1772 (or
      (let ((sp_1750 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1750
              (let ((sv_1751 (parse-ctx-res-val ctx)))
                (let ((sp_1752 (let ((serr_1754 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1755 (c99ds-ident_cont ctx env sp_1750)))
                            (parse-ctx-suppress-err?-set! ctx serr_1754)
                            (if pred_1755
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1750))))))
                    (if sp_1752
                        (let ((sv_1753 (parse-ctx-res-val ctx)))
                          (let ((sp_1756 (c99ds-ws ctx env sp_1752)))
                              (if sp_1756
                                  (let ((sv_1757 (parse-ctx-res-val ctx)))
                                    (let ((sp_1758 (peg-ds:lit1 ctx sp_1756 #\: ":" "':'")))
                                        (if sp_1758
                                            (let ((sv_1759 (parse-ctx-res-val ctx)))
                                              (let ((sp_1760 (c99ds-ws ctx env sp_1758)))
                                                  (if sp_1760
                                                      (let ((sv_1761 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1762 (c99ds-assignment_expr ctx env sp_1760)))
                                                            (if sp_1762
                                                                (let ((sv_1763 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1751 sv_1753 sv_1757 sv_1759 sv_1761 sv_1763))
                                                                      sp_1762))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1764 (c99ds-type_name ctx env pos)))
          (if sp_1764
              (let ((sv_1765 (parse-ctx-res-val ctx)))
                (let ((sp_1766 (peg-ds:lit1 ctx sp_1764 #\: ":" "':'")))
                    (if sp_1766
                        (let ((sv_1767 (parse-ctx-res-val ctx)))
                          (let ((sp_1768 (c99ds-ws ctx env sp_1766)))
                              (if sp_1768
                                  (let ((sv_1769 (parse-ctx-res-val ctx)))
                                    (let ((sp_1770 (c99ds-assignment_expr ctx env sp_1768)))
                                        (if sp_1770
                                            (let ((sv_1771 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1765 sv_1767 sv_1769 sv_1771))
                                                  sp_1770))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1772
          (c99ds-decorate-rule 'generic_association ctx env pos rdec_1772 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: primary_expr [bare]
(define (c99ds-primary_expr ctx env pos)
  (c99ds-override-primary-expr ctx env pos))

;;; Rule: identifier [bare]
(define (c99ds-identifier ctx env pos)
  (c99ds-leaf-identifier ctx env pos))

;;; Rule: ident_cont [bare]
(define (c99ds-ident_cont ctx env pos)
  (c99ds-leaf-ident-cont ctx env pos))

;;; Rule: c99_keyword [bare]
(define (c99ds-c99_keyword ctx env pos)
  (c99ds-leaf-keyword ctx env pos))

;;; Rule: constant [bare]
(define (c99ds-constant ctx env pos)
  (c99ds-leaf-constant ctx env pos))

;;; Rule: float_constant [bare]
(define (c99ds-float_constant ctx env pos)
  (or
      (let ((sp_1773 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1773
              (let ((sv_1774 (parse-ctx-res-val ctx)))
                (let ((sp_1775 (let rloop_1777 ((rcur_1778 sp_1773) (racc_1779 '()))
                          (let ((rnext_1780 (peg-ds:char-class ctx rcur_1778 *c99ds-cc-2* "[0-9a-fA-F]")))
                            (if (and rnext_1780 (> rnext_1780 rcur_1778))
                                (rloop_1777 rnext_1780 (cons (parse-ctx-res-val ctx) racc_1779))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1779)) rcur_1778))))))
                    (if sp_1775
                        (let ((sv_1776 (parse-ctx-res-val ctx)))
                          (let ((sp_1781 (peg-ds:lit1 ctx sp_1775 #\. "." "'.'")))
                              (if sp_1781
                                  (let ((sv_1782 (parse-ctx-res-val ctx)))
                                    (let ((sp_1783 (let ((rp1_1789 (peg-ds:char-class ctx sp_1781 *c99ds-cc-2* "[0-9a-fA-F]")))
                                              (if rp1_1789
                                                  (let ((rv1_1790 (parse-ctx-res-val ctx)))
                                                    (if (<= rp1_1789 sp_1781)
                                                        (begin (parse-ctx-res-val-set! ctx (list rv1_1790)) rp1_1789)
                                                        (let rloop_1785 ((rcur_1786 rp1_1789) (racc_1787 (list rv1_1790)))
                                                          (let ((rnext_1788 (peg-ds:char-class ctx rcur_1786 *c99ds-cc-2* "[0-9a-fA-F]")))
                                                            (if (and rnext_1788 (> rnext_1788 rcur_1786))
                                                                (rloop_1785 rnext_1788 (cons (parse-ctx-res-val ctx) racc_1787))
                                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1787)) rcur_1786))))))
                                                  #f))))
                                        (if sp_1783
                                            (let ((sv_1784 (parse-ctx-res-val ctx)))
                                              (let ((sp_1791 (c99ds-binary_exponent ctx env sp_1783)))
                                                  (if sp_1791
                                                      (let ((sv_1792 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1793 (let ((opt_1795 (c99ds-float_suffix ctx env sp_1791)))
                                                                  (if opt_1795
                                                                      opt_1795
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1791)))))
                                                            (if sp_1793
                                                                (let ((sv_1794 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1796 (let ((serr_1798 (parse-ctx-suppress-err? ctx)))
                                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                                            (let ((pred_1799 (c99ds-ident_cont ctx env sp_1793)))
                                                                              (parse-ctx-suppress-err?-set! ctx serr_1798)
                                                                              (if pred_1799
                                                                                  #f
                                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1793))))))
                                                                      (if sp_1796
                                                                          (let ((sv_1797 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1774 sv_1776 sv_1782 sv_1784 sv_1792 sv_1794 sv_1797))
                                                                                sp_1796))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1800 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1800
              (let ((sv_1801 (parse-ctx-res-val ctx)))
                (let ((sp_1802 (let ((rp1_1808 (peg-ds:char-class ctx sp_1800 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1808
                              (let ((rv1_1809 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1808 sp_1800)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1809)) rp1_1808)
                                    (let rloop_1804 ((rcur_1805 rp1_1808) (racc_1806 (list rv1_1809)))
                                      (let ((rnext_1807 (peg-ds:char-class ctx rcur_1805 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1807 (> rnext_1807 rcur_1805))
                                            (rloop_1804 rnext_1807 (cons (parse-ctx-res-val ctx) racc_1806))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1806)) rcur_1805))))))
                              #f))))
                    (if sp_1802
                        (let ((sv_1803 (parse-ctx-res-val ctx)))
                          (let ((sp_1810 (let ((opt_1812 (peg-ds:lit1 ctx sp_1802 #\. "." "'.'")))
                                    (if opt_1812
                                        opt_1812
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1802)))))
                              (if sp_1810
                                  (let ((sv_1811 (parse-ctx-res-val ctx)))
                                    (let ((sp_1813 (c99ds-binary_exponent ctx env sp_1810)))
                                        (if sp_1813
                                            (let ((sv_1814 (parse-ctx-res-val ctx)))
                                              (let ((sp_1815 (let ((opt_1817 (c99ds-float_suffix ctx env sp_1813)))
                                                        (if opt_1817
                                                            opt_1817
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1813)))))
                                                  (if sp_1815
                                                      (let ((sv_1816 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1818 (let ((serr_1820 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1821 (c99ds-ident_cont ctx env sp_1815)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1820)
                                                                    (if pred_1821
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1815))))))
                                                            (if sp_1818
                                                                (let ((sv_1819 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1801 sv_1803 sv_1811 sv_1814 sv_1816 sv_1819))
                                                                      sp_1818))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1822 (let rloop_1824 ((rcur_1825 pos) (racc_1826 '()))
                (let ((rnext_1827 (peg-ds:char-class ctx rcur_1825 *c99ds-cc-3* "[0-9]")))
                  (if (and rnext_1827 (> rnext_1827 rcur_1825))
                      (rloop_1824 rnext_1827 (cons (parse-ctx-res-val ctx) racc_1826))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1826)) rcur_1825))))))
          (if sp_1822
              (let ((sv_1823 (parse-ctx-res-val ctx)))
                (let ((sp_1828 (peg-ds:lit1 ctx sp_1822 #\. "." "'.'")))
                    (if sp_1828
                        (let ((sv_1829 (parse-ctx-res-val ctx)))
                          (let ((sp_1830 (let ((rp1_1836 (peg-ds:char-class ctx sp_1828 *c99ds-cc-3* "[0-9]")))
                                    (if rp1_1836
                                        (let ((rv1_1837 (parse-ctx-res-val ctx)))
                                          (if (<= rp1_1836 sp_1828)
                                              (begin (parse-ctx-res-val-set! ctx (list rv1_1837)) rp1_1836)
                                              (let rloop_1832 ((rcur_1833 rp1_1836) (racc_1834 (list rv1_1837)))
                                                (let ((rnext_1835 (peg-ds:char-class ctx rcur_1833 *c99ds-cc-3* "[0-9]")))
                                                  (if (and rnext_1835 (> rnext_1835 rcur_1833))
                                                      (rloop_1832 rnext_1835 (cons (parse-ctx-res-val ctx) racc_1834))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1834)) rcur_1833))))))
                                        #f))))
                              (if sp_1830
                                  (let ((sv_1831 (parse-ctx-res-val ctx)))
                                    (let ((sp_1838 (let ((opt_1840 (c99ds-decimal_exponent ctx env sp_1830)))
                                              (if opt_1840
                                                  opt_1840
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1830)))))
                                        (if sp_1838
                                            (let ((sv_1839 (parse-ctx-res-val ctx)))
                                              (let ((sp_1841 (let ((opt_1843 (c99ds-float_suffix ctx env sp_1838)))
                                                        (if opt_1843
                                                            opt_1843
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1838)))))
                                                  (if sp_1841
                                                      (let ((sv_1842 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1844 (let ((serr_1846 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1847 (c99ds-ident_cont ctx env sp_1841)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1846)
                                                                    (if pred_1847
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1841))))))
                                                            (if sp_1844
                                                                (let ((sv_1845 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1823 sv_1829 sv_1831 sv_1839 sv_1842 sv_1845))
                                                                      sp_1844))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1848 (let ((rp1_1854 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1854
                    (let ((rv1_1855 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1854 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1855)) rp1_1854)
                          (let rloop_1850 ((rcur_1851 rp1_1854) (racc_1852 (list rv1_1855)))
                            (let ((rnext_1853 (peg-ds:char-class ctx rcur_1851 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1853 (> rnext_1853 rcur_1851))
                                  (rloop_1850 rnext_1853 (cons (parse-ctx-res-val ctx) racc_1852))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1852)) rcur_1851))))))
                    #f))))
          (if sp_1848
              (let ((sv_1849 (parse-ctx-res-val ctx)))
                (let ((sp_1856 (peg-ds:lit1 ctx sp_1848 #\. "." "'.'")))
                    (if sp_1856
                        (let ((sv_1857 (parse-ctx-res-val ctx)))
                          (let ((sp_1858 (let ((opt_1860 (c99ds-decimal_exponent ctx env sp_1856)))
                                    (if opt_1860
                                        opt_1860
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1856)))))
                              (if sp_1858
                                  (let ((sv_1859 (parse-ctx-res-val ctx)))
                                    (let ((sp_1861 (let ((opt_1863 (c99ds-float_suffix ctx env sp_1858)))
                                              (if opt_1863
                                                  opt_1863
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1858)))))
                                        (if sp_1861
                                            (let ((sv_1862 (parse-ctx-res-val ctx)))
                                              (let ((sp_1864 (let ((serr_1866 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1867 (c99ds-ident_cont ctx env sp_1861)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1866)
                                                          (if pred_1867
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1861))))))
                                                  (if sp_1864
                                                      (let ((sv_1865 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1849 sv_1857 sv_1859 sv_1862 sv_1865))
                                                            sp_1864))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1868 (let ((rp1_1874 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1874
                    (let ((rv1_1875 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1874 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1875)) rp1_1874)
                          (let rloop_1870 ((rcur_1871 rp1_1874) (racc_1872 (list rv1_1875)))
                            (let ((rnext_1873 (peg-ds:char-class ctx rcur_1871 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1873 (> rnext_1873 rcur_1871))
                                  (rloop_1870 rnext_1873 (cons (parse-ctx-res-val ctx) racc_1872))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1872)) rcur_1871))))))
                    #f))))
          (if sp_1868
              (let ((sv_1869 (parse-ctx-res-val ctx)))
                (let ((sp_1876 (c99ds-decimal_exponent ctx env sp_1868)))
                    (if sp_1876
                        (let ((sv_1877 (parse-ctx-res-val ctx)))
                          (let ((sp_1878 (let ((opt_1880 (c99ds-float_suffix ctx env sp_1876)))
                                    (if opt_1880
                                        opt_1880
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1876)))))
                              (if sp_1878
                                  (let ((sv_1879 (parse-ctx-res-val ctx)))
                                    (let ((sp_1881 (let ((serr_1883 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1884 (c99ds-ident_cont ctx env sp_1878)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1883)
                                                (if pred_1884
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1878))))))
                                        (if sp_1881
                                            (let ((sv_1882 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1869 sv_1877 sv_1879 sv_1882))
                                                  sp_1881))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: decimal_exponent [bare]
(define (c99ds-decimal_exponent ctx env pos)
  (let ((sp_1885 (or
            (peg-ds:lit1 ctx pos #\e "e" "'e'")
            (peg-ds:lit1 ctx pos #\E "E" "'E'"))))
      (if sp_1885
          (let ((sv_1886 (parse-ctx-res-val ctx)))
            (let ((sp_1887 (let ((opt_1889 (or
                            (peg-ds:lit1 ctx sp_1885 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1885 #\- "-" "'-'"))))
                      (if opt_1889
                          opt_1889
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1885)))))
                (if sp_1887
                    (let ((sv_1888 (parse-ctx-res-val ctx)))
                      (let ((sp_1890 (let ((rp1_1896 (peg-ds:char-class ctx sp_1887 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1896
                                    (let ((rv1_1897 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1896 sp_1887)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1897)) rp1_1896)
                                          (let rloop_1892 ((rcur_1893 rp1_1896) (racc_1894 (list rv1_1897)))
                                            (let ((rnext_1895 (peg-ds:char-class ctx rcur_1893 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1895 (> rnext_1895 rcur_1893))
                                                  (rloop_1892 rnext_1895 (cons (parse-ctx-res-val ctx) racc_1894))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1894)) rcur_1893))))))
                                    #f))))
                          (if sp_1890
                              (let ((sv_1891 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1886 sv_1888 sv_1891))
                                    sp_1890))
                              #f)))
                    #f)))
          #f)))

;;; Rule: binary_exponent [bare]
(define (c99ds-binary_exponent ctx env pos)
  (let ((sp_1898 (or
            (peg-ds:lit1 ctx pos #\p "p" "'p'")
            (peg-ds:lit1 ctx pos #\P "P" "'P'"))))
      (if sp_1898
          (let ((sv_1899 (parse-ctx-res-val ctx)))
            (let ((sp_1900 (let ((opt_1902 (or
                            (peg-ds:lit1 ctx sp_1898 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1898 #\- "-" "'-'"))))
                      (if opt_1902
                          opt_1902
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1898)))))
                (if sp_1900
                    (let ((sv_1901 (parse-ctx-res-val ctx)))
                      (let ((sp_1903 (let ((rp1_1909 (peg-ds:char-class ctx sp_1900 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1909
                                    (let ((rv1_1910 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1909 sp_1900)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1910)) rp1_1909)
                                          (let rloop_1905 ((rcur_1906 rp1_1909) (racc_1907 (list rv1_1910)))
                                            (let ((rnext_1908 (peg-ds:char-class ctx rcur_1906 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1908 (> rnext_1908 rcur_1906))
                                                  (rloop_1905 rnext_1908 (cons (parse-ctx-res-val ctx) racc_1907))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1907)) rcur_1906))))))
                                    #f))))
                          (if sp_1903
                              (let ((sv_1904 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1899 sv_1901 sv_1904))
                                    sp_1903))
                              #f)))
                    #f)))
          #f)))

;;; Rule: float_suffix [bare]
(define (c99ds-float_suffix ctx env pos)
  (or
      (let ((sp_1911 (or
                (peg-ds:lit1 ctx pos #\f "f" "'f'")
                (peg-ds:lit1 ctx pos #\F "F" "'F'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1911
              (let ((sv_1912 (parse-ctx-res-val ctx)))
                (let ((sp_1913 (let ((opt_1915 (or
                                (peg-ds:lit1 ctx sp_1911 #\i "i" "'i'")
                                (peg-ds:lit1 ctx sp_1911 #\I "I" "'I'")
                                (peg-ds:lit1 ctx sp_1911 #\j "j" "'j'")
                                (peg-ds:lit1 ctx sp_1911 #\J "J" "'J'"))))
                          (if opt_1915
                              opt_1915
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1911)))))
                    (if sp_1913
                        (let ((sv_1914 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1912 sv_1914))
                              sp_1913))
                        #f)))
              #f))
      (let ((sp_1916 (or
                (peg-ds:lit1 ctx pos #\i "i" "'i'")
                (peg-ds:lit1 ctx pos #\I "I" "'I'")
                (peg-ds:lit1 ctx pos #\j "j" "'j'")
                (peg-ds:lit1 ctx pos #\J "J" "'J'"))))
          (if sp_1916
              (let ((sv_1917 (parse-ctx-res-val ctx)))
                (let ((sp_1918 (let ((opt_1920 (or
                                (peg-ds:lit1 ctx sp_1916 #\f "f" "'f'")
                                (peg-ds:lit1 ctx sp_1916 #\F "F" "'F'")
                                (peg-ds:lit1 ctx sp_1916 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1916 #\L "L" "'L'"))))
                          (if opt_1920
                              opt_1920
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1916)))))
                    (if sp_1918
                        (let ((sv_1919 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1917 sv_1919))
                              sp_1918))
                        #f)))
              #f))))

;;; Rule: integer_constant [bare]
(define (c99ds-integer_constant ctx env pos)
  (or
      (let ((sp_1921 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1921
              (let ((sv_1922 (parse-ctx-res-val ctx)))
                (let ((sp_1923 (let ((rp1_1929 (peg-ds:char-class ctx sp_1921 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1929
                              (let ((rv1_1930 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1929 sp_1921)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1930)) rp1_1929)
                                    (let rloop_1925 ((rcur_1926 rp1_1929) (racc_1927 (list rv1_1930)))
                                      (let ((rnext_1928 (peg-ds:char-class ctx rcur_1926 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1928 (> rnext_1928 rcur_1926))
                                            (rloop_1925 rnext_1928 (cons (parse-ctx-res-val ctx) racc_1927))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1927)) rcur_1926))))))
                              #f))))
                    (if sp_1923
                        (let ((sv_1924 (parse-ctx-res-val ctx)))
                          (let ((sp_1931 (let ((opt_1933 (c99ds-integer_suffix ctx env sp_1923)))
                                    (if opt_1933
                                        opt_1933
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1923)))))
                              (if sp_1931
                                  (let ((sv_1932 (parse-ctx-res-val ctx)))
                                    (let ((sp_1934 (let ((serr_1936 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1937 (c99ds-ident_cont ctx env sp_1931)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1936)
                                                (if pred_1937
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1931))))))
                                        (if sp_1934
                                            (let ((sv_1935 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1922 sv_1924 sv_1932 sv_1935))
                                                  sp_1934))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1938 (peg-ds:lit1 ctx pos #\0 "0" "'0'")))
          (if sp_1938
              (let ((sv_1939 (parse-ctx-res-val ctx)))
                (let ((sp_1940 (let rloop_1942 ((rcur_1943 sp_1938) (racc_1944 '()))
                          (let ((rnext_1945 (peg-ds:char-class ctx rcur_1943 *c99ds-cc-4* "[0-7]")))
                            (if (and rnext_1945 (> rnext_1945 rcur_1943))
                                (rloop_1942 rnext_1945 (cons (parse-ctx-res-val ctx) racc_1944))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1944)) rcur_1943))))))
                    (if sp_1940
                        (let ((sv_1941 (parse-ctx-res-val ctx)))
                          (let ((sp_1946 (let ((opt_1948 (c99ds-integer_suffix ctx env sp_1940)))
                                    (if opt_1948
                                        opt_1948
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1940)))))
                              (if sp_1946
                                  (let ((sv_1947 (parse-ctx-res-val ctx)))
                                    (let ((sp_1949 (let ((serr_1951 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1952 (c99ds-ident_cont ctx env sp_1946)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1951)
                                                (if pred_1952
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1946))))))
                                        (if sp_1949
                                            (let ((sv_1950 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1939 sv_1941 sv_1947 sv_1950))
                                                  sp_1949))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1953 (peg-ds:char-class ctx pos *c99ds-cc-5* "[1-9]")))
          (if sp_1953
              (let ((sv_1954 (parse-ctx-res-val ctx)))
                (let ((sp_1955 (let rloop_1957 ((rcur_1958 sp_1953) (racc_1959 '()))
                          (let ((rnext_1960 (peg-ds:char-class ctx rcur_1958 *c99ds-cc-3* "[0-9]")))
                            (if (and rnext_1960 (> rnext_1960 rcur_1958))
                                (rloop_1957 rnext_1960 (cons (parse-ctx-res-val ctx) racc_1959))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1959)) rcur_1958))))))
                    (if sp_1955
                        (let ((sv_1956 (parse-ctx-res-val ctx)))
                          (let ((sp_1961 (let ((opt_1963 (c99ds-integer_suffix ctx env sp_1955)))
                                    (if opt_1963
                                        opt_1963
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1955)))))
                              (if sp_1961
                                  (let ((sv_1962 (parse-ctx-res-val ctx)))
                                    (let ((sp_1964 (let ((serr_1966 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1967 (c99ds-ident_cont ctx env sp_1961)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1966)
                                                (if pred_1967
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1961))))))
                                        (if sp_1964
                                            (let ((sv_1965 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1954 sv_1956 sv_1962 sv_1965))
                                                  sp_1964))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: integer_suffix [bare]
(define (c99ds-integer_suffix ctx env pos)
  (or
      (let ((sp_1968 (or
                (peg-ds:lit1 ctx pos #\u "u" "'u'")
                (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
          (if sp_1968
              (let ((sv_1969 (parse-ctx-res-val ctx)))
                (let ((sp_1970 (let ((opt_1972 (or
                                (peg-ds:lit ctx sp_1968 "ll" 2 #\l "'ll'")
                                (peg-ds:lit ctx sp_1968 "LL" 2 #\L "'LL'")
                                (peg-ds:lit1 ctx sp_1968 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1968 #\L "L" "'L'"))))
                          (if opt_1972
                              opt_1972
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1968)))))
                    (if sp_1970
                        (let ((sv_1971 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1969 sv_1971))
                              sp_1970))
                        #f)))
              #f))
      (let ((sp_1973 (or
                (peg-ds:lit ctx pos "ll" 2 #\l "'ll'")
                (peg-ds:lit ctx pos "LL" 2 #\L "'LL'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1973
              (let ((sv_1974 (parse-ctx-res-val ctx)))
                (let ((sp_1975 (let ((opt_1977 (or
                                (peg-ds:lit1 ctx sp_1973 #\u "u" "'u'")
                                (peg-ds:lit1 ctx sp_1973 #\U "U" "'U'"))))
                          (if opt_1977
                              opt_1977
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1973)))))
                    (if sp_1975
                        (let ((sv_1976 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1974 sv_1976))
                              sp_1975))
                        #f)))
              #f))))

;;; Rule: char_constant [bare]
(define (c99ds-char_constant ctx env pos)
  (let ((sp_1978 (let ((opt_1980 (or
                  (peg-ds:lit1 ctx pos #\L "L" "'L'")
                  (peg-ds:lit1 ctx pos #\u "u" "'u'")
                  (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
            (if opt_1980
                opt_1980
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1978
          (let ((sv_1979 (parse-ctx-res-val ctx)))
            (let ((sp_1981 (peg-ds:lit1 ctx sp_1978 #\' "'" "'''")))
                (if sp_1981
                    (let ((sv_1982 (parse-ctx-res-val ctx)))
                      (let ((sp_1983 (let ((rp1_1989 (or
                                      (c99ds-escape_seq ctx env sp_1981)
                                      (peg-ds:char-class ctx sp_1981 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                (if rp1_1989
                                    (let ((rv1_1990 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1989 sp_1981)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1990)) rp1_1989)
                                          (let rloop_1985 ((rcur_1986 rp1_1989) (racc_1987 (list rv1_1990)))
                                            (let ((rnext_1988 (or
                                              (c99ds-escape_seq ctx env rcur_1986)
                                              (peg-ds:char-class ctx rcur_1986 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                              (if (and rnext_1988 (> rnext_1988 rcur_1986))
                                                  (rloop_1985 rnext_1988 (cons (parse-ctx-res-val ctx) racc_1987))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1987)) rcur_1986))))))
                                    #f))))
                          (if sp_1983
                              (let ((sv_1984 (parse-ctx-res-val ctx)))
                                (let ((sp_1991 (peg-ds:lit1 ctx sp_1983 #\' "'" "'''")))
                                    (if sp_1991
                                        (let ((sv_1992 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_1979 sv_1982 sv_1984 sv_1992))
                                              sp_1991))
                                        #f)))
                              #f)))
                    #f)))
          #f)))

;;; Rule: string_literal [bare]
(define (c99ds-string_literal ctx env pos)
  (c99ds-leaf-string-literal ctx env pos))

;;; Rule: escape_seq [bare]
(define (c99ds-escape_seq ctx env pos)
  (let ((sp_1993 (peg-ds:lit1 ctx pos #\\ "\\" "'\\'")))
      (if sp_1993
          (let ((sv_1994 (parse-ctx-res-val ctx)))
            (let ((sp_1995 (peg-ds:any-char ctx sp_1993)))
                (if sp_1995
                    (let ((sv_1996 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1994 sv_1996))
                          sp_1995))
                    #f)))
          #f)))

;;; Rule: c99_punctuator [bare]
(define (c99ds-c99_punctuator ctx env pos)
  (or
      (peg-ds:lit ctx pos "<<=" 3 #\< "'<<='")
      (peg-ds:lit ctx pos ">>=" 3 #\> "'>>='")
      (peg-ds:lit ctx pos "..." 3 #\. "'...'")
      (peg-ds:lit ctx pos "->" 2 #\- "'->'")
      (peg-ds:lit ctx pos "++" 2 #\+ "'++'")
      (peg-ds:lit ctx pos "--" 2 #\- "'--'")
      (peg-ds:lit ctx pos "<<" 2 #\< "'<<'")
      (peg-ds:lit ctx pos ">>" 2 #\> "'>>'")
      (peg-ds:lit ctx pos "<=" 2 #\< "'<='")
      (peg-ds:lit ctx pos ">=" 2 #\> "'>='")
      (peg-ds:lit ctx pos "==" 2 #\= "'=='")
      (peg-ds:lit ctx pos "!=" 2 #\! "'!='")
      (peg-ds:lit ctx pos "&&" 2 #\& "'&&'")
      (peg-ds:lit ctx pos "||" 2 #\| "'||'")
      (peg-ds:lit ctx pos "+=" 2 #\+ "'+='")
      (peg-ds:lit ctx pos "-=" 2 #\- "'-='")
      (peg-ds:lit ctx pos "*=" 2 #\* "'*='")
      (peg-ds:lit ctx pos "/=" 2 #\/ "'/='")
      (peg-ds:lit ctx pos "%=" 2 #\% "'%='")
      (peg-ds:lit ctx pos "&=" 2 #\& "'&='")
      (peg-ds:lit ctx pos "^=" 2 #\^ "'^='")
      (peg-ds:lit ctx pos "|=" 2 #\| "'|='")
      (peg-ds:lit ctx pos "##" 2 #\# "'##'")
      (peg-ds:lit ctx pos "<:" 2 #\< "'<:'")
      (peg-ds:lit ctx pos ":>" 2 #\: "':>'")
      (peg-ds:lit ctx pos "<%" 2 #\< "'<%'")
      (peg-ds:lit ctx pos "%>" 2 #\% "'%>'")
      (peg-ds:lit ctx pos "%:" 2 #\% "'%:'")
      (peg-ds:lit1 ctx pos #\[ "[" "'['")
      (peg-ds:lit1 ctx pos #\] "]" "']'")
      (peg-ds:lit1 ctx pos #\( "(" "'('")
      (peg-ds:lit1 ctx pos #\) ")" "')'")
      (peg-ds:lit1 ctx pos #\{ "{" "'{'")
      (peg-ds:lit1 ctx pos #\} "}" "'}'")
      (peg-ds:lit1 ctx pos #\. "." "'.'")
      (peg-ds:lit1 ctx pos #\& "&" "'&'")
      (peg-ds:lit1 ctx pos #\* "*" "'*'")
      (peg-ds:lit1 ctx pos #\+ "+" "'+'")
      (peg-ds:lit1 ctx pos #\- "-" "'-'")
      (peg-ds:lit1 ctx pos #\~ "~" "'~'")
      (peg-ds:lit1 ctx pos #\! "!" "'!'")
      (peg-ds:lit1 ctx pos #\/ "/" "'/'")
      (peg-ds:lit1 ctx pos #\% "%" "'%'")
      (peg-ds:lit1 ctx pos #\< "<" "'<'")
      (peg-ds:lit1 ctx pos #\> ">" "'>'")
      (peg-ds:lit1 ctx pos #\^ "^" "'^'")
      (peg-ds:lit1 ctx pos #\| "|" "'|'")
      (peg-ds:lit1 ctx pos #\? "?" "'?'")
      (peg-ds:lit1 ctx pos #\: ":" "':'")
      (peg-ds:lit1 ctx pos #\; ";" "';'")
      (peg-ds:lit1 ctx pos #\= "=" "'='")
      (peg-ds:lit1 ctx pos #\, "," "','")
      (peg-ds:lit1 ctx pos #\# "#" "'#'")))

;;; Rule: c99_raw_token [bare]
(define (c99ds-c99_raw_token ctx env pos)
  (or
      (let ((np_1997 (c99ds-char_constant ctx env pos)))
          (if np_1997
              (begin
                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                np_1997)
              #f))
      (let ((np_1998 (c99ds-string_literal ctx env pos)))
          (if np_1998
              (begin
                (parse-ctx-res-val-set! ctx (cons 'str (parse-ctx-res-val ctx)))
                np_1998)
              #f))
      (let ((np_1999 (c99ds-c99_keyword ctx env pos)))
          (if np_1999
              (begin
                (parse-ctx-res-val-set! ctx (cons 'kw (parse-ctx-res-val ctx)))
                np_1999)
              #f))
      (let ((np_2000 (c99ds-identifier ctx env pos)))
          (if np_2000
              (begin
                (parse-ctx-res-val-set! ctx (cons 'id (parse-ctx-res-val ctx)))
                np_2000)
              #f))
      (let ((np_2001 (c99ds-float_constant ctx env pos)))
          (if np_2001
              (begin
                (parse-ctx-res-val-set! ctx (cons 'flt (parse-ctx-res-val ctx)))
                np_2001)
              #f))
      (let ((np_2002 (c99ds-integer_constant ctx env pos)))
          (if np_2002
              (begin
                (parse-ctx-res-val-set! ctx (cons 'int (parse-ctx-res-val ctx)))
                np_2002)
              #f))
      (let ((np_2003 (c99ds-c99_punctuator ctx env pos)))
          (if np_2003
              (begin
                (parse-ctx-res-val-set! ctx (cons 'punct (parse-ctx-res-val ctx)))
                np_2003)
              #f))))

;;; Rule: ws [bare]
(define (c99ds-ws ctx env pos)
  (c99ds-leaf-ws ctx env pos))

;;; Rule: line_comment [bare]
(define (c99ds-line_comment ctx env pos)
  (let ((sp_2004 (peg-ds:lit ctx pos "//" 2 #\/ "'//'")))
      (if sp_2004
          (let ((sv_2005 (parse-ctx-res-val ctx)))
            (let ((sp_2006 (let rloop_2008 ((rcur_2009 sp_2004) (racc_2010 '()))
                      (let ((rnext_2011 (peg-ds:char-class ctx rcur_2009 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_2011 (> rnext_2011 rcur_2009))
                            (rloop_2008 rnext_2011 (cons (parse-ctx-res-val ctx) racc_2010))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_2010)) rcur_2009))))))
                (if sp_2006
                    (let ((sv_2007 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_2005 sv_2007))
                          sp_2006))
                    #f)))
          #f)))

;;; Rule: block_comment [bare]
(define (c99ds-block_comment ctx env pos)
  (let ((sp_2012 (peg-ds:lit ctx pos "/*" 2 #\/ "'/*'")))
      (if sp_2012
          (let ((sv_2013 (parse-ctx-res-val ctx)))
            (let ((sp_2014 (let rloop_2016 ((rcur_2017 sp_2012) (racc_2018 '()))
                      (let ((rnext_2019 (let ((sp_2020 (let ((serr_2022 (parse-ctx-suppress-err? ctx)))
                                  (parse-ctx-suppress-err?-set! ctx #t)
                                  (let ((pred_2023 (peg-ds:lit ctx rcur_2017 "*/" 2 #\* "'*/'")))
                                    (parse-ctx-suppress-err?-set! ctx serr_2022)
                                    (if pred_2023
                                        #f
                                        (begin (parse-ctx-res-val-set! ctx #t) rcur_2017))))))
                            (if sp_2020
                                (let ((sv_2021 (parse-ctx-res-val ctx)))
                                  (let ((sp_2024 (peg-ds:any-char ctx sp_2020)))
                                      (if sp_2024
                                          (let ((sv_2025 (parse-ctx-res-val ctx)))
                                            (begin
                                                (parse-ctx-res-val-set! ctx (list sv_2021 sv_2025))
                                                sp_2024))
                                          #f)))
                                #f))))
                        (if (and rnext_2019 (> rnext_2019 rcur_2017))
                            (rloop_2016 rnext_2019 (cons (parse-ctx-res-val ctx) racc_2018))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_2018)) rcur_2017))))))
                (if sp_2014
                    (let ((sv_2015 (parse-ctx-res-val ctx)))
                      (let ((sp_2026 (peg-ds:lit ctx sp_2014 "*/" 2 #\* "'*/'")))
                          (if sp_2026
                              (let ((sv_2027 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_2013 sv_2015 sv_2027))
                                    sp_2026))
                              #f)))
                    #f)))
          #f)))

;;; Rule: pp_line [bare]
(define (c99ds-pp_line ctx env pos)
  (let ((sp_2028 (peg-ds:lit1 ctx pos #\# "#" "'#'")))
      (if sp_2028
          (let ((sv_2029 (parse-ctx-res-val ctx)))
            (let ((sp_2030 (let rloop_2032 ((rcur_2033 sp_2028) (racc_2034 '()))
                      (let ((rnext_2035 (peg-ds:char-class ctx rcur_2033 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_2035 (> rnext_2035 rcur_2033))
                            (rloop_2032 rnext_2035 (cons (parse-ctx-res-val ctx) racc_2034))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_2034)) rcur_2033))))))
                (if sp_2030
                    (let ((sv_2031 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_2029 sv_2031))
                          sp_2030))
                    #f)))
          #f)))

;;; Top-Level Direct-Style Parser Entrypoints
(define c99ds-parse-partial
  (case-lambda
    ((env text)
     (peg-ds:parse-partial (lambda (ctx pos) (c99ds-translation_unit ctx env pos)) text))
    ((env text start-pos)
     (peg-ds:parse-partial (lambda (ctx pos) (c99ds-translation_unit ctx env pos)) text start-pos))))

(define (c99ds-parse env text)
  (peg-ds:parse (lambda (ctx pos) (c99ds-translation_unit ctx env pos)) text))

(define (c99ds-parse-result env text)
  (peg-ds:parse-result (lambda (ctx pos) (c99ds-translation_unit ctx env pos)) text))
