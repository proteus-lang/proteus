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
      (let ((rdec_532 (or
      (let ((sp_502 (c99ds-struct_or_union ctx env pos)))
          (if sp_502
              (let ((sv_503 (parse-ctx-res-val ctx)))
                (let ((sp_504 (c99ds-ws ctx env sp_502)))
                    (if sp_504
                        (let ((sv_505 (parse-ctx-res-val ctx)))
                          (let ((sp_506 (let ((opt_508 (c99ds-identifier ctx env sp_504)))
                                    (if opt_508
                                        opt_508
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_504)))))
                              (if sp_506
                                  (let ((sv_507 (parse-ctx-res-val ctx)))
                                    (let ((sp_509 (c99ds-ws ctx env sp_506)))
                                        (if sp_509
                                            (let ((sv_510 (parse-ctx-res-val ctx)))
                                              (let ((sp_511 (peg-ds:lit1 ctx sp_509 #\{ "{" "'{'")))
                                                  (if sp_511
                                                      (let ((sv_512 (parse-ctx-res-val ctx)))
                                                        (let ((sp_513 (c99ds-ws ctx env sp_511)))
                                                            (if sp_513
                                                                (let ((sv_514 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_515 (let ((opt_517 (c99ds-struct_declaration_list ctx env sp_513)))
                                                                            (if opt_517
                                                                                opt_517
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_513)))))
                                                                      (if sp_515
                                                                          (let ((sv_516 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_518 (c99ds-ws ctx env sp_515)))
                                                                                (if sp_518
                                                                                    (let ((sv_519 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_520 (peg-ds:lit1 ctx sp_518 #\} "}" "'}'")))
                                                                                          (if sp_520
                                                                                              (let ((sv_521 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_522 (c99ds-ws ctx env sp_520)))
                                                                                                    (if sp_522
                                                                                                        (let ((sv_523 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_503 sv_505 sv_507 sv_510 sv_512 sv_514 sv_516 sv_519 sv_521 sv_523))
                                                                                                              sp_522))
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
      (let ((sp_524 (c99ds-struct_or_union ctx env pos)))
          (if sp_524
              (let ((sv_525 (parse-ctx-res-val ctx)))
                (let ((sp_526 (c99ds-ws ctx env sp_524)))
                    (if sp_526
                        (let ((sv_527 (parse-ctx-res-val ctx)))
                          (let ((sp_528 (c99ds-identifier ctx env sp_526)))
                              (if sp_528
                                  (let ((sv_529 (parse-ctx-res-val ctx)))
                                    (let ((sp_530 (c99ds-ws ctx env sp_528)))
                                        (if sp_530
                                            (let ((sv_531 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_525 sv_527 sv_529 sv_531))
                                                  sp_530))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_532
          (c99ds-decorate-rule 'struct_or_union_specifier ctx env pos rdec_532 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_or_union [bare]
(define (c99ds-struct_or_union ctx env pos)
  (let ((rdec_539 (let ((sp_533 (or
            (peg-ds:lit ctx pos "struct" 6 #\s "'struct'")
            (peg-ds:lit ctx pos "union" 5 #\u "'union'"))))
      (if sp_533
          (let ((sv_534 (parse-ctx-res-val ctx)))
            (let ((sp_535 (let ((serr_537 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_538 (c99ds-ident_cont ctx env sp_533)))
                        (parse-ctx-suppress-err?-set! ctx serr_537)
                        (if pred_538
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_533))))))
                (if sp_535
                    (let ((sv_536 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_534 sv_536))
                          sp_535))
                    #f)))
          #f))))
      (if rdec_539
          (c99ds-decorate-rule 'struct_or_union ctx env pos rdec_539 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: struct_declaration_list [memo]
(define (c99ds-struct_declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration_list pos
    (lambda ()
      (let ((rp1_544 (c99ds-struct_declaration ctx env pos)))
      (if rp1_544
          (let ((rv1_545 (parse-ctx-res-val ctx)))
            (if (<= rp1_544 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_545)) rp1_544)
                (let rloop_540 ((rcur_541 rp1_544) (racc_542 (list rv1_545)))
                  (let ((rnext_543 (c99ds-struct_declaration ctx env rcur_541)))
                    (if (and rnext_543 (> rnext_543 rcur_541))
                        (rloop_540 rnext_543 (cons (parse-ctx-res-val ctx) racc_542))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_542)) rcur_541))))))
          #f)))))

;;; Rule: struct_declaration [memo]
(define (c99ds-struct_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration pos
    (lambda ()
      (let ((rdec_555 (or
      (c99ds-static_assert_decl ctx env pos)
      (let ((sp_546 (c99ds-specifier_qualifier_list ctx env pos)))
          (if sp_546
              (let ((sv_547 (parse-ctx-res-val ctx)))
                (let ((sp_548 (let ((opt_550 (c99ds-struct_declarator_list ctx env sp_546)))
                          (if opt_550
                              opt_550
                              (begin (parse-ctx-res-val-set! ctx #f) sp_546)))))
                    (if sp_548
                        (let ((sv_549 (parse-ctx-res-val ctx)))
                          (let ((sp_551 (peg-ds:lit1 ctx sp_548 #\; ";" "';'")))
                              (if sp_551
                                  (let ((sv_552 (parse-ctx-res-val ctx)))
                                    (let ((sp_553 (c99ds-ws ctx env sp_551)))
                                        (if sp_553
                                            (let ((sv_554 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_547 sv_549 sv_552 sv_554))
                                                  sp_553))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_555
          (c99ds-decorate-rule 'struct_declaration ctx env pos rdec_555 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: specifier_qualifier_list [memo]
(define (c99ds-specifier_qualifier_list ctx env pos)
  (peg-ds:rule-memo ctx 'specifier_qualifier_list pos
    (lambda ()
      (let ((rdec_620 (or
      (let ((sp_556 (let rloop_558 ((rcur_559 pos) (racc_560 '()))
                (let ((rnext_561 (or
                      (let ((sp_562 (c99ds-type_qualifier ctx env rcur_559)))
                          (if sp_562
                              (let ((sv_563 (parse-ctx-res-val ctx)))
                                (let ((sp_564 (c99ds-ws ctx env sp_562)))
                                    (if sp_564
                                        (let ((sv_565 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_563 sv_565))
                                              sp_564))
                                        #f)))
                              #f))
                      (c99ds-gnu_attribute ctx env rcur_559)
                      (c99ds-alignment_specifier ctx env rcur_559))))
                  (if (and rnext_561 (> rnext_561 rcur_559))
                      (rloop_558 rnext_561 (cons (parse-ctx-res-val ctx) racc_560))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_560)) rcur_559))))))
          (if sp_556
              (let ((sv_557 (parse-ctx-res-val ctx)))
                (let ((sp_566 (or
                          (let ((sp_568 (c99ds-builtin_type_specifier ctx env sp_556)))
                              (if sp_568
                                  (let ((sv_569 (parse-ctx-res-val ctx)))
                                    (let ((sp_570 (let rloop_572 ((rcur_573 sp_568) (racc_574 '()))
                                              (let ((rnext_575 (let ((sp_576 (c99ds-ws ctx env rcur_573)))
                                                    (if sp_576
                                                        (let ((sv_577 (parse-ctx-res-val ctx)))
                                                          (let ((sp_578 (or
                                                                    (c99ds-type_qualifier ctx env sp_576)
                                                                    (c99ds-builtin_type_specifier ctx env sp_576)
                                                                    (c99ds-gnu_attribute ctx env sp_576)
                                                                    (c99ds-alignment_specifier ctx env sp_576))))
                                                              (if sp_578
                                                                  (let ((sv_579 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_577 sv_579))
                                                                        sp_578))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_575 (> rnext_575 rcur_573))
                                                    (rloop_572 rnext_575 (cons (parse-ctx-res-val ctx) racc_574))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_574)) rcur_573))))))
                                        (if sp_570
                                            (let ((sv_571 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_569 sv_571))
                                                  sp_570))
                                            #f)))
                                  #f))
                          (let ((sp_580 (or
                                    (c99ds-aggregate_or_enum_specifier ctx env sp_556)
                                    (c99ds-typeof_specifier ctx env sp_556)
                                    (c99ds-atomic_type_specifier ctx env sp_556))))
                              (if sp_580
                                  (let ((sv_581 (parse-ctx-res-val ctx)))
                                    (let ((sp_582 (let rloop_584 ((rcur_585 sp_580) (racc_586 '()))
                                              (let ((rnext_587 (let ((sp_588 (c99ds-ws ctx env rcur_585)))
                                                    (if sp_588
                                                        (let ((sv_589 (parse-ctx-res-val ctx)))
                                                          (let ((sp_590 (or
                                                                    (c99ds-type_qualifier ctx env sp_588)
                                                                    (c99ds-gnu_attribute ctx env sp_588)
                                                                    (c99ds-alignment_specifier ctx env sp_588))))
                                                              (if sp_590
                                                                  (let ((sv_591 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_589 sv_591))
                                                                        sp_590))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_587 (> rnext_587 rcur_585))
                                                    (rloop_584 rnext_587 (cons (parse-ctx-res-val ctx) racc_586))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_586)) rcur_585))))))
                                        (if sp_582
                                            (let ((sv_583 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_581 sv_583))
                                                  sp_582))
                                            #f)))
                                  #f))
                          (let ((sp_592 (c99ds-typedef_name ctx env sp_556)))
                              (if sp_592
                                  (let ((sv_593 (parse-ctx-res-val ctx)))
                                    (let ((sp_594 (let rloop_596 ((rcur_597 sp_592) (racc_598 '()))
                                              (let ((rnext_599 (let ((sp_600 (c99ds-ws ctx env rcur_597)))
                                                    (if sp_600
                                                        (let ((sv_601 (parse-ctx-res-val ctx)))
                                                          (let ((sp_602 (or
                                                                    (c99ds-type_qualifier ctx env sp_600)
                                                                    (c99ds-gnu_attribute ctx env sp_600)
                                                                    (c99ds-alignment_specifier ctx env sp_600))))
                                                              (if sp_602
                                                                  (let ((sv_603 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_601 sv_603))
                                                                        sp_602))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_599 (> rnext_599 rcur_597))
                                                    (rloop_596 rnext_599 (cons (parse-ctx-res-val ctx) racc_598))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_598)) rcur_597))))))
                                        (if sp_594
                                            (let ((sv_595 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_593 sv_595))
                                                  sp_594))
                                            #f)))
                                  #f)))))
                    (if sp_566
                        (let ((sv_567 (parse-ctx-res-val ctx)))
                          (let ((sp_604 (c99ds-ws ctx env sp_566)))
                              (if sp_604
                                  (let ((sv_605 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_557 sv_567 sv_605))
                                        sp_604))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_606 (or
                (c99ds-type_qualifier ctx env pos)
                (c99ds-gnu_attribute ctx env pos)
                (c99ds-alignment_specifier ctx env pos))))
          (if sp_606
              (let ((sv_607 (parse-ctx-res-val ctx)))
                (let ((sp_608 (let rloop_610 ((rcur_611 sp_606) (racc_612 '()))
                          (let ((rnext_613 (let ((sp_614 (c99ds-ws ctx env rcur_611)))
                                (if sp_614
                                    (let ((sv_615 (parse-ctx-res-val ctx)))
                                      (let ((sp_616 (or
                                                (c99ds-type_qualifier ctx env sp_614)
                                                (c99ds-gnu_attribute ctx env sp_614)
                                                (c99ds-alignment_specifier ctx env sp_614))))
                                          (if sp_616
                                              (let ((sv_617 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_615 sv_617))
                                                    sp_616))
                                              #f)))
                                    #f))))
                            (if (and rnext_613 (> rnext_613 rcur_611))
                                (rloop_610 rnext_613 (cons (parse-ctx-res-val ctx) racc_612))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_612)) rcur_611))))))
                    (if sp_608
                        (let ((sv_609 (parse-ctx-res-val ctx)))
                          (let ((sp_618 (c99ds-ws ctx env sp_608)))
                              (if sp_618
                                  (let ((sv_619 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_607 sv_609 sv_619))
                                        sp_618))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_620
          (c99ds-decorate-rule 'specifier_qualifier_list ctx env pos rdec_620 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator_list [memo]
(define (c99ds-struct_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator_list pos
    (lambda ()
      (let ((rdec_637 (let ((sp_621 (let ((np_623 (c99ds-struct_declarator ctx env pos)))
            (if np_623
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_623)
                #f))))
      (if sp_621
          (let ((sv_622 (parse-ctx-res-val ctx)))
            (let ((sp_624 (let ((np_626 (let rloop_627 ((rcur_628 sp_621) (racc_629 '()))
                            (let ((rnext_630 (let ((sp_631 (peg-ds:lit1 ctx rcur_628 #\, "," "','")))
                                  (if sp_631
                                      (let ((sv_632 (parse-ctx-res-val ctx)))
                                        (let ((sp_633 (c99ds-ws ctx env sp_631)))
                                            (if sp_633
                                                (let ((sv_634 (parse-ctx-res-val ctx)))
                                                  (let ((sp_635 (c99ds-struct_declarator ctx env sp_633)))
                                                      (if sp_635
                                                          (let ((sv_636 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_632 sv_634 sv_636))
                                                                sp_635))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_630 (> rnext_630 rcur_628))
                                  (rloop_627 rnext_630 (cons (parse-ctx-res-val ctx) racc_629))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_629)) rcur_628))))))
                      (if np_626
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_626)
                          #f))))
                (if sp_624
                    (let ((sv_625 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_622 sv_625))
                          sp_624))
                    #f)))
          #f))))
      (if rdec_637
          (c99ds-decorate-rule 'struct_declarator_list ctx env pos rdec_637 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator [memo]
(define (c99ds-struct_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator pos
    (lambda ()
      (let ((rdec_661 (or
      (let ((sp_638 (let ((opt_640 (c99ds-declarator ctx env pos)))
                (if opt_640
                    opt_640
                    (begin (parse-ctx-res-val-set! ctx #f) pos)))))
          (if sp_638
              (let ((sv_639 (parse-ctx-res-val ctx)))
                (let ((sp_641 (peg-ds:lit1 ctx sp_638 #\: ":" "':'")))
                    (if sp_641
                        (let ((sv_642 (parse-ctx-res-val ctx)))
                          (let ((sp_643 (c99ds-ws ctx env sp_641)))
                              (if sp_643
                                  (let ((sv_644 (parse-ctx-res-val ctx)))
                                    (let ((sp_645 (c99ds-constant_expr ctx env sp_643)))
                                        (if sp_645
                                            (let ((sv_646 (parse-ctx-res-val ctx)))
                                              (let ((sp_647 (let rloop_649 ((rcur_650 sp_645) (racc_651 '()))
                                                        (let ((rnext_652 (c99ds-gnu_attribute ctx env rcur_650)))
                                                          (if (and rnext_652 (> rnext_652 rcur_650))
                                                              (rloop_649 rnext_652 (cons (parse-ctx-res-val ctx) racc_651))
                                                              (begin (parse-ctx-res-val-set! ctx (reverse racc_651)) rcur_650))))))
                                                  (if sp_647
                                                      (let ((sv_648 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_639 sv_642 sv_644 sv_646 sv_648))
                                                            sp_647))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_653 (c99ds-declarator ctx env pos)))
          (if sp_653
              (let ((sv_654 (parse-ctx-res-val ctx)))
                (let ((sp_655 (let rloop_657 ((rcur_658 sp_653) (racc_659 '()))
                          (let ((rnext_660 (c99ds-gnu_attribute ctx env rcur_658)))
                            (if (and rnext_660 (> rnext_660 rcur_658))
                                (rloop_657 rnext_660 (cons (parse-ctx-res-val ctx) racc_659))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_659)) rcur_658))))))
                    (if sp_655
                        (let ((sv_656 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_654 sv_656))
                              sp_655))
                        #f)))
              #f)))))
      (if rdec_661
          (c99ds-decorate-rule 'struct_declarator ctx env pos rdec_661 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enum_specifier [memo]
(define (c99ds-enum_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'enum_specifier pos
    (lambda ()
      (let ((rdec_704 (or
      (let ((sp_662 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_662
              (let ((sv_663 (parse-ctx-res-val ctx)))
                (let ((sp_664 (let ((serr_666 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_667 (c99ds-ident_cont ctx env sp_662)))
                            (parse-ctx-suppress-err?-set! ctx serr_666)
                            (if pred_667
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_662))))))
                    (if sp_664
                        (let ((sv_665 (parse-ctx-res-val ctx)))
                          (let ((sp_668 (c99ds-ws ctx env sp_664)))
                              (if sp_668
                                  (let ((sv_669 (parse-ctx-res-val ctx)))
                                    (let ((sp_670 (let ((opt_672 (c99ds-identifier ctx env sp_668)))
                                              (if opt_672
                                                  opt_672
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_668)))))
                                        (if sp_670
                                            (let ((sv_671 (parse-ctx-res-val ctx)))
                                              (let ((sp_673 (c99ds-ws ctx env sp_670)))
                                                  (if sp_673
                                                      (let ((sv_674 (parse-ctx-res-val ctx)))
                                                        (let ((sp_675 (peg-ds:lit1 ctx sp_673 #\{ "{" "'{'")))
                                                            (if sp_675
                                                                (let ((sv_676 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_677 (c99ds-ws ctx env sp_675)))
                                                                      (if sp_677
                                                                          (let ((sv_678 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_679 (c99ds-enumerator_list ctx env sp_677)))
                                                                                (if sp_679
                                                                                    (let ((sv_680 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_681 (let ((opt_683 (let ((sp_684 (peg-ds:lit1 ctx sp_679 #\, "," "','")))
                                                                                                      (if sp_684
                                                                                                          (let ((sv_685 (parse-ctx-res-val ctx)))
                                                                                                            (let ((sp_686 (c99ds-ws ctx env sp_684)))
                                                                                                                (if sp_686
                                                                                                                    (let ((sv_687 (parse-ctx-res-val ctx)))
                                                                                                                      (begin
                                                                                                                          (parse-ctx-res-val-set! ctx (list sv_685 sv_687))
                                                                                                                          sp_686))
                                                                                                                    #f)))
                                                                                                          #f))))
                                                                                                (if opt_683
                                                                                                    opt_683
                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_679)))))
                                                                                          (if sp_681
                                                                                              (let ((sv_682 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_688 (peg-ds:lit1 ctx sp_681 #\} "}" "'}'")))
                                                                                                    (if sp_688
                                                                                                        (let ((sv_689 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_690 (c99ds-ws ctx env sp_688)))
                                                                                                              (if sp_690
                                                                                                                  (let ((sv_691 (parse-ctx-res-val ctx)))
                                                                                                                    (begin
                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_663 sv_665 sv_669 sv_671 sv_674 sv_676 sv_678 sv_680 sv_682 sv_689 sv_691))
                                                                                                                        sp_690))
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
      (let ((sp_692 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_692
              (let ((sv_693 (parse-ctx-res-val ctx)))
                (let ((sp_694 (let ((serr_696 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_697 (c99ds-ident_cont ctx env sp_692)))
                            (parse-ctx-suppress-err?-set! ctx serr_696)
                            (if pred_697
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_692))))))
                    (if sp_694
                        (let ((sv_695 (parse-ctx-res-val ctx)))
                          (let ((sp_698 (c99ds-ws ctx env sp_694)))
                              (if sp_698
                                  (let ((sv_699 (parse-ctx-res-val ctx)))
                                    (let ((sp_700 (c99ds-identifier ctx env sp_698)))
                                        (if sp_700
                                            (let ((sv_701 (parse-ctx-res-val ctx)))
                                              (let ((sp_702 (c99ds-ws ctx env sp_700)))
                                                  (if sp_702
                                                      (let ((sv_703 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_693 sv_695 sv_699 sv_701 sv_703))
                                                            sp_702))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_704
          (c99ds-decorate-rule 'enum_specifier ctx env pos rdec_704 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator_list [memo]
(define (c99ds-enumerator_list ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator_list pos
    (lambda ()
      (let ((rdec_725 (let ((sp_705 (let ((np_707 (c99ds-enumerator ctx env pos)))
            (if np_707
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_707)
                #f))))
      (if sp_705
          (let ((sv_706 (parse-ctx-res-val ctx)))
            (let ((sp_708 (let ((np_710 (let rloop_711 ((rcur_712 sp_705) (racc_713 '()))
                            (let ((rnext_714 (let ((sp_715 (peg-ds:lit1 ctx rcur_712 #\, "," "','")))
                                  (if sp_715
                                      (let ((sv_716 (parse-ctx-res-val ctx)))
                                        (let ((sp_717 (c99ds-ws ctx env sp_715)))
                                            (if sp_717
                                                (let ((sv_718 (parse-ctx-res-val ctx)))
                                                  (let ((sp_719 (let ((serr_721 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_722 (peg-ds:lit1 ctx sp_717 #\} "}" "'}'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_721)
                                                              (if pred_722
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_717))))))
                                                      (if sp_719
                                                          (let ((sv_720 (parse-ctx-res-val ctx)))
                                                            (let ((sp_723 (c99ds-enumerator ctx env sp_719)))
                                                                (if sp_723
                                                                    (let ((sv_724 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_716 sv_718 sv_720 sv_724))
                                                                          sp_723))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_714 (> rnext_714 rcur_712))
                                  (rloop_711 rnext_714 (cons (parse-ctx-res-val ctx) racc_713))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_713)) rcur_712))))))
                      (if np_710
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_710)
                          #f))))
                (if sp_708
                    (let ((sv_709 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_706 sv_709))
                          sp_708))
                    #f)))
          #f))))
      (if rdec_725
          (c99ds-decorate-rule 'enumerator_list ctx env pos rdec_725 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator [memo]
(define (c99ds-enumerator ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator pos
    (lambda ()
      (let ((rdec_737 (let ((sp_726 (c99ds-enumeration_constant ctx env pos)))
      (if sp_726
          (let ((sv_727 (parse-ctx-res-val ctx)))
            (let ((sp_728 (let ((opt_730 (let ((sp_731 (peg-ds:lit1 ctx sp_726 #\= "=" "'='")))
                            (if sp_731
                                (let ((sv_732 (parse-ctx-res-val ctx)))
                                  (let ((sp_733 (c99ds-ws ctx env sp_731)))
                                      (if sp_733
                                          (let ((sv_734 (parse-ctx-res-val ctx)))
                                            (let ((sp_735 (c99ds-constant_expr ctx env sp_733)))
                                                (if sp_735
                                                    (let ((sv_736 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_732 sv_734 sv_736))
                                                          sp_735))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_730
                          opt_730
                          (begin (parse-ctx-res-val-set! ctx #f) sp_726)))))
                (if sp_728
                    (let ((sv_729 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_727 sv_729))
                          sp_728))
                    #f)))
          #f))))
      (if rdec_737
          (c99ds-decorate-rule 'enumerator ctx env pos rdec_737 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumeration_constant [bare]
(define (c99ds-enumeration_constant ctx env pos)
  (let ((sp_738 (c99ds-identifier ctx env pos)))
      (if sp_738
          (let ((sv_739 (parse-ctx-res-val ctx)))
            (let ((sp_740 (c99ds-ws ctx env sp_738)))
                (if sp_740
                    (let ((sv_741 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_739 sv_741))
                          sp_740))
                    #f)))
          #f)))

;;; Rule: typedef_name [bare]
(define (c99ds-typedef_name ctx env pos)
  (let ((rdec_742 (c99ds-identifier ctx env pos)))
      (if rdec_742
          (c99ds-decorate-rule 'typedef_name ctx env pos rdec_742 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: declarator [memo]
(define (c99ds-declarator ctx env pos)
  (peg-ds:rule-memo ctx 'declarator pos
    (lambda ()
      (let ((rdec_748 (let ((sp_743 (let ((opt_745 (c99ds-pointer ctx env pos)))
            (if opt_745
                opt_745
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_743
          (let ((sv_744 (parse-ctx-res-val ctx)))
            (let ((sp_746 (c99ds-direct_declarator ctx env sp_743)))
                (if sp_746
                    (let ((sv_747 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_744 sv_747))
                          sp_746))
                    #f)))
          #f))))
      (if rdec_748
          (c99ds-decorate-rule 'declarator ctx env pos rdec_748 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: direct_declarator [lr]
(define (c99ds-direct_declarator ctx env pos)
  (peg-ds:rule-lr ctx 'direct_declarator pos
    (lambda ()
      (let ((rdec_866 (or
      (let ((sp_749 (c99ds-direct_declarator ctx env pos)))
          (if sp_749
              (let ((sv_750 (parse-ctx-res-val ctx)))
                (let ((sp_751 (peg-ds:lit1 ctx sp_749 #\[ "[" "'['")))
                    (if sp_751
                        (let ((sv_752 (parse-ctx-res-val ctx)))
                          (let ((sp_753 (c99ds-ws ctx env sp_751)))
                              (if sp_753
                                  (let ((sv_754 (parse-ctx-res-val ctx)))
                                    (let ((sp_755 (peg-ds:lit ctx sp_753 "static" 6 #\s "'static'")))
                                        (if sp_755
                                            (let ((sv_756 (parse-ctx-res-val ctx)))
                                              (let ((sp_757 (let ((serr_759 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_760 (c99ds-ident_cont ctx env sp_755)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_759)
                                                          (if pred_760
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_755))))))
                                                  (if sp_757
                                                      (let ((sv_758 (parse-ctx-res-val ctx)))
                                                        (let ((sp_761 (c99ds-ws ctx env sp_757)))
                                                            (if sp_761
                                                                (let ((sv_762 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_763 (let ((opt_765 (c99ds-type_qualifier_list ctx env sp_761)))
                                                                            (if opt_765
                                                                                opt_765
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_761)))))
                                                                      (if sp_763
                                                                          (let ((sv_764 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_766 (c99ds-assignment_expr ctx env sp_763)))
                                                                                (if sp_766
                                                                                    (let ((sv_767 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_768 (peg-ds:lit1 ctx sp_766 #\] "]" "']'")))
                                                                                          (if sp_768
                                                                                              (let ((sv_769 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_770 (c99ds-ws ctx env sp_768)))
                                                                                                    (if sp_770
                                                                                                        (let ((sv_771 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_750 sv_752 sv_754 sv_756 sv_758 sv_762 sv_764 sv_767 sv_769 sv_771))
                                                                                                              sp_770))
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
      (let ((sp_772 (c99ds-direct_declarator ctx env pos)))
          (if sp_772
              (let ((sv_773 (parse-ctx-res-val ctx)))
                (let ((sp_774 (peg-ds:lit1 ctx sp_772 #\[ "[" "'['")))
                    (if sp_774
                        (let ((sv_775 (parse-ctx-res-val ctx)))
                          (let ((sp_776 (c99ds-ws ctx env sp_774)))
                              (if sp_776
                                  (let ((sv_777 (parse-ctx-res-val ctx)))
                                    (let ((sp_778 (c99ds-type_qualifier_list ctx env sp_776)))
                                        (if sp_778
                                            (let ((sv_779 (parse-ctx-res-val ctx)))
                                              (let ((sp_780 (peg-ds:lit ctx sp_778 "static" 6 #\s "'static'")))
                                                  (if sp_780
                                                      (let ((sv_781 (parse-ctx-res-val ctx)))
                                                        (let ((sp_782 (let ((serr_784 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_785 (c99ds-ident_cont ctx env sp_780)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_784)
                                                                    (if pred_785
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_780))))))
                                                            (if sp_782
                                                                (let ((sv_783 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_786 (c99ds-ws ctx env sp_782)))
                                                                      (if sp_786
                                                                          (let ((sv_787 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_788 (c99ds-assignment_expr ctx env sp_786)))
                                                                                (if sp_788
                                                                                    (let ((sv_789 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_790 (peg-ds:lit1 ctx sp_788 #\] "]" "']'")))
                                                                                          (if sp_790
                                                                                              (let ((sv_791 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_792 (c99ds-ws ctx env sp_790)))
                                                                                                    (if sp_792
                                                                                                        (let ((sv_793 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_773 sv_775 sv_777 sv_779 sv_781 sv_783 sv_787 sv_789 sv_791 sv_793))
                                                                                                              sp_792))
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
      (let ((sp_794 (c99ds-direct_declarator ctx env pos)))
          (if sp_794
              (let ((sv_795 (parse-ctx-res-val ctx)))
                (let ((sp_796 (peg-ds:lit1 ctx sp_794 #\[ "[" "'['")))
                    (if sp_796
                        (let ((sv_797 (parse-ctx-res-val ctx)))
                          (let ((sp_798 (c99ds-ws ctx env sp_796)))
                              (if sp_798
                                  (let ((sv_799 (parse-ctx-res-val ctx)))
                                    (let ((sp_800 (let ((opt_802 (c99ds-type_qualifier_list ctx env sp_798)))
                                              (if opt_802
                                                  opt_802
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_798)))))
                                        (if sp_800
                                            (let ((sv_801 (parse-ctx-res-val ctx)))
                                              (let ((sp_803 (peg-ds:lit1 ctx sp_800 #\* "*" "'*'")))
                                                  (if sp_803
                                                      (let ((sv_804 (parse-ctx-res-val ctx)))
                                                        (let ((sp_805 (c99ds-ws ctx env sp_803)))
                                                            (if sp_805
                                                                (let ((sv_806 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_807 (peg-ds:lit1 ctx sp_805 #\] "]" "']'")))
                                                                      (if sp_807
                                                                          (let ((sv_808 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_809 (c99ds-ws ctx env sp_807)))
                                                                                (if sp_809
                                                                                    (let ((sv_810 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_795 sv_797 sv_799 sv_801 sv_804 sv_806 sv_808 sv_810))
                                                                                          sp_809))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_811 (c99ds-direct_declarator ctx env pos)))
          (if sp_811
              (let ((sv_812 (parse-ctx-res-val ctx)))
                (let ((sp_813 (peg-ds:lit1 ctx sp_811 #\[ "[" "'['")))
                    (if sp_813
                        (let ((sv_814 (parse-ctx-res-val ctx)))
                          (let ((sp_815 (c99ds-ws ctx env sp_813)))
                              (if sp_815
                                  (let ((sv_816 (parse-ctx-res-val ctx)))
                                    (let ((sp_817 (let ((opt_819 (c99ds-type_qualifier_list ctx env sp_815)))
                                              (if opt_819
                                                  opt_819
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_815)))))
                                        (if sp_817
                                            (let ((sv_818 (parse-ctx-res-val ctx)))
                                              (let ((sp_820 (let ((opt_822 (c99ds-assignment_expr ctx env sp_817)))
                                                        (if opt_822
                                                            opt_822
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_817)))))
                                                  (if sp_820
                                                      (let ((sv_821 (parse-ctx-res-val ctx)))
                                                        (let ((sp_823 (peg-ds:lit1 ctx sp_820 #\] "]" "']'")))
                                                            (if sp_823
                                                                (let ((sv_824 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_825 (c99ds-ws ctx env sp_823)))
                                                                      (if sp_825
                                                                          (let ((sv_826 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_812 sv_814 sv_816 sv_818 sv_821 sv_824 sv_826))
                                                                                sp_825))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_827 (c99ds-direct_declarator ctx env pos)))
          (if sp_827
              (let ((sv_828 (parse-ctx-res-val ctx)))
                (let ((sp_829 (peg-ds:lit1 ctx sp_827 #\( "(" "'('")))
                    (if sp_829
                        (let ((sv_830 (parse-ctx-res-val ctx)))
                          (let ((sp_831 (c99ds-ws ctx env sp_829)))
                              (if sp_831
                                  (let ((sv_832 (parse-ctx-res-val ctx)))
                                    (let ((sp_833 (c99ds-parameter_type_list ctx env sp_831)))
                                        (if sp_833
                                            (let ((sv_834 (parse-ctx-res-val ctx)))
                                              (let ((sp_835 (peg-ds:lit1 ctx sp_833 #\) ")" "')'")))
                                                  (if sp_835
                                                      (let ((sv_836 (parse-ctx-res-val ctx)))
                                                        (let ((sp_837 (c99ds-ws ctx env sp_835)))
                                                            (if sp_837
                                                                (let ((sv_838 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_828 sv_830 sv_832 sv_834 sv_836 sv_838))
                                                                      sp_837))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_839 (c99ds-direct_declarator ctx env pos)))
          (if sp_839
              (let ((sv_840 (parse-ctx-res-val ctx)))
                (let ((sp_841 (peg-ds:lit1 ctx sp_839 #\( "(" "'('")))
                    (if sp_841
                        (let ((sv_842 (parse-ctx-res-val ctx)))
                          (let ((sp_843 (c99ds-ws ctx env sp_841)))
                              (if sp_843
                                  (let ((sv_844 (parse-ctx-res-val ctx)))
                                    (let ((sp_845 (let ((opt_847 (c99ds-identifier_list ctx env sp_843)))
                                              (if opt_847
                                                  opt_847
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_843)))))
                                        (if sp_845
                                            (let ((sv_846 (parse-ctx-res-val ctx)))
                                              (let ((sp_848 (peg-ds:lit1 ctx sp_845 #\) ")" "')'")))
                                                  (if sp_848
                                                      (let ((sv_849 (parse-ctx-res-val ctx)))
                                                        (let ((sp_850 (c99ds-ws ctx env sp_848)))
                                                            (if sp_850
                                                                (let ((sv_851 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_840 sv_842 sv_844 sv_846 sv_849 sv_851))
                                                                      sp_850))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_852 (c99ds-identifier ctx env pos)))
          (if sp_852
              (let ((sv_853 (parse-ctx-res-val ctx)))
                (let ((sp_854 (c99ds-ws ctx env sp_852)))
                    (if sp_854
                        (let ((sv_855 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_853 sv_855))
                              sp_854))
                        #f)))
              #f))
      (let ((sp_856 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_856
              (let ((sv_857 (parse-ctx-res-val ctx)))
                (let ((sp_858 (c99ds-ws ctx env sp_856)))
                    (if sp_858
                        (let ((sv_859 (parse-ctx-res-val ctx)))
                          (let ((sp_860 (c99ds-declarator ctx env sp_858)))
                              (if sp_860
                                  (let ((sv_861 (parse-ctx-res-val ctx)))
                                    (let ((sp_862 (peg-ds:lit1 ctx sp_860 #\) ")" "')'")))
                                        (if sp_862
                                            (let ((sv_863 (parse-ctx-res-val ctx)))
                                              (let ((sp_864 (c99ds-ws ctx env sp_862)))
                                                  (if sp_864
                                                      (let ((sv_865 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_857 sv_859 sv_861 sv_863 sv_865))
                                                            sp_864))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_866
          (c99ds-decorate-rule 'direct_declarator ctx env pos rdec_866 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: pointer [memo]
(define (c99ds-pointer ctx env pos)
  (peg-ds:rule-memo ctx 'pointer pos
    (lambda ()
      (let ((rdec_887 (let ((rp1_871 (let ((sp_873 (peg-ds:lit1 ctx pos #\* "*" "'*'")))
            (if sp_873
                (let ((sv_874 (parse-ctx-res-val ctx)))
                  (let ((sp_875 (c99ds-ws ctx env sp_873)))
                      (if sp_875
                          (let ((sv_876 (parse-ctx-res-val ctx)))
                            (let ((sp_877 (let ((opt_879 (c99ds-type_qualifier_list ctx env sp_875)))
                                      (if opt_879
                                          opt_879
                                          (begin (parse-ctx-res-val-set! ctx #f) sp_875)))))
                                (if sp_877
                                    (let ((sv_878 (parse-ctx-res-val ctx)))
                                      (begin
                                          (parse-ctx-res-val-set! ctx (list sv_874 sv_876 sv_878))
                                          sp_877))
                                    #f)))
                          #f)))
                #f))))
      (if rp1_871
          (let ((rv1_872 (parse-ctx-res-val ctx)))
            (if (<= rp1_871 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_872)) rp1_871)
                (let rloop_867 ((rcur_868 rp1_871) (racc_869 (list rv1_872)))
                  (let ((rnext_870 (let ((sp_880 (peg-ds:lit1 ctx rcur_868 #\* "*" "'*'")))
                    (if sp_880
                        (let ((sv_881 (parse-ctx-res-val ctx)))
                          (let ((sp_882 (c99ds-ws ctx env sp_880)))
                              (if sp_882
                                  (let ((sv_883 (parse-ctx-res-val ctx)))
                                    (let ((sp_884 (let ((opt_886 (c99ds-type_qualifier_list ctx env sp_882)))
                                              (if opt_886
                                                  opt_886
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_882)))))
                                        (if sp_884
                                            (let ((sv_885 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_881 sv_883 sv_885))
                                                  sp_884))
                                            #f)))
                                  #f)))
                        #f))))
                    (if (and rnext_870 (> rnext_870 rcur_868))
                        (rloop_867 rnext_870 (cons (parse-ctx-res-val ctx) racc_869))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_869)) rcur_868))))))
          #f))))
      (if rdec_887
          (c99ds-decorate-rule 'pointer ctx env pos rdec_887 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: type_qualifier_list [bare]
(define (c99ds-type_qualifier_list ctx env pos)
  (let ((rp1_892 (let ((sp_894 (c99ds-type_qualifier ctx env pos)))
            (if sp_894
                (let ((sv_895 (parse-ctx-res-val ctx)))
                  (let ((sp_896 (c99ds-ws ctx env sp_894)))
                      (if sp_896
                          (let ((sv_897 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_895 sv_897))
                                sp_896))
                          #f)))
                #f))))
      (if rp1_892
          (let ((rv1_893 (parse-ctx-res-val ctx)))
            (if (<= rp1_892 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_893)) rp1_892)
                (let rloop_888 ((rcur_889 rp1_892) (racc_890 (list rv1_893)))
                  (let ((rnext_891 (let ((sp_898 (c99ds-type_qualifier ctx env rcur_889)))
                    (if sp_898
                        (let ((sv_899 (parse-ctx-res-val ctx)))
                          (let ((sp_900 (c99ds-ws ctx env sp_898)))
                              (if sp_900
                                  (let ((sv_901 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_899 sv_901))
                                        sp_900))
                                  #f)))
                        #f))))
                    (if (and rnext_891 (> rnext_891 rcur_889))
                        (rloop_888 rnext_891 (cons (parse-ctx-res-val ctx) racc_890))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_890)) rcur_889))))))
          #f)))

;;; Rule: parameter_type_list [memo]
(define (c99ds-parameter_type_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_type_list pos
    (lambda ()
      (let ((rdec_915 (let ((sp_902 (c99ds-parameter_list ctx env pos)))
      (if sp_902
          (let ((sv_903 (parse-ctx-res-val ctx)))
            (let ((sp_904 (let ((opt_906 (let ((sp_907 (peg-ds:lit1 ctx sp_902 #\, "," "','")))
                            (if sp_907
                                (let ((sv_908 (parse-ctx-res-val ctx)))
                                  (let ((sp_909 (c99ds-ws ctx env sp_907)))
                                      (if sp_909
                                          (let ((sv_910 (parse-ctx-res-val ctx)))
                                            (let ((sp_911 (peg-ds:lit ctx sp_909 "..." 3 #\. "'...'")))
                                                (if sp_911
                                                    (let ((sv_912 (parse-ctx-res-val ctx)))
                                                      (let ((sp_913 (c99ds-ws ctx env sp_911)))
                                                          (if sp_913
                                                              (let ((sv_914 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_908 sv_910 sv_912 sv_914))
                                                                    sp_913))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_906
                          opt_906
                          (begin (parse-ctx-res-val-set! ctx #f) sp_902)))))
                (if sp_904
                    (let ((sv_905 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_903 sv_905))
                          sp_904))
                    #f)))
          #f))))
      (if rdec_915
          (c99ds-decorate-rule 'parameter_type_list ctx env pos rdec_915 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_list [memo]
(define (c99ds-parameter_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_list pos
    (lambda ()
      (let ((rdec_936 (let ((sp_916 (let ((np_918 (c99ds-parameter_declaration ctx env pos)))
            (if np_918
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_918)
                #f))))
      (if sp_916
          (let ((sv_917 (parse-ctx-res-val ctx)))
            (let ((sp_919 (let ((np_921 (let rloop_922 ((rcur_923 sp_916) (racc_924 '()))
                            (let ((rnext_925 (let ((sp_926 (peg-ds:lit1 ctx rcur_923 #\, "," "','")))
                                  (if sp_926
                                      (let ((sv_927 (parse-ctx-res-val ctx)))
                                        (let ((sp_928 (c99ds-ws ctx env sp_926)))
                                            (if sp_928
                                                (let ((sv_929 (parse-ctx-res-val ctx)))
                                                  (let ((sp_930 (let ((serr_932 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_933 (peg-ds:lit ctx sp_928 "..." 3 #\. "'...'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_932)
                                                              (if pred_933
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_928))))))
                                                      (if sp_930
                                                          (let ((sv_931 (parse-ctx-res-val ctx)))
                                                            (let ((sp_934 (c99ds-parameter_declaration ctx env sp_930)))
                                                                (if sp_934
                                                                    (let ((sv_935 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_927 sv_929 sv_931 sv_935))
                                                                          sp_934))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_925 (> rnext_925 rcur_923))
                                  (rloop_922 rnext_925 (cons (parse-ctx-res-val ctx) racc_924))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_924)) rcur_923))))))
                      (if np_921
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_921)
                          #f))))
                (if sp_919
                    (let ((sv_920 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_917 sv_920))
                          sp_919))
                    #f)))
          #f))))
      (if rdec_936
          (c99ds-decorate-rule 'parameter_list ctx env pos rdec_936 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_declaration [memo]
(define (c99ds-parameter_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_declaration pos
    (lambda ()
      (let ((rdec_958 (let ((sp_937 (c99ds-declaration_specifiers ctx env pos)))
      (if sp_937
          (let ((sv_938 (parse-ctx-res-val ctx)))
            (let ((sp_939 (let ((opt_941 (or
                            (let ((sp_942 (c99ds-declarator ctx env sp_937)))
                                (if sp_942
                                    (let ((sv_943 (parse-ctx-res-val ctx)))
                                      (let ((sp_944 (let rloop_946 ((rcur_947 sp_942) (racc_948 '()))
                                                (let ((rnext_949 (c99ds-gnu_attribute ctx env rcur_947)))
                                                  (if (and rnext_949 (> rnext_949 rcur_947))
                                                      (rloop_946 rnext_949 (cons (parse-ctx-res-val ctx) racc_948))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_948)) rcur_947))))))
                                          (if sp_944
                                              (let ((sv_945 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_943 sv_945))
                                                    sp_944))
                                              #f)))
                                    #f))
                            (let ((sp_950 (c99ds-abstract_declarator ctx env sp_937)))
                                (if sp_950
                                    (let ((sv_951 (parse-ctx-res-val ctx)))
                                      (let ((sp_952 (let rloop_954 ((rcur_955 sp_950) (racc_956 '()))
                                                (let ((rnext_957 (c99ds-gnu_attribute ctx env rcur_955)))
                                                  (if (and rnext_957 (> rnext_957 rcur_955))
                                                      (rloop_954 rnext_957 (cons (parse-ctx-res-val ctx) racc_956))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_956)) rcur_955))))))
                                          (if sp_952
                                              (let ((sv_953 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_951 sv_953))
                                                    sp_952))
                                              #f)))
                                    #f)))))
                      (if opt_941
                          opt_941
                          (begin (parse-ctx-res-val-set! ctx #f) sp_937)))))
                (if sp_939
                    (let ((sv_940 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_938 sv_940))
                          sp_939))
                    #f)))
          #f))))
      (if rdec_958
          (c99ds-decorate-rule 'parameter_declaration ctx env pos rdec_958 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: identifier_list [bare]
(define (c99ds-identifier_list ctx env pos)
  (let ((sp_959 (let ((np_961 (c99ds-identifier ctx env pos)))
            (if np_961
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_961)
                #f))))
      (if sp_959
          (let ((sv_960 (parse-ctx-res-val ctx)))
            (let ((sp_962 (c99ds-ws ctx env sp_959)))
                (if sp_962
                    (let ((sv_963 (parse-ctx-res-val ctx)))
                      (let ((sp_964 (let ((np_966 (let rloop_967 ((rcur_968 sp_962) (racc_969 '()))
                                      (let ((rnext_970 (let ((sp_971 (peg-ds:lit1 ctx rcur_968 #\, "," "','")))
                                            (if sp_971
                                                (let ((sv_972 (parse-ctx-res-val ctx)))
                                                  (let ((sp_973 (c99ds-ws ctx env sp_971)))
                                                      (if sp_973
                                                          (let ((sv_974 (parse-ctx-res-val ctx)))
                                                            (let ((sp_975 (c99ds-identifier ctx env sp_973)))
                                                                (if sp_975
                                                                    (let ((sv_976 (parse-ctx-res-val ctx)))
                                                                      (let ((sp_977 (c99ds-ws ctx env sp_975)))
                                                                          (if sp_977
                                                                              (let ((sv_978 (parse-ctx-res-val ctx)))
                                                                                (begin
                                                                                    (parse-ctx-res-val-set! ctx (list sv_972 sv_974 sv_976 sv_978))
                                                                                    sp_977))
                                                                              #f)))
                                                                    #f)))
                                                          #f)))
                                                #f))))
                                        (if (and rnext_970 (> rnext_970 rcur_968))
                                            (rloop_967 rnext_970 (cons (parse-ctx-res-val ctx) racc_969))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_969)) rcur_968))))))
                                (if np_966
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                                      np_966)
                                    #f))))
                          (if sp_964
                              (let ((sv_965 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_960 sv_963 sv_965))
                                    sp_964))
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
      (let ((rdec_1161 (or
      (let ((sp_979 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_979
              (let ((sv_980 (parse-ctx-res-val ctx)))
                (let ((sp_981 (peg-ds:lit1 ctx sp_979 #\[ "[" "'['")))
                    (if sp_981
                        (let ((sv_982 (parse-ctx-res-val ctx)))
                          (let ((sp_983 (c99ds-ws ctx env sp_981)))
                              (if sp_983
                                  (let ((sv_984 (parse-ctx-res-val ctx)))
                                    (let ((sp_985 (peg-ds:lit ctx sp_983 "static" 6 #\s "'static'")))
                                        (if sp_985
                                            (let ((sv_986 (parse-ctx-res-val ctx)))
                                              (let ((sp_987 (let ((serr_989 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_990 (c99ds-ident_cont ctx env sp_985)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_989)
                                                          (if pred_990
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_985))))))
                                                  (if sp_987
                                                      (let ((sv_988 (parse-ctx-res-val ctx)))
                                                        (let ((sp_991 (c99ds-ws ctx env sp_987)))
                                                            (if sp_991
                                                                (let ((sv_992 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_993 (let ((opt_995 (c99ds-type_qualifier_list ctx env sp_991)))
                                                                            (if opt_995
                                                                                opt_995
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_991)))))
                                                                      (if sp_993
                                                                          (let ((sv_994 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_996 (c99ds-assignment_expr ctx env sp_993)))
                                                                                (if sp_996
                                                                                    (let ((sv_997 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_998 (peg-ds:lit1 ctx sp_996 #\] "]" "']'")))
                                                                                          (if sp_998
                                                                                              (let ((sv_999 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1000 (c99ds-ws ctx env sp_998)))
                                                                                                    (if sp_1000
                                                                                                        (let ((sv_1001 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_980 sv_982 sv_984 sv_986 sv_988 sv_992 sv_994 sv_997 sv_999 sv_1001))
                                                                                                              sp_1000))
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
      (let ((sp_1002 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1002
              (let ((sv_1003 (parse-ctx-res-val ctx)))
                (let ((sp_1004 (peg-ds:lit1 ctx sp_1002 #\[ "[" "'['")))
                    (if sp_1004
                        (let ((sv_1005 (parse-ctx-res-val ctx)))
                          (let ((sp_1006 (c99ds-ws ctx env sp_1004)))
                              (if sp_1006
                                  (let ((sv_1007 (parse-ctx-res-val ctx)))
                                    (let ((sp_1008 (c99ds-type_qualifier_list ctx env sp_1006)))
                                        (if sp_1008
                                            (let ((sv_1009 (parse-ctx-res-val ctx)))
                                              (let ((sp_1010 (peg-ds:lit ctx sp_1008 "static" 6 #\s "'static'")))
                                                  (if sp_1010
                                                      (let ((sv_1011 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1012 (let ((serr_1014 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1015 (c99ds-ident_cont ctx env sp_1010)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1014)
                                                                    (if pred_1015
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1010))))))
                                                            (if sp_1012
                                                                (let ((sv_1013 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1016 (c99ds-ws ctx env sp_1012)))
                                                                      (if sp_1016
                                                                          (let ((sv_1017 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1018 (c99ds-assignment_expr ctx env sp_1016)))
                                                                                (if sp_1018
                                                                                    (let ((sv_1019 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1020 (peg-ds:lit1 ctx sp_1018 #\] "]" "']'")))
                                                                                          (if sp_1020
                                                                                              (let ((sv_1021 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1022 (c99ds-ws ctx env sp_1020)))
                                                                                                    (if sp_1022
                                                                                                        (let ((sv_1023 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1003 sv_1005 sv_1007 sv_1009 sv_1011 sv_1013 sv_1017 sv_1019 sv_1021 sv_1023))
                                                                                                              sp_1022))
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
      (let ((sp_1024 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1024
              (let ((sv_1025 (parse-ctx-res-val ctx)))
                (let ((sp_1026 (peg-ds:lit1 ctx sp_1024 #\[ "[" "'['")))
                    (if sp_1026
                        (let ((sv_1027 (parse-ctx-res-val ctx)))
                          (let ((sp_1028 (c99ds-ws ctx env sp_1026)))
                              (if sp_1028
                                  (let ((sv_1029 (parse-ctx-res-val ctx)))
                                    (let ((sp_1030 (let ((opt_1032 (c99ds-type_qualifier_list ctx env sp_1028)))
                                              (if opt_1032
                                                  opt_1032
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1028)))))
                                        (if sp_1030
                                            (let ((sv_1031 (parse-ctx-res-val ctx)))
                                              (let ((sp_1033 (peg-ds:lit1 ctx sp_1030 #\* "*" "'*'")))
                                                  (if sp_1033
                                                      (let ((sv_1034 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1035 (c99ds-ws ctx env sp_1033)))
                                                            (if sp_1035
                                                                (let ((sv_1036 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1037 (peg-ds:lit1 ctx sp_1035 #\] "]" "']'")))
                                                                      (if sp_1037
                                                                          (let ((sv_1038 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1039 (c99ds-ws ctx env sp_1037)))
                                                                                (if sp_1039
                                                                                    (let ((sv_1040 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_1025 sv_1027 sv_1029 sv_1031 sv_1034 sv_1036 sv_1038 sv_1040))
                                                                                          sp_1039))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1041 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1041
              (let ((sv_1042 (parse-ctx-res-val ctx)))
                (let ((sp_1043 (peg-ds:lit1 ctx sp_1041 #\[ "[" "'['")))
                    (if sp_1043
                        (let ((sv_1044 (parse-ctx-res-val ctx)))
                          (let ((sp_1045 (c99ds-ws ctx env sp_1043)))
                              (if sp_1045
                                  (let ((sv_1046 (parse-ctx-res-val ctx)))
                                    (let ((sp_1047 (let ((opt_1049 (c99ds-type_qualifier_list ctx env sp_1045)))
                                              (if opt_1049
                                                  opt_1049
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1045)))))
                                        (if sp_1047
                                            (let ((sv_1048 (parse-ctx-res-val ctx)))
                                              (let ((sp_1050 (let ((opt_1052 (c99ds-assignment_expr ctx env sp_1047)))
                                                        (if opt_1052
                                                            opt_1052
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1047)))))
                                                  (if sp_1050
                                                      (let ((sv_1051 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1053 (peg-ds:lit1 ctx sp_1050 #\] "]" "']'")))
                                                            (if sp_1053
                                                                (let ((sv_1054 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1055 (c99ds-ws ctx env sp_1053)))
                                                                      (if sp_1055
                                                                          (let ((sv_1056 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1042 sv_1044 sv_1046 sv_1048 sv_1051 sv_1054 sv_1056))
                                                                                sp_1055))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1057 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_1057
              (let ((sv_1058 (parse-ctx-res-val ctx)))
                (let ((sp_1059 (peg-ds:lit1 ctx sp_1057 #\( "(" "'('")))
                    (if sp_1059
                        (let ((sv_1060 (parse-ctx-res-val ctx)))
                          (let ((sp_1061 (c99ds-ws ctx env sp_1059)))
                              (if sp_1061
                                  (let ((sv_1062 (parse-ctx-res-val ctx)))
                                    (let ((sp_1063 (let ((opt_1065 (c99ds-parameter_type_list ctx env sp_1061)))
                                              (if opt_1065
                                                  opt_1065
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1061)))))
                                        (if sp_1063
                                            (let ((sv_1064 (parse-ctx-res-val ctx)))
                                              (let ((sp_1066 (peg-ds:lit1 ctx sp_1063 #\) ")" "')'")))
                                                  (if sp_1066
                                                      (let ((sv_1067 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1068 (c99ds-ws ctx env sp_1066)))
                                                            (if sp_1068
                                                                (let ((sv_1069 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1058 sv_1060 sv_1062 sv_1064 sv_1067 sv_1069))
                                                                      sp_1068))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1070 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1070
              (let ((sv_1071 (parse-ctx-res-val ctx)))
                (let ((sp_1072 (c99ds-ws ctx env sp_1070)))
                    (if sp_1072
                        (let ((sv_1073 (parse-ctx-res-val ctx)))
                          (let ((sp_1074 (c99ds-abstract_declarator ctx env sp_1072)))
                              (if sp_1074
                                  (let ((sv_1075 (parse-ctx-res-val ctx)))
                                    (let ((sp_1076 (peg-ds:lit1 ctx sp_1074 #\) ")" "')'")))
                                        (if sp_1076
                                            (let ((sv_1077 (parse-ctx-res-val ctx)))
                                              (let ((sp_1078 (c99ds-ws ctx env sp_1076)))
                                                  (if sp_1078
                                                      (let ((sv_1079 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1071 sv_1073 sv_1075 sv_1077 sv_1079))
                                                            sp_1078))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1080 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1080
              (let ((sv_1081 (parse-ctx-res-val ctx)))
                (let ((sp_1082 (c99ds-ws ctx env sp_1080)))
                    (if sp_1082
                        (let ((sv_1083 (parse-ctx-res-val ctx)))
                          (let ((sp_1084 (peg-ds:lit ctx sp_1082 "static" 6 #\s "'static'")))
                              (if sp_1084
                                  (let ((sv_1085 (parse-ctx-res-val ctx)))
                                    (let ((sp_1086 (let ((serr_1088 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1089 (c99ds-ident_cont ctx env sp_1084)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1088)
                                                (if pred_1089
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1084))))))
                                        (if sp_1086
                                            (let ((sv_1087 (parse-ctx-res-val ctx)))
                                              (let ((sp_1090 (c99ds-ws ctx env sp_1086)))
                                                  (if sp_1090
                                                      (let ((sv_1091 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1092 (let ((opt_1094 (c99ds-type_qualifier_list ctx env sp_1090)))
                                                                  (if opt_1094
                                                                      opt_1094
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1090)))))
                                                            (if sp_1092
                                                                (let ((sv_1093 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1095 (c99ds-assignment_expr ctx env sp_1092)))
                                                                      (if sp_1095
                                                                          (let ((sv_1096 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1097 (peg-ds:lit1 ctx sp_1095 #\] "]" "']'")))
                                                                                (if sp_1097
                                                                                    (let ((sv_1098 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1099 (c99ds-ws ctx env sp_1097)))
                                                                                          (if sp_1099
                                                                                              (let ((sv_1100 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1081 sv_1083 sv_1085 sv_1087 sv_1091 sv_1093 sv_1096 sv_1098 sv_1100))
                                                                                                    sp_1099))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1101 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1101
              (let ((sv_1102 (parse-ctx-res-val ctx)))
                (let ((sp_1103 (c99ds-ws ctx env sp_1101)))
                    (if sp_1103
                        (let ((sv_1104 (parse-ctx-res-val ctx)))
                          (let ((sp_1105 (c99ds-type_qualifier_list ctx env sp_1103)))
                              (if sp_1105
                                  (let ((sv_1106 (parse-ctx-res-val ctx)))
                                    (let ((sp_1107 (peg-ds:lit ctx sp_1105 "static" 6 #\s "'static'")))
                                        (if sp_1107
                                            (let ((sv_1108 (parse-ctx-res-val ctx)))
                                              (let ((sp_1109 (let ((serr_1111 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1112 (c99ds-ident_cont ctx env sp_1107)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1111)
                                                          (if pred_1112
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1107))))))
                                                  (if sp_1109
                                                      (let ((sv_1110 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1113 (c99ds-ws ctx env sp_1109)))
                                                            (if sp_1113
                                                                (let ((sv_1114 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1115 (c99ds-assignment_expr ctx env sp_1113)))
                                                                      (if sp_1115
                                                                          (let ((sv_1116 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1117 (peg-ds:lit1 ctx sp_1115 #\] "]" "']'")))
                                                                                (if sp_1117
                                                                                    (let ((sv_1118 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1119 (c99ds-ws ctx env sp_1117)))
                                                                                          (if sp_1119
                                                                                              (let ((sv_1120 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1102 sv_1104 sv_1106 sv_1108 sv_1110 sv_1114 sv_1116 sv_1118 sv_1120))
                                                                                                    sp_1119))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1121 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1121
              (let ((sv_1122 (parse-ctx-res-val ctx)))
                (let ((sp_1123 (c99ds-ws ctx env sp_1121)))
                    (if sp_1123
                        (let ((sv_1124 (parse-ctx-res-val ctx)))
                          (let ((sp_1125 (let ((opt_1127 (c99ds-type_qualifier_list ctx env sp_1123)))
                                    (if opt_1127
                                        opt_1127
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1123)))))
                              (if sp_1125
                                  (let ((sv_1126 (parse-ctx-res-val ctx)))
                                    (let ((sp_1128 (peg-ds:lit1 ctx sp_1125 #\* "*" "'*'")))
                                        (if sp_1128
                                            (let ((sv_1129 (parse-ctx-res-val ctx)))
                                              (let ((sp_1130 (c99ds-ws ctx env sp_1128)))
                                                  (if sp_1130
                                                      (let ((sv_1131 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1132 (peg-ds:lit1 ctx sp_1130 #\] "]" "']'")))
                                                            (if sp_1132
                                                                (let ((sv_1133 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1134 (c99ds-ws ctx env sp_1132)))
                                                                      (if sp_1134
                                                                          (let ((sv_1135 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1122 sv_1124 sv_1126 sv_1129 sv_1131 sv_1133 sv_1135))
                                                                                sp_1134))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1136 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1136
              (let ((sv_1137 (parse-ctx-res-val ctx)))
                (let ((sp_1138 (c99ds-ws ctx env sp_1136)))
                    (if sp_1138
                        (let ((sv_1139 (parse-ctx-res-val ctx)))
                          (let ((sp_1140 (let ((opt_1142 (c99ds-type_qualifier_list ctx env sp_1138)))
                                    (if opt_1142
                                        opt_1142
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1138)))))
                              (if sp_1140
                                  (let ((sv_1141 (parse-ctx-res-val ctx)))
                                    (let ((sp_1143 (let ((opt_1145 (c99ds-assignment_expr ctx env sp_1140)))
                                              (if opt_1145
                                                  opt_1145
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1140)))))
                                        (if sp_1143
                                            (let ((sv_1144 (parse-ctx-res-val ctx)))
                                              (let ((sp_1146 (peg-ds:lit1 ctx sp_1143 #\] "]" "']'")))
                                                  (if sp_1146
                                                      (let ((sv_1147 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1148 (c99ds-ws ctx env sp_1146)))
                                                            (if sp_1148
                                                                (let ((sv_1149 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1137 sv_1139 sv_1141 sv_1144 sv_1147 sv_1149))
                                                                      sp_1148))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1150 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1150
              (let ((sv_1151 (parse-ctx-res-val ctx)))
                (let ((sp_1152 (c99ds-ws ctx env sp_1150)))
                    (if sp_1152
                        (let ((sv_1153 (parse-ctx-res-val ctx)))
                          (let ((sp_1154 (let ((opt_1156 (c99ds-parameter_type_list ctx env sp_1152)))
                                    (if opt_1156
                                        opt_1156
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1152)))))
                              (if sp_1154
                                  (let ((sv_1155 (parse-ctx-res-val ctx)))
                                    (let ((sp_1157 (peg-ds:lit1 ctx sp_1154 #\) ")" "')'")))
                                        (if sp_1157
                                            (let ((sv_1158 (parse-ctx-res-val ctx)))
                                              (let ((sp_1159 (c99ds-ws ctx env sp_1157)))
                                                  (if sp_1159
                                                      (let ((sv_1160 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1151 sv_1153 sv_1155 sv_1158 sv_1160))
                                                            sp_1159))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1161
          (c99ds-decorate-rule 'direct_abstract_declarator ctx env pos rdec_1161 (parse-ctx-res-val ctx))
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
      (let ((rdec_1174 (let ((sp_1162 (let ((rp1_1168 (c99ds-designator ctx env pos)))
            (if rp1_1168
                (let ((rv1_1169 (parse-ctx-res-val ctx)))
                  (if (<= rp1_1168 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_1169)) rp1_1168)
                      (let rloop_1164 ((rcur_1165 rp1_1168) (racc_1166 (list rv1_1169)))
                        (let ((rnext_1167 (c99ds-designator ctx env rcur_1165)))
                          (if (and rnext_1167 (> rnext_1167 rcur_1165))
                              (rloop_1164 rnext_1167 (cons (parse-ctx-res-val ctx) racc_1166))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_1166)) rcur_1165))))))
                #f))))
      (if sp_1162
          (let ((sv_1163 (parse-ctx-res-val ctx)))
            (let ((sp_1170 (peg-ds:lit1 ctx sp_1162 #\= "=" "'='")))
                (if sp_1170
                    (let ((sv_1171 (parse-ctx-res-val ctx)))
                      (let ((sp_1172 (c99ds-ws ctx env sp_1170)))
                          (if sp_1172
                              (let ((sv_1173 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1163 sv_1171 sv_1173))
                                    sp_1172))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1174
          (c99ds-decorate-rule 'designation ctx env pos rdec_1174 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: designator [memo]
(define (c99ds-designator ctx env pos)
  (peg-ds:rule-memo ctx 'designator pos
    (lambda ()
      (let ((rdec_1193 (or
      (let ((sp_1175 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1175
              (let ((sv_1176 (parse-ctx-res-val ctx)))
                (let ((sp_1177 (c99ds-ws ctx env sp_1175)))
                    (if sp_1177
                        (let ((sv_1178 (parse-ctx-res-val ctx)))
                          (let ((sp_1179 (c99ds-constant_expr ctx env sp_1177)))
                              (if sp_1179
                                  (let ((sv_1180 (parse-ctx-res-val ctx)))
                                    (let ((sp_1181 (peg-ds:lit1 ctx sp_1179 #\] "]" "']'")))
                                        (if sp_1181
                                            (let ((sv_1182 (parse-ctx-res-val ctx)))
                                              (let ((sp_1183 (c99ds-ws ctx env sp_1181)))
                                                  (if sp_1183
                                                      (let ((sv_1184 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1176 sv_1178 sv_1180 sv_1182 sv_1184))
                                                            sp_1183))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1185 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1185
              (let ((sv_1186 (parse-ctx-res-val ctx)))
                (let ((sp_1187 (c99ds-ws ctx env sp_1185)))
                    (if sp_1187
                        (let ((sv_1188 (parse-ctx-res-val ctx)))
                          (let ((sp_1189 (c99ds-identifier ctx env sp_1187)))
                              (if sp_1189
                                  (let ((sv_1190 (parse-ctx-res-val ctx)))
                                    (let ((sp_1191 (c99ds-ws ctx env sp_1189)))
                                        (if sp_1191
                                            (let ((sv_1192 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1186 sv_1188 sv_1190 sv_1192))
                                                  sp_1191))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1193
          (c99ds-decorate-rule 'designator ctx env pos rdec_1193 (parse-ctx-res-val ctx))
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
  (let ((sp_1194 (or
            (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
            (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
            (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'")
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'")
            (peg-ds:lit ctx pos "goto" 4 #\g "'goto'"))))
      (if sp_1194
          (let ((sv_1195 (parse-ctx-res-val ctx)))
            (let ((sp_1196 (let ((serr_1198 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1199 (c99ds-ident_cont ctx env sp_1194)))
                        (parse-ctx-suppress-err?-set! ctx serr_1198)
                        (if pred_1199
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1194))))))
                (if sp_1196
                    (let ((sv_1197 (parse-ctx-res-val ctx)))
                      (let ((sp_1200 (c99ds-ws ctx env sp_1196)))
                          (if sp_1200
                              (let ((sv_1201 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1195 sv_1197 sv_1201))
                                    sp_1200))
                              #f)))
                    #f)))
          #f)))

;;; Rule: asm_goto_labels [memo]
(define (c99ds-asm_goto_labels ctx env pos)
  (peg-ds:rule-memo ctx 'asm_goto_labels pos
    (lambda ()
      (let ((sp_1202 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1202
          (let ((sv_1203 (parse-ctx-res-val ctx)))
            (let ((sp_1204 (c99ds-ws ctx env sp_1202)))
                (if sp_1204
                    (let ((sv_1205 (parse-ctx-res-val ctx)))
                      (let ((sp_1206 (let ((opt_1208 (let ((sp_1209 (c99ds-identifier ctx env sp_1204)))
                                      (if sp_1209
                                          (let ((sv_1210 (parse-ctx-res-val ctx)))
                                            (let ((sp_1211 (c99ds-ws ctx env sp_1209)))
                                                (if sp_1211
                                                    (let ((sv_1212 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1213 (let rloop_1215 ((rcur_1216 sp_1211) (racc_1217 '()))
                                                                (let ((rnext_1218 (let ((sp_1219 (peg-ds:lit1 ctx rcur_1216 #\, "," "','")))
                                                                      (if sp_1219
                                                                          (let ((sv_1220 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1221 (c99ds-ws ctx env sp_1219)))
                                                                                (if sp_1221
                                                                                    (let ((sv_1222 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1223 (c99ds-identifier ctx env sp_1221)))
                                                                                          (if sp_1223
                                                                                              (let ((sv_1224 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1225 (c99ds-ws ctx env sp_1223)))
                                                                                                    (if sp_1225
                                                                                                        (let ((sv_1226 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1220 sv_1222 sv_1224 sv_1226))
                                                                                                              sp_1225))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f))))
                                                                  (if (and rnext_1218 (> rnext_1218 rcur_1216))
                                                                      (rloop_1215 rnext_1218 (cons (parse-ctx-res-val ctx) racc_1217))
                                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1217)) rcur_1216))))))
                                                          (if sp_1213
                                                              (let ((sv_1214 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_1210 sv_1212 sv_1214))
                                                                    sp_1213))
                                                              #f)))
                                                    #f)))
                                          #f))))
                                (if opt_1208
                                    opt_1208
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1204)))))
                          (if sp_1206
                              (let ((sv_1207 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1203 sv_1205 sv_1207))
                                    sp_1206))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: asm_stmt [memo]
(define (c99ds-asm_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'asm_stmt pos
    (lambda ()
      (let ((rdec_1267 (let ((sp_1227 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_1227
          (let ((sv_1228 (parse-ctx-res-val ctx)))
            (let ((sp_1229 (let ((serr_1231 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1232 (c99ds-ident_cont ctx env sp_1227)))
                        (parse-ctx-suppress-err?-set! ctx serr_1231)
                        (if pred_1232
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1227))))))
                (if sp_1229
                    (let ((sv_1230 (parse-ctx-res-val ctx)))
                      (let ((sp_1233 (c99ds-ws ctx env sp_1229)))
                          (if sp_1233
                              (let ((sv_1234 (parse-ctx-res-val ctx)))
                                (let ((sp_1235 (let rloop_1237 ((rcur_1238 sp_1233) (racc_1239 '()))
                                          (let ((rnext_1240 (c99ds-asm_qual ctx env rcur_1238)))
                                            (if (and rnext_1240 (> rnext_1240 rcur_1238))
                                                (rloop_1237 rnext_1240 (cons (parse-ctx-res-val ctx) racc_1239))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1239)) rcur_1238))))))
                                    (if sp_1235
                                        (let ((sv_1236 (parse-ctx-res-val ctx)))
                                          (let ((sp_1241 (peg-ds:lit1 ctx sp_1235 #\( "(" "'('")))
                                              (if sp_1241
                                                  (let ((sv_1242 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1243 (c99ds-ws ctx env sp_1241)))
                                                        (if sp_1243
                                                            (let ((sv_1244 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1245 (c99ds-asm_template ctx env sp_1243)))
                                                                  (if sp_1245
                                                                      (let ((sv_1246 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1247 (let ((opt_1249 (c99ds-asm_outputs ctx env sp_1245)))
                                                                                  (if opt_1249
                                                                                      opt_1249
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1245)))))
                                                                            (if sp_1247
                                                                                (let ((sv_1248 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1250 (let ((opt_1252 (c99ds-asm_inputs ctx env sp_1247)))
                                                                                            (if opt_1252
                                                                                                opt_1252
                                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1247)))))
                                                                                      (if sp_1250
                                                                                          (let ((sv_1251 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1253 (let ((opt_1255 (c99ds-asm_clobbers ctx env sp_1250)))
                                                                                                      (if opt_1255
                                                                                                          opt_1255
                                                                                                          (begin (parse-ctx-res-val-set! ctx #f) sp_1250)))))
                                                                                                (if sp_1253
                                                                                                    (let ((sv_1254 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1256 (let ((opt_1258 (c99ds-asm_goto_labels ctx env sp_1253)))
                                                                                                                (if opt_1258
                                                                                                                    opt_1258
                                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1253)))))
                                                                                                          (if sp_1256
                                                                                                              (let ((sv_1257 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_1259 (peg-ds:lit1 ctx sp_1256 #\) ")" "')'")))
                                                                                                                    (if sp_1259
                                                                                                                        (let ((sv_1260 (parse-ctx-res-val ctx)))
                                                                                                                          (let ((sp_1261 (c99ds-ws ctx env sp_1259)))
                                                                                                                              (if sp_1261
                                                                                                                                  (let ((sv_1262 (parse-ctx-res-val ctx)))
                                                                                                                                    (let ((sp_1263 (peg-ds:lit1 ctx sp_1261 #\; ";" "';'")))
                                                                                                                                        (if sp_1263
                                                                                                                                            (let ((sv_1264 (parse-ctx-res-val ctx)))
                                                                                                                                              (let ((sp_1265 (c99ds-ws ctx env sp_1263)))
                                                                                                                                                  (if sp_1265
                                                                                                                                                      (let ((sv_1266 (parse-ctx-res-val ctx)))
                                                                                                                                                        (begin
                                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1228 sv_1230 sv_1234 sv_1236 sv_1242 sv_1244 sv_1246 sv_1248 sv_1251 sv_1254 sv_1257 sv_1260 sv_1262 sv_1264 sv_1266))
                                                                                                                                                            sp_1265))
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
      (if rdec_1267
          (c99ds-decorate-rule 'asm_stmt ctx env pos rdec_1267 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_template [memo]
(define (c99ds-asm_template ctx env pos)
  (peg-ds:rule-memo ctx 'asm_template pos
    (lambda ()
      (let ((rdec_1282 (let ((rp1_1272 (let ((sp_1274 (c99ds-string_literal ctx env pos)))
            (if sp_1274
                (let ((sv_1275 (parse-ctx-res-val ctx)))
                  (let ((sp_1276 (c99ds-ws ctx env sp_1274)))
                      (if sp_1276
                          (let ((sv_1277 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_1275 sv_1277))
                                sp_1276))
                          #f)))
                #f))))
      (if rp1_1272
          (let ((rv1_1273 (parse-ctx-res-val ctx)))
            (if (<= rp1_1272 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_1273)) rp1_1272)
                (let rloop_1268 ((rcur_1269 rp1_1272) (racc_1270 (list rv1_1273)))
                  (let ((rnext_1271 (let ((sp_1278 (c99ds-string_literal ctx env rcur_1269)))
                    (if sp_1278
                        (let ((sv_1279 (parse-ctx-res-val ctx)))
                          (let ((sp_1280 (c99ds-ws ctx env sp_1278)))
                              (if sp_1280
                                  (let ((sv_1281 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_1279 sv_1281))
                                        sp_1280))
                                  #f)))
                        #f))))
                    (if (and rnext_1271 (> rnext_1271 rcur_1269))
                        (rloop_1268 rnext_1271 (cons (parse-ctx-res-val ctx) racc_1270))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_1270)) rcur_1269))))))
          #f))))
      (if rdec_1282
          (c99ds-decorate-rule 'asm_template ctx env pos rdec_1282 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_outputs [memo]
(define (c99ds-asm_outputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_outputs pos
    (lambda ()
      (let ((rdec_1290 (let ((sp_1283 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1283
          (let ((sv_1284 (parse-ctx-res-val ctx)))
            (let ((sp_1285 (c99ds-ws ctx env sp_1283)))
                (if sp_1285
                    (let ((sv_1286 (parse-ctx-res-val ctx)))
                      (let ((sp_1287 (let ((opt_1289 (c99ds-asm_operand_list ctx env sp_1285)))
                                (if opt_1289
                                    opt_1289
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1285)))))
                          (if sp_1287
                              (let ((sv_1288 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1284 sv_1286 sv_1288))
                                    sp_1287))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1290
          (c99ds-decorate-rule 'asm_outputs ctx env pos rdec_1290 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_inputs [memo]
(define (c99ds-asm_inputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_inputs pos
    (lambda ()
      (let ((rdec_1298 (let ((sp_1291 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1291
          (let ((sv_1292 (parse-ctx-res-val ctx)))
            (let ((sp_1293 (c99ds-ws ctx env sp_1291)))
                (if sp_1293
                    (let ((sv_1294 (parse-ctx-res-val ctx)))
                      (let ((sp_1295 (let ((opt_1297 (c99ds-asm_operand_list ctx env sp_1293)))
                                (if opt_1297
                                    opt_1297
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1293)))))
                          (if sp_1295
                              (let ((sv_1296 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1292 sv_1294 sv_1296))
                                    sp_1295))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1298
          (c99ds-decorate-rule 'asm_inputs ctx env pos rdec_1298 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobbers [memo]
(define (c99ds-asm_clobbers ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobbers pos
    (lambda ()
      (let ((rdec_1306 (let ((sp_1299 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1299
          (let ((sv_1300 (parse-ctx-res-val ctx)))
            (let ((sp_1301 (c99ds-ws ctx env sp_1299)))
                (if sp_1301
                    (let ((sv_1302 (parse-ctx-res-val ctx)))
                      (let ((sp_1303 (let ((opt_1305 (c99ds-asm_clobber_list ctx env sp_1301)))
                                (if opt_1305
                                    opt_1305
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1301)))))
                          (if sp_1303
                              (let ((sv_1304 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1300 sv_1302 sv_1304))
                                    sp_1303))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1306
          (c99ds-decorate-rule 'asm_clobbers ctx env pos rdec_1306 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand_list [memo]
(define (c99ds-asm_operand_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand_list pos
    (lambda ()
      (let ((rdec_1323 (let ((sp_1307 (let ((np_1309 (c99ds-asm_operand ctx env pos)))
            (if np_1309
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1309)
                #f))))
      (if sp_1307
          (let ((sv_1308 (parse-ctx-res-val ctx)))
            (let ((sp_1310 (let ((np_1312 (let rloop_1313 ((rcur_1314 sp_1307) (racc_1315 '()))
                            (let ((rnext_1316 (let ((sp_1317 (peg-ds:lit1 ctx rcur_1314 #\, "," "','")))
                                  (if sp_1317
                                      (let ((sv_1318 (parse-ctx-res-val ctx)))
                                        (let ((sp_1319 (c99ds-ws ctx env sp_1317)))
                                            (if sp_1319
                                                (let ((sv_1320 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1321 (c99ds-asm_operand ctx env sp_1319)))
                                                      (if sp_1321
                                                          (let ((sv_1322 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1318 sv_1320 sv_1322))
                                                                sp_1321))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1316 (> rnext_1316 rcur_1314))
                                  (rloop_1313 rnext_1316 (cons (parse-ctx-res-val ctx) racc_1315))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1315)) rcur_1314))))))
                      (if np_1312
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1312)
                          #f))))
                (if sp_1310
                    (let ((sv_1311 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1308 sv_1311))
                          sp_1310))
                    #f)))
          #f))))
      (if rdec_1323
          (c99ds-decorate-rule 'asm_operand_list ctx env pos rdec_1323 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand [memo]
(define (c99ds-asm_operand ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand pos
    (lambda ()
      (let ((rdec_1351 (let ((sp_1324 (let ((opt_1326 (let ((sp_1327 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
                  (if sp_1327
                      (let ((sv_1328 (parse-ctx-res-val ctx)))
                        (let ((sp_1329 (c99ds-ws ctx env sp_1327)))
                            (if sp_1329
                                (let ((sv_1330 (parse-ctx-res-val ctx)))
                                  (let ((sp_1331 (c99ds-identifier ctx env sp_1329)))
                                      (if sp_1331
                                          (let ((sv_1332 (parse-ctx-res-val ctx)))
                                            (let ((sp_1333 (c99ds-ws ctx env sp_1331)))
                                                (if sp_1333
                                                    (let ((sv_1334 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1335 (peg-ds:lit1 ctx sp_1333 #\] "]" "']'")))
                                                          (if sp_1335
                                                              (let ((sv_1336 (parse-ctx-res-val ctx)))
                                                                (let ((sp_1337 (c99ds-ws ctx env sp_1335)))
                                                                    (if sp_1337
                                                                        (let ((sv_1338 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_1328 sv_1330 sv_1332 sv_1334 sv_1336 sv_1338))
                                                                              sp_1337))
                                                                        #f)))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f)))
                      #f))))
            (if opt_1326
                opt_1326
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1324
          (let ((sv_1325 (parse-ctx-res-val ctx)))
            (let ((sp_1339 (c99ds-asm_template ctx env sp_1324)))
                (if sp_1339
                    (let ((sv_1340 (parse-ctx-res-val ctx)))
                      (let ((sp_1341 (peg-ds:lit1 ctx sp_1339 #\( "(" "'('")))
                          (if sp_1341
                              (let ((sv_1342 (parse-ctx-res-val ctx)))
                                (let ((sp_1343 (c99ds-ws ctx env sp_1341)))
                                    (if sp_1343
                                        (let ((sv_1344 (parse-ctx-res-val ctx)))
                                          (let ((sp_1345 (c99ds-expr ctx env sp_1343)))
                                              (if sp_1345
                                                  (let ((sv_1346 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1347 (peg-ds:lit1 ctx sp_1345 #\) ")" "')'")))
                                                        (if sp_1347
                                                            (let ((sv_1348 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1349 (c99ds-ws ctx env sp_1347)))
                                                                  (if sp_1349
                                                                      (let ((sv_1350 (parse-ctx-res-val ctx)))
                                                                        (begin
                                                                            (parse-ctx-res-val-set! ctx (list sv_1325 sv_1340 sv_1342 sv_1344 sv_1346 sv_1348 sv_1350))
                                                                            sp_1349))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1351
          (c99ds-decorate-rule 'asm_operand ctx env pos rdec_1351 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobber_list [memo]
(define (c99ds-asm_clobber_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobber_list pos
    (lambda ()
      (let ((rdec_1368 (let ((sp_1352 (let ((np_1354 (c99ds-asm_template ctx env pos)))
            (if np_1354
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1354)
                #f))))
      (if sp_1352
          (let ((sv_1353 (parse-ctx-res-val ctx)))
            (let ((sp_1355 (let ((np_1357 (let rloop_1358 ((rcur_1359 sp_1352) (racc_1360 '()))
                            (let ((rnext_1361 (let ((sp_1362 (peg-ds:lit1 ctx rcur_1359 #\, "," "','")))
                                  (if sp_1362
                                      (let ((sv_1363 (parse-ctx-res-val ctx)))
                                        (let ((sp_1364 (c99ds-ws ctx env sp_1362)))
                                            (if sp_1364
                                                (let ((sv_1365 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1366 (c99ds-asm_template ctx env sp_1364)))
                                                      (if sp_1366
                                                          (let ((sv_1367 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1363 sv_1365 sv_1367))
                                                                sp_1366))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1361 (> rnext_1361 rcur_1359))
                                  (rloop_1358 rnext_1361 (cons (parse-ctx-res-val ctx) racc_1360))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1360)) rcur_1359))))))
                      (if np_1357
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1357)
                          #f))))
                (if sp_1355
                    (let ((sv_1356 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1353 sv_1356))
                          sp_1355))
                    #f)))
          #f))))
      (if rdec_1368
          (c99ds-decorate-rule 'asm_clobber_list ctx env pos rdec_1368 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: labeled_stmt [memo]
(define (c99ds-labeled_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'labeled_stmt pos
    (lambda ()
      (let ((rdec_1409 (or
      (let ((sp_1369 (peg-ds:lit ctx pos "case" 4 #\c "'case'")))
          (if sp_1369
              (let ((sv_1370 (parse-ctx-res-val ctx)))
                (let ((sp_1371 (let ((serr_1373 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1374 (c99ds-ident_cont ctx env sp_1369)))
                            (parse-ctx-suppress-err?-set! ctx serr_1373)
                            (if pred_1374
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1369))))))
                    (if sp_1371
                        (let ((sv_1372 (parse-ctx-res-val ctx)))
                          (let ((sp_1375 (c99ds-ws ctx env sp_1371)))
                              (if sp_1375
                                  (let ((sv_1376 (parse-ctx-res-val ctx)))
                                    (let ((sp_1377 (c99ds-constant_expr ctx env sp_1375)))
                                        (if sp_1377
                                            (let ((sv_1378 (parse-ctx-res-val ctx)))
                                              (let ((sp_1379 (peg-ds:lit1 ctx sp_1377 #\: ":" "':'")))
                                                  (if sp_1379
                                                      (let ((sv_1380 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1381 (c99ds-ws ctx env sp_1379)))
                                                            (if sp_1381
                                                                (let ((sv_1382 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1383 (c99ds-stmt ctx env sp_1381)))
                                                                      (if sp_1383
                                                                          (let ((sv_1384 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1370 sv_1372 sv_1376 sv_1378 sv_1380 sv_1382 sv_1384))
                                                                                sp_1383))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1385 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1385
              (let ((sv_1386 (parse-ctx-res-val ctx)))
                (let ((sp_1387 (let ((serr_1389 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1390 (c99ds-ident_cont ctx env sp_1385)))
                            (parse-ctx-suppress-err?-set! ctx serr_1389)
                            (if pred_1390
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1385))))))
                    (if sp_1387
                        (let ((sv_1388 (parse-ctx-res-val ctx)))
                          (let ((sp_1391 (c99ds-ws ctx env sp_1387)))
                              (if sp_1391
                                  (let ((sv_1392 (parse-ctx-res-val ctx)))
                                    (let ((sp_1393 (peg-ds:lit1 ctx sp_1391 #\: ":" "':'")))
                                        (if sp_1393
                                            (let ((sv_1394 (parse-ctx-res-val ctx)))
                                              (let ((sp_1395 (c99ds-ws ctx env sp_1393)))
                                                  (if sp_1395
                                                      (let ((sv_1396 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1397 (c99ds-stmt ctx env sp_1395)))
                                                            (if sp_1397
                                                                (let ((sv_1398 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1386 sv_1388 sv_1392 sv_1394 sv_1396 sv_1398))
                                                                      sp_1397))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1399 (c99ds-identifier ctx env pos)))
          (if sp_1399
              (let ((sv_1400 (parse-ctx-res-val ctx)))
                (let ((sp_1401 (c99ds-ws ctx env sp_1399)))
                    (if sp_1401
                        (let ((sv_1402 (parse-ctx-res-val ctx)))
                          (let ((sp_1403 (peg-ds:lit1 ctx sp_1401 #\: ":" "':'")))
                              (if sp_1403
                                  (let ((sv_1404 (parse-ctx-res-val ctx)))
                                    (let ((sp_1405 (c99ds-ws ctx env sp_1403)))
                                        (if sp_1405
                                            (let ((sv_1406 (parse-ctx-res-val ctx)))
                                              (let ((sp_1407 (c99ds-stmt ctx env sp_1405)))
                                                  (if sp_1407
                                                      (let ((sv_1408 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1400 sv_1402 sv_1404 sv_1406 sv_1408))
                                                            sp_1407))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1409
          (c99ds-decorate-rule 'labeled_stmt ctx env pos rdec_1409 (parse-ctx-res-val ctx))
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
      (let ((rdec_1463 (or
      (let ((sp_1410 (peg-ds:lit ctx pos "if" 2 #\i "'if'")))
          (if sp_1410
              (let ((sv_1411 (parse-ctx-res-val ctx)))
                (let ((sp_1412 (let ((serr_1414 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1415 (c99ds-ident_cont ctx env sp_1410)))
                            (parse-ctx-suppress-err?-set! ctx serr_1414)
                            (if pred_1415
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1410))))))
                    (if sp_1412
                        (let ((sv_1413 (parse-ctx-res-val ctx)))
                          (let ((sp_1416 (c99ds-ws ctx env sp_1412)))
                              (if sp_1416
                                  (let ((sv_1417 (parse-ctx-res-val ctx)))
                                    (let ((sp_1418 (peg-ds:lit1 ctx sp_1416 #\( "(" "'('")))
                                        (if sp_1418
                                            (let ((sv_1419 (parse-ctx-res-val ctx)))
                                              (let ((sp_1420 (c99ds-ws ctx env sp_1418)))
                                                  (if sp_1420
                                                      (let ((sv_1421 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1422 (c99ds-expr ctx env sp_1420)))
                                                            (if sp_1422
                                                                (let ((sv_1423 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1424 (peg-ds:lit1 ctx sp_1422 #\) ")" "')'")))
                                                                      (if sp_1424
                                                                          (let ((sv_1425 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1426 (c99ds-ws ctx env sp_1424)))
                                                                                (if sp_1426
                                                                                    (let ((sv_1427 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1428 (c99ds-stmt ctx env sp_1426)))
                                                                                          (if sp_1428
                                                                                              (let ((sv_1429 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1430 (let ((opt_1432 (let ((sp_1433 (peg-ds:lit ctx sp_1428 "else" 4 #\e "'else'")))
                                                                                                                (if sp_1433
                                                                                                                    (let ((sv_1434 (parse-ctx-res-val ctx)))
                                                                                                                      (let ((sp_1435 (let ((serr_1437 (parse-ctx-suppress-err? ctx)))
                                                                                                                                (parse-ctx-suppress-err?-set! ctx #t)
                                                                                                                                (let ((pred_1438 (c99ds-ident_cont ctx env sp_1433)))
                                                                                                                                  (parse-ctx-suppress-err?-set! ctx serr_1437)
                                                                                                                                  (if pred_1438
                                                                                                                                      #f
                                                                                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1433))))))
                                                                                                                          (if sp_1435
                                                                                                                              (let ((sv_1436 (parse-ctx-res-val ctx)))
                                                                                                                                (let ((sp_1439 (c99ds-ws ctx env sp_1435)))
                                                                                                                                    (if sp_1439
                                                                                                                                        (let ((sv_1440 (parse-ctx-res-val ctx)))
                                                                                                                                          (let ((sp_1441 (c99ds-stmt ctx env sp_1439)))
                                                                                                                                              (if sp_1441
                                                                                                                                                  (let ((sv_1442 (parse-ctx-res-val ctx)))
                                                                                                                                                    (begin
                                                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_1434 sv_1436 sv_1440 sv_1442))
                                                                                                                                                        sp_1441))
                                                                                                                                                  #f)))
                                                                                                                                        #f)))
                                                                                                                              #f)))
                                                                                                                    #f))))
                                                                                                          (if opt_1432
                                                                                                              opt_1432
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1428)))))
                                                                                                    (if sp_1430
                                                                                                        (let ((sv_1431 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1411 sv_1413 sv_1417 sv_1419 sv_1421 sv_1423 sv_1425 sv_1427 sv_1429 sv_1431))
                                                                                                              sp_1430))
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
      (let ((sp_1443 (peg-ds:lit ctx pos "switch" 6 #\s "'switch'")))
          (if sp_1443
              (let ((sv_1444 (parse-ctx-res-val ctx)))
                (let ((sp_1445 (let ((serr_1447 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1448 (c99ds-ident_cont ctx env sp_1443)))
                            (parse-ctx-suppress-err?-set! ctx serr_1447)
                            (if pred_1448
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1443))))))
                    (if sp_1445
                        (let ((sv_1446 (parse-ctx-res-val ctx)))
                          (let ((sp_1449 (c99ds-ws ctx env sp_1445)))
                              (if sp_1449
                                  (let ((sv_1450 (parse-ctx-res-val ctx)))
                                    (let ((sp_1451 (peg-ds:lit1 ctx sp_1449 #\( "(" "'('")))
                                        (if sp_1451
                                            (let ((sv_1452 (parse-ctx-res-val ctx)))
                                              (let ((sp_1453 (c99ds-ws ctx env sp_1451)))
                                                  (if sp_1453
                                                      (let ((sv_1454 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1455 (c99ds-expr ctx env sp_1453)))
                                                            (if sp_1455
                                                                (let ((sv_1456 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1457 (peg-ds:lit1 ctx sp_1455 #\) ")" "')'")))
                                                                      (if sp_1457
                                                                          (let ((sv_1458 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1459 (c99ds-ws ctx env sp_1457)))
                                                                                (if sp_1459
                                                                                    (let ((sv_1460 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1461 (c99ds-stmt ctx env sp_1459)))
                                                                                          (if sp_1461
                                                                                              (let ((sv_1462 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1444 sv_1446 sv_1450 sv_1452 sv_1454 sv_1456 sv_1458 sv_1460 sv_1462))
                                                                                                    sp_1461))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1463
          (c99ds-decorate-rule 'selection_stmt ctx env pos rdec_1463 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: iteration_stmt [memo]
(define (c99ds-iteration_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'iteration_stmt pos
    (lambda ()
      (let ((rdec_1553 (or
      (let ((sp_1464 (peg-ds:lit ctx pos "while" 5 #\w "'while'")))
          (if sp_1464
              (let ((sv_1465 (parse-ctx-res-val ctx)))
                (let ((sp_1466 (let ((serr_1468 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1469 (c99ds-ident_cont ctx env sp_1464)))
                            (parse-ctx-suppress-err?-set! ctx serr_1468)
                            (if pred_1469
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1464))))))
                    (if sp_1466
                        (let ((sv_1467 (parse-ctx-res-val ctx)))
                          (let ((sp_1470 (c99ds-ws ctx env sp_1466)))
                              (if sp_1470
                                  (let ((sv_1471 (parse-ctx-res-val ctx)))
                                    (let ((sp_1472 (peg-ds:lit1 ctx sp_1470 #\( "(" "'('")))
                                        (if sp_1472
                                            (let ((sv_1473 (parse-ctx-res-val ctx)))
                                              (let ((sp_1474 (c99ds-ws ctx env sp_1472)))
                                                  (if sp_1474
                                                      (let ((sv_1475 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1476 (c99ds-expr ctx env sp_1474)))
                                                            (if sp_1476
                                                                (let ((sv_1477 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1478 (peg-ds:lit1 ctx sp_1476 #\) ")" "')'")))
                                                                      (if sp_1478
                                                                          (let ((sv_1479 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1480 (c99ds-ws ctx env sp_1478)))
                                                                                (if sp_1480
                                                                                    (let ((sv_1481 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1482 (c99ds-stmt ctx env sp_1480)))
                                                                                          (if sp_1482
                                                                                              (let ((sv_1483 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1465 sv_1467 sv_1471 sv_1473 sv_1475 sv_1477 sv_1479 sv_1481 sv_1483))
                                                                                                    sp_1482))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1484 (peg-ds:lit ctx pos "do" 2 #\d "'do'")))
          (if sp_1484
              (let ((sv_1485 (parse-ctx-res-val ctx)))
                (let ((sp_1486 (let ((serr_1488 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1489 (c99ds-ident_cont ctx env sp_1484)))
                            (parse-ctx-suppress-err?-set! ctx serr_1488)
                            (if pred_1489
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1484))))))
                    (if sp_1486
                        (let ((sv_1487 (parse-ctx-res-val ctx)))
                          (let ((sp_1490 (c99ds-ws ctx env sp_1486)))
                              (if sp_1490
                                  (let ((sv_1491 (parse-ctx-res-val ctx)))
                                    (let ((sp_1492 (c99ds-stmt ctx env sp_1490)))
                                        (if sp_1492
                                            (let ((sv_1493 (parse-ctx-res-val ctx)))
                                              (let ((sp_1494 (peg-ds:lit ctx sp_1492 "while" 5 #\w "'while'")))
                                                  (if sp_1494
                                                      (let ((sv_1495 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1496 (let ((serr_1498 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1499 (c99ds-ident_cont ctx env sp_1494)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1498)
                                                                    (if pred_1499
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1494))))))
                                                            (if sp_1496
                                                                (let ((sv_1497 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1500 (c99ds-ws ctx env sp_1496)))
                                                                      (if sp_1500
                                                                          (let ((sv_1501 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1502 (peg-ds:lit1 ctx sp_1500 #\( "(" "'('")))
                                                                                (if sp_1502
                                                                                    (let ((sv_1503 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1504 (c99ds-ws ctx env sp_1502)))
                                                                                          (if sp_1504
                                                                                              (let ((sv_1505 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1506 (c99ds-expr ctx env sp_1504)))
                                                                                                    (if sp_1506
                                                                                                        (let ((sv_1507 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1508 (peg-ds:lit1 ctx sp_1506 #\) ")" "')'")))
                                                                                                              (if sp_1508
                                                                                                                  (let ((sv_1509 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1510 (c99ds-ws ctx env sp_1508)))
                                                                                                                        (if sp_1510
                                                                                                                            (let ((sv_1511 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1512 (peg-ds:lit1 ctx sp_1510 #\; ";" "';'")))
                                                                                                                                  (if sp_1512
                                                                                                                                      (let ((sv_1513 (parse-ctx-res-val ctx)))
                                                                                                                                        (let ((sp_1514 (c99ds-ws ctx env sp_1512)))
                                                                                                                                            (if sp_1514
                                                                                                                                                (let ((sv_1515 (parse-ctx-res-val ctx)))
                                                                                                                                                  (begin
                                                                                                                                                      (parse-ctx-res-val-set! ctx (list sv_1485 sv_1487 sv_1491 sv_1493 sv_1495 sv_1497 sv_1501 sv_1503 sv_1505 sv_1507 sv_1509 sv_1511 sv_1513 sv_1515))
                                                                                                                                                      sp_1514))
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
      (let ((sp_1516 (peg-ds:lit ctx pos "for" 3 #\f "'for'")))
          (if sp_1516
              (let ((sv_1517 (parse-ctx-res-val ctx)))
                (let ((sp_1518 (let ((serr_1520 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1521 (c99ds-ident_cont ctx env sp_1516)))
                            (parse-ctx-suppress-err?-set! ctx serr_1520)
                            (if pred_1521
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1516))))))
                    (if sp_1518
                        (let ((sv_1519 (parse-ctx-res-val ctx)))
                          (let ((sp_1522 (c99ds-ws ctx env sp_1518)))
                              (if sp_1522
                                  (let ((sv_1523 (parse-ctx-res-val ctx)))
                                    (let ((sp_1524 (peg-ds:lit1 ctx sp_1522 #\( "(" "'('")))
                                        (if sp_1524
                                            (let ((sv_1525 (parse-ctx-res-val ctx)))
                                              (let ((sp_1526 (c99ds-ws ctx env sp_1524)))
                                                  (if sp_1526
                                                      (let ((sv_1527 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1528 (or
                                                                  (c99ds-declaration ctx env sp_1526)
                                                                  (let ((sp_1530 (let ((opt_1532 (c99ds-expr ctx env sp_1526)))
                                                                            (if opt_1532
                                                                                opt_1532
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1526)))))
                                                                      (if sp_1530
                                                                          (let ((sv_1531 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1533 (peg-ds:lit1 ctx sp_1530 #\; ";" "';'")))
                                                                                (if sp_1533
                                                                                    (let ((sv_1534 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1535 (c99ds-ws ctx env sp_1533)))
                                                                                          (if sp_1535
                                                                                              (let ((sv_1536 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1531 sv_1534 sv_1536))
                                                                                                    sp_1535))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))))
                                                            (if sp_1528
                                                                (let ((sv_1529 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1537 (let ((opt_1539 (c99ds-expr ctx env sp_1528)))
                                                                            (if opt_1539
                                                                                opt_1539
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1528)))))
                                                                      (if sp_1537
                                                                          (let ((sv_1538 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1540 (peg-ds:lit1 ctx sp_1537 #\; ";" "';'")))
                                                                                (if sp_1540
                                                                                    (let ((sv_1541 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1542 (c99ds-ws ctx env sp_1540)))
                                                                                          (if sp_1542
                                                                                              (let ((sv_1543 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1544 (let ((opt_1546 (c99ds-expr ctx env sp_1542)))
                                                                                                          (if opt_1546
                                                                                                              opt_1546
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1542)))))
                                                                                                    (if sp_1544
                                                                                                        (let ((sv_1545 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1547 (peg-ds:lit1 ctx sp_1544 #\) ")" "')'")))
                                                                                                              (if sp_1547
                                                                                                                  (let ((sv_1548 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1549 (c99ds-ws ctx env sp_1547)))
                                                                                                                        (if sp_1549
                                                                                                                            (let ((sv_1550 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1551 (c99ds-stmt ctx env sp_1549)))
                                                                                                                                  (if sp_1551
                                                                                                                                      (let ((sv_1552 (parse-ctx-res-val ctx)))
                                                                                                                                        (begin
                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1517 sv_1519 sv_1523 sv_1525 sv_1527 sv_1529 sv_1538 sv_1541 sv_1543 sv_1545 sv_1548 sv_1550 sv_1552))
                                                                                                                                            sp_1551))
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
      (if rdec_1553
          (c99ds-decorate-rule 'iteration_stmt ctx env pos rdec_1553 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: jump_stmt [memo]
(define (c99ds-jump_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'jump_stmt pos
    (lambda ()
      (let ((rdec_1609 (or
      (let ((sp_1554 (peg-ds:lit ctx pos "goto" 4 #\g "'goto'")))
          (if sp_1554
              (let ((sv_1555 (parse-ctx-res-val ctx)))
                (let ((sp_1556 (let ((serr_1558 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1559 (c99ds-ident_cont ctx env sp_1554)))
                            (parse-ctx-suppress-err?-set! ctx serr_1558)
                            (if pred_1559
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1554))))))
                    (if sp_1556
                        (let ((sv_1557 (parse-ctx-res-val ctx)))
                          (let ((sp_1560 (c99ds-ws ctx env sp_1556)))
                              (if sp_1560
                                  (let ((sv_1561 (parse-ctx-res-val ctx)))
                                    (let ((sp_1562 (c99ds-identifier ctx env sp_1560)))
                                        (if sp_1562
                                            (let ((sv_1563 (parse-ctx-res-val ctx)))
                                              (let ((sp_1564 (c99ds-ws ctx env sp_1562)))
                                                  (if sp_1564
                                                      (let ((sv_1565 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1566 (peg-ds:lit1 ctx sp_1564 #\; ";" "';'")))
                                                            (if sp_1566
                                                                (let ((sv_1567 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1568 (c99ds-ws ctx env sp_1566)))
                                                                      (if sp_1568
                                                                          (let ((sv_1569 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1555 sv_1557 sv_1561 sv_1563 sv_1565 sv_1567 sv_1569))
                                                                                sp_1568))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1570 (peg-ds:lit ctx pos "continue" 8 #\c "'continue'")))
          (if sp_1570
              (let ((sv_1571 (parse-ctx-res-val ctx)))
                (let ((sp_1572 (let ((serr_1574 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1575 (c99ds-ident_cont ctx env sp_1570)))
                            (parse-ctx-suppress-err?-set! ctx serr_1574)
                            (if pred_1575
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1570))))))
                    (if sp_1572
                        (let ((sv_1573 (parse-ctx-res-val ctx)))
                          (let ((sp_1576 (c99ds-ws ctx env sp_1572)))
                              (if sp_1576
                                  (let ((sv_1577 (parse-ctx-res-val ctx)))
                                    (let ((sp_1578 (peg-ds:lit1 ctx sp_1576 #\; ";" "';'")))
                                        (if sp_1578
                                            (let ((sv_1579 (parse-ctx-res-val ctx)))
                                              (let ((sp_1580 (c99ds-ws ctx env sp_1578)))
                                                  (if sp_1580
                                                      (let ((sv_1581 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1571 sv_1573 sv_1577 sv_1579 sv_1581))
                                                            sp_1580))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1582 (peg-ds:lit ctx pos "break" 5 #\b "'break'")))
          (if sp_1582
              (let ((sv_1583 (parse-ctx-res-val ctx)))
                (let ((sp_1584 (let ((serr_1586 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1587 (c99ds-ident_cont ctx env sp_1582)))
                            (parse-ctx-suppress-err?-set! ctx serr_1586)
                            (if pred_1587
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1582))))))
                    (if sp_1584
                        (let ((sv_1585 (parse-ctx-res-val ctx)))
                          (let ((sp_1588 (c99ds-ws ctx env sp_1584)))
                              (if sp_1588
                                  (let ((sv_1589 (parse-ctx-res-val ctx)))
                                    (let ((sp_1590 (peg-ds:lit1 ctx sp_1588 #\; ";" "';'")))
                                        (if sp_1590
                                            (let ((sv_1591 (parse-ctx-res-val ctx)))
                                              (let ((sp_1592 (c99ds-ws ctx env sp_1590)))
                                                  (if sp_1592
                                                      (let ((sv_1593 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1583 sv_1585 sv_1589 sv_1591 sv_1593))
                                                            sp_1592))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1594 (peg-ds:lit ctx pos "return" 6 #\r "'return'")))
          (if sp_1594
              (let ((sv_1595 (parse-ctx-res-val ctx)))
                (let ((sp_1596 (let ((serr_1598 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1599 (c99ds-ident_cont ctx env sp_1594)))
                            (parse-ctx-suppress-err?-set! ctx serr_1598)
                            (if pred_1599
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1594))))))
                    (if sp_1596
                        (let ((sv_1597 (parse-ctx-res-val ctx)))
                          (let ((sp_1600 (c99ds-ws ctx env sp_1596)))
                              (if sp_1600
                                  (let ((sv_1601 (parse-ctx-res-val ctx)))
                                    (let ((sp_1602 (let ((opt_1604 (c99ds-expr ctx env sp_1600)))
                                              (if opt_1604
                                                  opt_1604
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1600)))))
                                        (if sp_1602
                                            (let ((sv_1603 (parse-ctx-res-val ctx)))
                                              (let ((sp_1605 (peg-ds:lit1 ctx sp_1602 #\; ";" "';'")))
                                                  (if sp_1605
                                                      (let ((sv_1606 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1607 (c99ds-ws ctx env sp_1605)))
                                                            (if sp_1607
                                                                (let ((sv_1608 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1595 sv_1597 sv_1601 sv_1603 sv_1606 sv_1608))
                                                                      sp_1607))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1609
          (c99ds-decorate-rule 'jump_stmt ctx env pos rdec_1609 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: expr [bare]
(define (c99ds-expr ctx env pos)
  (c99ds-override-expr ctx env pos))

;;; Rule: assignment_expr [bare]
(define (c99ds-assignment_expr ctx env pos)
  (c99ds-override-assignment-expr ctx env pos))

;;; Rule: assignment_operator [bare]
(define (c99ds-assignment_operator ctx env pos)
  (let ((rdec_1616 (or
      (let ((sp_1610 (peg-ds:lit1 ctx pos #\= "=" "'='")))
          (if sp_1610
              (let ((sv_1611 (parse-ctx-res-val ctx)))
                (let ((sp_1612 (let ((serr_1614 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1615 (peg-ds:lit1 ctx sp_1610 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1614)
                            (if pred_1615
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1610))))))
                    (if sp_1612
                        (let ((sv_1613 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1611 sv_1613))
                              sp_1612))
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
      (if rdec_1616
          (c99ds-decorate-rule 'assignment_operator ctx env pos rdec_1616 (parse-ctx-res-val ctx))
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
      (let ((rdec_1627 (let ((sp_1617 (c99ds-identifier ctx env pos)))
      (if sp_1617
          (let ((sv_1618 (parse-ctx-res-val ctx)))
            (let ((sp_1619 (c99ds-ws ctx env sp_1617)))
                (if sp_1619
                    (let ((sv_1620 (parse-ctx-res-val ctx)))
                      (let ((sp_1621 (let rloop_1623 ((rcur_1624 sp_1619) (racc_1625 '()))
                                (let ((rnext_1626 (c99ds-offsetof_designator_suffix ctx env rcur_1624)))
                                  (if (and rnext_1626 (> rnext_1626 rcur_1624))
                                      (rloop_1623 rnext_1626 (cons (parse-ctx-res-val ctx) racc_1625))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1625)) rcur_1624))))))
                          (if sp_1621
                              (let ((sv_1622 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1618 sv_1620 sv_1622))
                                    sp_1621))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1627
          (c99ds-decorate-rule 'offsetof_member_designator ctx env pos rdec_1627 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: offsetof_designator_suffix [bare]
(define (c99ds-offsetof_designator_suffix ctx env pos)
  (let ((rdec_1646 (or
      (let ((sp_1628 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1628
              (let ((sv_1629 (parse-ctx-res-val ctx)))
                (let ((sp_1630 (c99ds-ws ctx env sp_1628)))
                    (if sp_1630
                        (let ((sv_1631 (parse-ctx-res-val ctx)))
                          (let ((sp_1632 (c99ds-identifier ctx env sp_1630)))
                              (if sp_1632
                                  (let ((sv_1633 (parse-ctx-res-val ctx)))
                                    (let ((sp_1634 (c99ds-ws ctx env sp_1632)))
                                        (if sp_1634
                                            (let ((sv_1635 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1629 sv_1631 sv_1633 sv_1635))
                                                  sp_1634))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1636 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1636
              (let ((sv_1637 (parse-ctx-res-val ctx)))
                (let ((sp_1638 (c99ds-ws ctx env sp_1636)))
                    (if sp_1638
                        (let ((sv_1639 (parse-ctx-res-val ctx)))
                          (let ((sp_1640 (c99ds-constant_expr ctx env sp_1638)))
                              (if sp_1640
                                  (let ((sv_1641 (parse-ctx-res-val ctx)))
                                    (let ((sp_1642 (peg-ds:lit1 ctx sp_1640 #\] "]" "']'")))
                                        (if sp_1642
                                            (let ((sv_1643 (parse-ctx-res-val ctx)))
                                              (let ((sp_1644 (c99ds-ws ctx env sp_1642)))
                                                  (if sp_1644
                                                      (let ((sv_1645 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1637 sv_1639 sv_1641 sv_1643 sv_1645))
                                                            sp_1644))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1646
          (c99ds-decorate-rule 'offsetof_designator_suffix ctx env pos rdec_1646 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: unary_operator [bare]
(define (c99ds-unary_operator ctx env pos)
  (let ((rdec_1671 (or
      (let ((sp_1647 (peg-ds:lit1 ctx pos #\& "&" "'&'")))
          (if sp_1647
              (let ((sv_1648 (parse-ctx-res-val ctx)))
                (let ((sp_1649 (let ((serr_1651 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1652 (peg-ds:lit1 ctx sp_1647 #\& "&" "'&'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1651)
                            (if pred_1652
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1647))))))
                    (if sp_1649
                        (let ((sv_1650 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1648 sv_1650))
                              sp_1649))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\* "*" "'*'")
      (let ((sp_1653 (peg-ds:lit1 ctx pos #\+ "+" "'+'")))
          (if sp_1653
              (let ((sv_1654 (parse-ctx-res-val ctx)))
                (let ((sp_1655 (let ((serr_1657 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1658 (peg-ds:lit1 ctx sp_1653 #\+ "+" "'+'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1657)
                            (if pred_1658
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1653))))))
                    (if sp_1655
                        (let ((sv_1656 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1654 sv_1656))
                              sp_1655))
                        #f)))
              #f))
      (let ((sp_1659 (peg-ds:lit1 ctx pos #\- "-" "'-'")))
          (if sp_1659
              (let ((sv_1660 (parse-ctx-res-val ctx)))
                (let ((sp_1661 (let ((serr_1663 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1664 (peg-ds:lit1 ctx sp_1659 #\- "-" "'-'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1663)
                            (if pred_1664
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1659))))))
                    (if sp_1661
                        (let ((sv_1662 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1660 sv_1662))
                              sp_1661))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\~ "~" "'~'")
      (let ((sp_1665 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
          (if sp_1665
              (let ((sv_1666 (parse-ctx-res-val ctx)))
                (let ((sp_1667 (let ((serr_1669 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1670 (peg-ds:lit1 ctx sp_1665 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1669)
                            (if pred_1670
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1665))))))
                    (if sp_1667
                        (let ((sv_1668 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1666 sv_1668))
                              sp_1667))
                        #f)))
              #f)))))
      (if rdec_1671
          (c99ds-decorate-rule 'unary_operator ctx env pos rdec_1671 (parse-ctx-res-val ctx))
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
      (let ((rdec_1696 (let ((sp_1672 (peg-ds:lit ctx pos "_Generic" 8 #\_ "'_Generic'")))
      (if sp_1672
          (let ((sv_1673 (parse-ctx-res-val ctx)))
            (let ((sp_1674 (let ((serr_1676 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1677 (c99ds-ident_cont ctx env sp_1672)))
                        (parse-ctx-suppress-err?-set! ctx serr_1676)
                        (if pred_1677
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1672))))))
                (if sp_1674
                    (let ((sv_1675 (parse-ctx-res-val ctx)))
                      (let ((sp_1678 (c99ds-ws ctx env sp_1674)))
                          (if sp_1678
                              (let ((sv_1679 (parse-ctx-res-val ctx)))
                                (let ((sp_1680 (peg-ds:lit1 ctx sp_1678 #\( "(" "'('")))
                                    (if sp_1680
                                        (let ((sv_1681 (parse-ctx-res-val ctx)))
                                          (let ((sp_1682 (c99ds-ws ctx env sp_1680)))
                                              (if sp_1682
                                                  (let ((sv_1683 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1684 (c99ds-assignment_expr ctx env sp_1682)))
                                                        (if sp_1684
                                                            (let ((sv_1685 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1686 (peg-ds:lit1 ctx sp_1684 #\, "," "','")))
                                                                  (if sp_1686
                                                                      (let ((sv_1687 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1688 (c99ds-ws ctx env sp_1686)))
                                                                            (if sp_1688
                                                                                (let ((sv_1689 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1690 (c99ds-generic_assoc_list ctx env sp_1688)))
                                                                                      (if sp_1690
                                                                                          (let ((sv_1691 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1692 (peg-ds:lit1 ctx sp_1690 #\) ")" "')'")))
                                                                                                (if sp_1692
                                                                                                    (let ((sv_1693 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1694 (c99ds-ws ctx env sp_1692)))
                                                                                                          (if sp_1694
                                                                                                              (let ((sv_1695 (parse-ctx-res-val ctx)))
                                                                                                                (begin
                                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1673 sv_1675 sv_1679 sv_1681 sv_1683 sv_1685 sv_1687 sv_1689 sv_1691 sv_1693 sv_1695))
                                                                                                                    sp_1694))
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
      (if rdec_1696
          (c99ds-decorate-rule 'generic_selection ctx env pos rdec_1696 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: generic_assoc_list [memo]
(define (c99ds-generic_assoc_list ctx env pos)
  (peg-ds:rule-memo ctx 'generic_assoc_list pos
    (lambda ()
      (let ((rdec_1713 (let ((sp_1697 (let ((np_1699 (c99ds-generic_association ctx env pos)))
            (if np_1699
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1699)
                #f))))
      (if sp_1697
          (let ((sv_1698 (parse-ctx-res-val ctx)))
            (let ((sp_1700 (let ((np_1702 (let rloop_1703 ((rcur_1704 sp_1697) (racc_1705 '()))
                            (let ((rnext_1706 (let ((sp_1707 (peg-ds:lit1 ctx rcur_1704 #\, "," "','")))
                                  (if sp_1707
                                      (let ((sv_1708 (parse-ctx-res-val ctx)))
                                        (let ((sp_1709 (c99ds-ws ctx env sp_1707)))
                                            (if sp_1709
                                                (let ((sv_1710 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1711 (c99ds-generic_association ctx env sp_1709)))
                                                      (if sp_1711
                                                          (let ((sv_1712 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1708 sv_1710 sv_1712))
                                                                sp_1711))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1706 (> rnext_1706 rcur_1704))
                                  (rloop_1703 rnext_1706 (cons (parse-ctx-res-val ctx) racc_1705))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1705)) rcur_1704))))))
                      (if np_1702
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1702)
                          #f))))
                (if sp_1700
                    (let ((sv_1701 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1698 sv_1701))
                          sp_1700))
                    #f)))
          #f))))
      (if rdec_1713
          (c99ds-decorate-rule 'generic_assoc_list ctx env pos rdec_1713 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: generic_association [memo]
(define (c99ds-generic_association ctx env pos)
  (peg-ds:rule-memo ctx 'generic_association pos
    (lambda ()
      (let ((rdec_1736 (or
      (let ((sp_1714 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1714
              (let ((sv_1715 (parse-ctx-res-val ctx)))
                (let ((sp_1716 (let ((serr_1718 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1719 (c99ds-ident_cont ctx env sp_1714)))
                            (parse-ctx-suppress-err?-set! ctx serr_1718)
                            (if pred_1719
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1714))))))
                    (if sp_1716
                        (let ((sv_1717 (parse-ctx-res-val ctx)))
                          (let ((sp_1720 (c99ds-ws ctx env sp_1716)))
                              (if sp_1720
                                  (let ((sv_1721 (parse-ctx-res-val ctx)))
                                    (let ((sp_1722 (peg-ds:lit1 ctx sp_1720 #\: ":" "':'")))
                                        (if sp_1722
                                            (let ((sv_1723 (parse-ctx-res-val ctx)))
                                              (let ((sp_1724 (c99ds-ws ctx env sp_1722)))
                                                  (if sp_1724
                                                      (let ((sv_1725 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1726 (c99ds-assignment_expr ctx env sp_1724)))
                                                            (if sp_1726
                                                                (let ((sv_1727 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1715 sv_1717 sv_1721 sv_1723 sv_1725 sv_1727))
                                                                      sp_1726))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1728 (c99ds-type_name ctx env pos)))
          (if sp_1728
              (let ((sv_1729 (parse-ctx-res-val ctx)))
                (let ((sp_1730 (peg-ds:lit1 ctx sp_1728 #\: ":" "':'")))
                    (if sp_1730
                        (let ((sv_1731 (parse-ctx-res-val ctx)))
                          (let ((sp_1732 (c99ds-ws ctx env sp_1730)))
                              (if sp_1732
                                  (let ((sv_1733 (parse-ctx-res-val ctx)))
                                    (let ((sp_1734 (c99ds-assignment_expr ctx env sp_1732)))
                                        (if sp_1734
                                            (let ((sv_1735 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1729 sv_1731 sv_1733 sv_1735))
                                                  sp_1734))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1736
          (c99ds-decorate-rule 'generic_association ctx env pos rdec_1736 (parse-ctx-res-val ctx))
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
      (let ((sp_1737 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1737
              (let ((sv_1738 (parse-ctx-res-val ctx)))
                (let ((sp_1739 (let rloop_1741 ((rcur_1742 sp_1737) (racc_1743 '()))
                          (let ((rnext_1744 (peg-ds:char-class ctx rcur_1742 *c99ds-cc-2* "[0-9a-fA-F]")))
                            (if (and rnext_1744 (> rnext_1744 rcur_1742))
                                (rloop_1741 rnext_1744 (cons (parse-ctx-res-val ctx) racc_1743))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1743)) rcur_1742))))))
                    (if sp_1739
                        (let ((sv_1740 (parse-ctx-res-val ctx)))
                          (let ((sp_1745 (peg-ds:lit1 ctx sp_1739 #\. "." "'.'")))
                              (if sp_1745
                                  (let ((sv_1746 (parse-ctx-res-val ctx)))
                                    (let ((sp_1747 (let ((rp1_1753 (peg-ds:char-class ctx sp_1745 *c99ds-cc-2* "[0-9a-fA-F]")))
                                              (if rp1_1753
                                                  (let ((rv1_1754 (parse-ctx-res-val ctx)))
                                                    (if (<= rp1_1753 sp_1745)
                                                        (begin (parse-ctx-res-val-set! ctx (list rv1_1754)) rp1_1753)
                                                        (let rloop_1749 ((rcur_1750 rp1_1753) (racc_1751 (list rv1_1754)))
                                                          (let ((rnext_1752 (peg-ds:char-class ctx rcur_1750 *c99ds-cc-2* "[0-9a-fA-F]")))
                                                            (if (and rnext_1752 (> rnext_1752 rcur_1750))
                                                                (rloop_1749 rnext_1752 (cons (parse-ctx-res-val ctx) racc_1751))
                                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1751)) rcur_1750))))))
                                                  #f))))
                                        (if sp_1747
                                            (let ((sv_1748 (parse-ctx-res-val ctx)))
                                              (let ((sp_1755 (c99ds-binary_exponent ctx env sp_1747)))
                                                  (if sp_1755
                                                      (let ((sv_1756 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1757 (let ((opt_1759 (c99ds-float_suffix ctx env sp_1755)))
                                                                  (if opt_1759
                                                                      opt_1759
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1755)))))
                                                            (if sp_1757
                                                                (let ((sv_1758 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1760 (let ((serr_1762 (parse-ctx-suppress-err? ctx)))
                                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                                            (let ((pred_1763 (c99ds-ident_cont ctx env sp_1757)))
                                                                              (parse-ctx-suppress-err?-set! ctx serr_1762)
                                                                              (if pred_1763
                                                                                  #f
                                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1757))))))
                                                                      (if sp_1760
                                                                          (let ((sv_1761 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1738 sv_1740 sv_1746 sv_1748 sv_1756 sv_1758 sv_1761))
                                                                                sp_1760))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1764 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1764
              (let ((sv_1765 (parse-ctx-res-val ctx)))
                (let ((sp_1766 (let ((rp1_1772 (peg-ds:char-class ctx sp_1764 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1772
                              (let ((rv1_1773 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1772 sp_1764)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1773)) rp1_1772)
                                    (let rloop_1768 ((rcur_1769 rp1_1772) (racc_1770 (list rv1_1773)))
                                      (let ((rnext_1771 (peg-ds:char-class ctx rcur_1769 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1771 (> rnext_1771 rcur_1769))
                                            (rloop_1768 rnext_1771 (cons (parse-ctx-res-val ctx) racc_1770))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1770)) rcur_1769))))))
                              #f))))
                    (if sp_1766
                        (let ((sv_1767 (parse-ctx-res-val ctx)))
                          (let ((sp_1774 (let ((opt_1776 (peg-ds:lit1 ctx sp_1766 #\. "." "'.'")))
                                    (if opt_1776
                                        opt_1776
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1766)))))
                              (if sp_1774
                                  (let ((sv_1775 (parse-ctx-res-val ctx)))
                                    (let ((sp_1777 (c99ds-binary_exponent ctx env sp_1774)))
                                        (if sp_1777
                                            (let ((sv_1778 (parse-ctx-res-val ctx)))
                                              (let ((sp_1779 (let ((opt_1781 (c99ds-float_suffix ctx env sp_1777)))
                                                        (if opt_1781
                                                            opt_1781
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1777)))))
                                                  (if sp_1779
                                                      (let ((sv_1780 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1782 (let ((serr_1784 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1785 (c99ds-ident_cont ctx env sp_1779)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1784)
                                                                    (if pred_1785
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1779))))))
                                                            (if sp_1782
                                                                (let ((sv_1783 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1765 sv_1767 sv_1775 sv_1778 sv_1780 sv_1783))
                                                                      sp_1782))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1786 (let rloop_1788 ((rcur_1789 pos) (racc_1790 '()))
                (let ((rnext_1791 (peg-ds:char-class ctx rcur_1789 *c99ds-cc-3* "[0-9]")))
                  (if (and rnext_1791 (> rnext_1791 rcur_1789))
                      (rloop_1788 rnext_1791 (cons (parse-ctx-res-val ctx) racc_1790))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1790)) rcur_1789))))))
          (if sp_1786
              (let ((sv_1787 (parse-ctx-res-val ctx)))
                (let ((sp_1792 (peg-ds:lit1 ctx sp_1786 #\. "." "'.'")))
                    (if sp_1792
                        (let ((sv_1793 (parse-ctx-res-val ctx)))
                          (let ((sp_1794 (let ((rp1_1800 (peg-ds:char-class ctx sp_1792 *c99ds-cc-3* "[0-9]")))
                                    (if rp1_1800
                                        (let ((rv1_1801 (parse-ctx-res-val ctx)))
                                          (if (<= rp1_1800 sp_1792)
                                              (begin (parse-ctx-res-val-set! ctx (list rv1_1801)) rp1_1800)
                                              (let rloop_1796 ((rcur_1797 rp1_1800) (racc_1798 (list rv1_1801)))
                                                (let ((rnext_1799 (peg-ds:char-class ctx rcur_1797 *c99ds-cc-3* "[0-9]")))
                                                  (if (and rnext_1799 (> rnext_1799 rcur_1797))
                                                      (rloop_1796 rnext_1799 (cons (parse-ctx-res-val ctx) racc_1798))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1798)) rcur_1797))))))
                                        #f))))
                              (if sp_1794
                                  (let ((sv_1795 (parse-ctx-res-val ctx)))
                                    (let ((sp_1802 (let ((opt_1804 (c99ds-decimal_exponent ctx env sp_1794)))
                                              (if opt_1804
                                                  opt_1804
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1794)))))
                                        (if sp_1802
                                            (let ((sv_1803 (parse-ctx-res-val ctx)))
                                              (let ((sp_1805 (let ((opt_1807 (c99ds-float_suffix ctx env sp_1802)))
                                                        (if opt_1807
                                                            opt_1807
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1802)))))
                                                  (if sp_1805
                                                      (let ((sv_1806 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1808 (let ((serr_1810 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1811 (c99ds-ident_cont ctx env sp_1805)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1810)
                                                                    (if pred_1811
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1805))))))
                                                            (if sp_1808
                                                                (let ((sv_1809 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1787 sv_1793 sv_1795 sv_1803 sv_1806 sv_1809))
                                                                      sp_1808))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1812 (let ((rp1_1818 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1818
                    (let ((rv1_1819 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1818 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1819)) rp1_1818)
                          (let rloop_1814 ((rcur_1815 rp1_1818) (racc_1816 (list rv1_1819)))
                            (let ((rnext_1817 (peg-ds:char-class ctx rcur_1815 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1817 (> rnext_1817 rcur_1815))
                                  (rloop_1814 rnext_1817 (cons (parse-ctx-res-val ctx) racc_1816))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1816)) rcur_1815))))))
                    #f))))
          (if sp_1812
              (let ((sv_1813 (parse-ctx-res-val ctx)))
                (let ((sp_1820 (peg-ds:lit1 ctx sp_1812 #\. "." "'.'")))
                    (if sp_1820
                        (let ((sv_1821 (parse-ctx-res-val ctx)))
                          (let ((sp_1822 (let ((opt_1824 (c99ds-decimal_exponent ctx env sp_1820)))
                                    (if opt_1824
                                        opt_1824
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1820)))))
                              (if sp_1822
                                  (let ((sv_1823 (parse-ctx-res-val ctx)))
                                    (let ((sp_1825 (let ((opt_1827 (c99ds-float_suffix ctx env sp_1822)))
                                              (if opt_1827
                                                  opt_1827
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1822)))))
                                        (if sp_1825
                                            (let ((sv_1826 (parse-ctx-res-val ctx)))
                                              (let ((sp_1828 (let ((serr_1830 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1831 (c99ds-ident_cont ctx env sp_1825)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1830)
                                                          (if pred_1831
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1825))))))
                                                  (if sp_1828
                                                      (let ((sv_1829 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1813 sv_1821 sv_1823 sv_1826 sv_1829))
                                                            sp_1828))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1832 (let ((rp1_1838 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1838
                    (let ((rv1_1839 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1838 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1839)) rp1_1838)
                          (let rloop_1834 ((rcur_1835 rp1_1838) (racc_1836 (list rv1_1839)))
                            (let ((rnext_1837 (peg-ds:char-class ctx rcur_1835 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1837 (> rnext_1837 rcur_1835))
                                  (rloop_1834 rnext_1837 (cons (parse-ctx-res-val ctx) racc_1836))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1836)) rcur_1835))))))
                    #f))))
          (if sp_1832
              (let ((sv_1833 (parse-ctx-res-val ctx)))
                (let ((sp_1840 (c99ds-decimal_exponent ctx env sp_1832)))
                    (if sp_1840
                        (let ((sv_1841 (parse-ctx-res-val ctx)))
                          (let ((sp_1842 (let ((opt_1844 (c99ds-float_suffix ctx env sp_1840)))
                                    (if opt_1844
                                        opt_1844
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1840)))))
                              (if sp_1842
                                  (let ((sv_1843 (parse-ctx-res-val ctx)))
                                    (let ((sp_1845 (let ((serr_1847 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1848 (c99ds-ident_cont ctx env sp_1842)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1847)
                                                (if pred_1848
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1842))))))
                                        (if sp_1845
                                            (let ((sv_1846 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1833 sv_1841 sv_1843 sv_1846))
                                                  sp_1845))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: decimal_exponent [bare]
(define (c99ds-decimal_exponent ctx env pos)
  (let ((sp_1849 (or
            (peg-ds:lit1 ctx pos #\e "e" "'e'")
            (peg-ds:lit1 ctx pos #\E "E" "'E'"))))
      (if sp_1849
          (let ((sv_1850 (parse-ctx-res-val ctx)))
            (let ((sp_1851 (let ((opt_1853 (or
                            (peg-ds:lit1 ctx sp_1849 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1849 #\- "-" "'-'"))))
                      (if opt_1853
                          opt_1853
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1849)))))
                (if sp_1851
                    (let ((sv_1852 (parse-ctx-res-val ctx)))
                      (let ((sp_1854 (let ((rp1_1860 (peg-ds:char-class ctx sp_1851 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1860
                                    (let ((rv1_1861 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1860 sp_1851)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1861)) rp1_1860)
                                          (let rloop_1856 ((rcur_1857 rp1_1860) (racc_1858 (list rv1_1861)))
                                            (let ((rnext_1859 (peg-ds:char-class ctx rcur_1857 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1859 (> rnext_1859 rcur_1857))
                                                  (rloop_1856 rnext_1859 (cons (parse-ctx-res-val ctx) racc_1858))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1858)) rcur_1857))))))
                                    #f))))
                          (if sp_1854
                              (let ((sv_1855 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1850 sv_1852 sv_1855))
                                    sp_1854))
                              #f)))
                    #f)))
          #f)))

;;; Rule: binary_exponent [bare]
(define (c99ds-binary_exponent ctx env pos)
  (let ((sp_1862 (or
            (peg-ds:lit1 ctx pos #\p "p" "'p'")
            (peg-ds:lit1 ctx pos #\P "P" "'P'"))))
      (if sp_1862
          (let ((sv_1863 (parse-ctx-res-val ctx)))
            (let ((sp_1864 (let ((opt_1866 (or
                            (peg-ds:lit1 ctx sp_1862 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1862 #\- "-" "'-'"))))
                      (if opt_1866
                          opt_1866
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1862)))))
                (if sp_1864
                    (let ((sv_1865 (parse-ctx-res-val ctx)))
                      (let ((sp_1867 (let ((rp1_1873 (peg-ds:char-class ctx sp_1864 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1873
                                    (let ((rv1_1874 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1873 sp_1864)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1874)) rp1_1873)
                                          (let rloop_1869 ((rcur_1870 rp1_1873) (racc_1871 (list rv1_1874)))
                                            (let ((rnext_1872 (peg-ds:char-class ctx rcur_1870 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1872 (> rnext_1872 rcur_1870))
                                                  (rloop_1869 rnext_1872 (cons (parse-ctx-res-val ctx) racc_1871))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1871)) rcur_1870))))))
                                    #f))))
                          (if sp_1867
                              (let ((sv_1868 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1863 sv_1865 sv_1868))
                                    sp_1867))
                              #f)))
                    #f)))
          #f)))

;;; Rule: float_suffix [bare]
(define (c99ds-float_suffix ctx env pos)
  (or
      (let ((sp_1875 (or
                (peg-ds:lit1 ctx pos #\f "f" "'f'")
                (peg-ds:lit1 ctx pos #\F "F" "'F'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1875
              (let ((sv_1876 (parse-ctx-res-val ctx)))
                (let ((sp_1877 (let ((opt_1879 (or
                                (peg-ds:lit1 ctx sp_1875 #\i "i" "'i'")
                                (peg-ds:lit1 ctx sp_1875 #\I "I" "'I'")
                                (peg-ds:lit1 ctx sp_1875 #\j "j" "'j'")
                                (peg-ds:lit1 ctx sp_1875 #\J "J" "'J'"))))
                          (if opt_1879
                              opt_1879
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1875)))))
                    (if sp_1877
                        (let ((sv_1878 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1876 sv_1878))
                              sp_1877))
                        #f)))
              #f))
      (let ((sp_1880 (or
                (peg-ds:lit1 ctx pos #\i "i" "'i'")
                (peg-ds:lit1 ctx pos #\I "I" "'I'")
                (peg-ds:lit1 ctx pos #\j "j" "'j'")
                (peg-ds:lit1 ctx pos #\J "J" "'J'"))))
          (if sp_1880
              (let ((sv_1881 (parse-ctx-res-val ctx)))
                (let ((sp_1882 (let ((opt_1884 (or
                                (peg-ds:lit1 ctx sp_1880 #\f "f" "'f'")
                                (peg-ds:lit1 ctx sp_1880 #\F "F" "'F'")
                                (peg-ds:lit1 ctx sp_1880 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1880 #\L "L" "'L'"))))
                          (if opt_1884
                              opt_1884
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1880)))))
                    (if sp_1882
                        (let ((sv_1883 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1881 sv_1883))
                              sp_1882))
                        #f)))
              #f))))

;;; Rule: integer_constant [bare]
(define (c99ds-integer_constant ctx env pos)
  (or
      (let ((sp_1885 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1885
              (let ((sv_1886 (parse-ctx-res-val ctx)))
                (let ((sp_1887 (let ((rp1_1893 (peg-ds:char-class ctx sp_1885 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1893
                              (let ((rv1_1894 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1893 sp_1885)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1894)) rp1_1893)
                                    (let rloop_1889 ((rcur_1890 rp1_1893) (racc_1891 (list rv1_1894)))
                                      (let ((rnext_1892 (peg-ds:char-class ctx rcur_1890 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1892 (> rnext_1892 rcur_1890))
                                            (rloop_1889 rnext_1892 (cons (parse-ctx-res-val ctx) racc_1891))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1891)) rcur_1890))))))
                              #f))))
                    (if sp_1887
                        (let ((sv_1888 (parse-ctx-res-val ctx)))
                          (let ((sp_1895 (let ((opt_1897 (c99ds-integer_suffix ctx env sp_1887)))
                                    (if opt_1897
                                        opt_1897
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1887)))))
                              (if sp_1895
                                  (let ((sv_1896 (parse-ctx-res-val ctx)))
                                    (let ((sp_1898 (let ((serr_1900 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1901 (c99ds-ident_cont ctx env sp_1895)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1900)
                                                (if pred_1901
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1895))))))
                                        (if sp_1898
                                            (let ((sv_1899 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1886 sv_1888 sv_1896 sv_1899))
                                                  sp_1898))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1902 (peg-ds:lit1 ctx pos #\0 "0" "'0'")))
          (if sp_1902
              (let ((sv_1903 (parse-ctx-res-val ctx)))
                (let ((sp_1904 (let rloop_1906 ((rcur_1907 sp_1902) (racc_1908 '()))
                          (let ((rnext_1909 (peg-ds:char-class ctx rcur_1907 *c99ds-cc-4* "[0-7]")))
                            (if (and rnext_1909 (> rnext_1909 rcur_1907))
                                (rloop_1906 rnext_1909 (cons (parse-ctx-res-val ctx) racc_1908))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1908)) rcur_1907))))))
                    (if sp_1904
                        (let ((sv_1905 (parse-ctx-res-val ctx)))
                          (let ((sp_1910 (let ((opt_1912 (c99ds-integer_suffix ctx env sp_1904)))
                                    (if opt_1912
                                        opt_1912
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1904)))))
                              (if sp_1910
                                  (let ((sv_1911 (parse-ctx-res-val ctx)))
                                    (let ((sp_1913 (let ((serr_1915 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1916 (c99ds-ident_cont ctx env sp_1910)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1915)
                                                (if pred_1916
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1910))))))
                                        (if sp_1913
                                            (let ((sv_1914 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1903 sv_1905 sv_1911 sv_1914))
                                                  sp_1913))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1917 (peg-ds:char-class ctx pos *c99ds-cc-5* "[1-9]")))
          (if sp_1917
              (let ((sv_1918 (parse-ctx-res-val ctx)))
                (let ((sp_1919 (let rloop_1921 ((rcur_1922 sp_1917) (racc_1923 '()))
                          (let ((rnext_1924 (peg-ds:char-class ctx rcur_1922 *c99ds-cc-3* "[0-9]")))
                            (if (and rnext_1924 (> rnext_1924 rcur_1922))
                                (rloop_1921 rnext_1924 (cons (parse-ctx-res-val ctx) racc_1923))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1923)) rcur_1922))))))
                    (if sp_1919
                        (let ((sv_1920 (parse-ctx-res-val ctx)))
                          (let ((sp_1925 (let ((opt_1927 (c99ds-integer_suffix ctx env sp_1919)))
                                    (if opt_1927
                                        opt_1927
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1919)))))
                              (if sp_1925
                                  (let ((sv_1926 (parse-ctx-res-val ctx)))
                                    (let ((sp_1928 (let ((serr_1930 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1931 (c99ds-ident_cont ctx env sp_1925)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1930)
                                                (if pred_1931
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1925))))))
                                        (if sp_1928
                                            (let ((sv_1929 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1918 sv_1920 sv_1926 sv_1929))
                                                  sp_1928))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: integer_suffix [bare]
(define (c99ds-integer_suffix ctx env pos)
  (or
      (let ((sp_1932 (or
                (peg-ds:lit1 ctx pos #\u "u" "'u'")
                (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
          (if sp_1932
              (let ((sv_1933 (parse-ctx-res-val ctx)))
                (let ((sp_1934 (let ((opt_1936 (or
                                (peg-ds:lit ctx sp_1932 "ll" 2 #\l "'ll'")
                                (peg-ds:lit ctx sp_1932 "LL" 2 #\L "'LL'")
                                (peg-ds:lit1 ctx sp_1932 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1932 #\L "L" "'L'"))))
                          (if opt_1936
                              opt_1936
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1932)))))
                    (if sp_1934
                        (let ((sv_1935 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1933 sv_1935))
                              sp_1934))
                        #f)))
              #f))
      (let ((sp_1937 (or
                (peg-ds:lit ctx pos "ll" 2 #\l "'ll'")
                (peg-ds:lit ctx pos "LL" 2 #\L "'LL'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1937
              (let ((sv_1938 (parse-ctx-res-val ctx)))
                (let ((sp_1939 (let ((opt_1941 (or
                                (peg-ds:lit1 ctx sp_1937 #\u "u" "'u'")
                                (peg-ds:lit1 ctx sp_1937 #\U "U" "'U'"))))
                          (if opt_1941
                              opt_1941
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1937)))))
                    (if sp_1939
                        (let ((sv_1940 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1938 sv_1940))
                              sp_1939))
                        #f)))
              #f))))

;;; Rule: char_constant [bare]
(define (c99ds-char_constant ctx env pos)
  (let ((sp_1942 (let ((opt_1944 (or
                  (peg-ds:lit1 ctx pos #\L "L" "'L'")
                  (peg-ds:lit1 ctx pos #\u "u" "'u'")
                  (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
            (if opt_1944
                opt_1944
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1942
          (let ((sv_1943 (parse-ctx-res-val ctx)))
            (let ((sp_1945 (peg-ds:lit1 ctx sp_1942 #\' "'" "'''")))
                (if sp_1945
                    (let ((sv_1946 (parse-ctx-res-val ctx)))
                      (let ((sp_1947 (let ((rp1_1953 (or
                                      (c99ds-escape_seq ctx env sp_1945)
                                      (peg-ds:char-class ctx sp_1945 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                (if rp1_1953
                                    (let ((rv1_1954 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1953 sp_1945)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1954)) rp1_1953)
                                          (let rloop_1949 ((rcur_1950 rp1_1953) (racc_1951 (list rv1_1954)))
                                            (let ((rnext_1952 (or
                                              (c99ds-escape_seq ctx env rcur_1950)
                                              (peg-ds:char-class ctx rcur_1950 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                              (if (and rnext_1952 (> rnext_1952 rcur_1950))
                                                  (rloop_1949 rnext_1952 (cons (parse-ctx-res-val ctx) racc_1951))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1951)) rcur_1950))))))
                                    #f))))
                          (if sp_1947
                              (let ((sv_1948 (parse-ctx-res-val ctx)))
                                (let ((sp_1955 (peg-ds:lit1 ctx sp_1947 #\' "'" "'''")))
                                    (if sp_1955
                                        (let ((sv_1956 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_1943 sv_1946 sv_1948 sv_1956))
                                              sp_1955))
                                        #f)))
                              #f)))
                    #f)))
          #f)))

;;; Rule: string_literal [bare]
(define (c99ds-string_literal ctx env pos)
  (c99ds-leaf-string-literal ctx env pos))

;;; Rule: escape_seq [bare]
(define (c99ds-escape_seq ctx env pos)
  (let ((sp_1957 (peg-ds:lit1 ctx pos #\\ "\\" "'\\'")))
      (if sp_1957
          (let ((sv_1958 (parse-ctx-res-val ctx)))
            (let ((sp_1959 (peg-ds:any-char ctx sp_1957)))
                (if sp_1959
                    (let ((sv_1960 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1958 sv_1960))
                          sp_1959))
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
      (let ((np_1961 (c99ds-char_constant ctx env pos)))
          (if np_1961
              (begin
                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                np_1961)
              #f))
      (let ((np_1962 (c99ds-string_literal ctx env pos)))
          (if np_1962
              (begin
                (parse-ctx-res-val-set! ctx (cons 'str (parse-ctx-res-val ctx)))
                np_1962)
              #f))
      (let ((np_1963 (c99ds-c99_keyword ctx env pos)))
          (if np_1963
              (begin
                (parse-ctx-res-val-set! ctx (cons 'kw (parse-ctx-res-val ctx)))
                np_1963)
              #f))
      (let ((np_1964 (c99ds-identifier ctx env pos)))
          (if np_1964
              (begin
                (parse-ctx-res-val-set! ctx (cons 'id (parse-ctx-res-val ctx)))
                np_1964)
              #f))
      (let ((np_1965 (c99ds-float_constant ctx env pos)))
          (if np_1965
              (begin
                (parse-ctx-res-val-set! ctx (cons 'flt (parse-ctx-res-val ctx)))
                np_1965)
              #f))
      (let ((np_1966 (c99ds-integer_constant ctx env pos)))
          (if np_1966
              (begin
                (parse-ctx-res-val-set! ctx (cons 'int (parse-ctx-res-val ctx)))
                np_1966)
              #f))
      (let ((np_1967 (c99ds-c99_punctuator ctx env pos)))
          (if np_1967
              (begin
                (parse-ctx-res-val-set! ctx (cons 'punct (parse-ctx-res-val ctx)))
                np_1967)
              #f))))

;;; Rule: ws [bare]
(define (c99ds-ws ctx env pos)
  (c99ds-leaf-ws ctx env pos))

;;; Rule: line_comment [bare]
(define (c99ds-line_comment ctx env pos)
  (let ((sp_1968 (peg-ds:lit ctx pos "//" 2 #\/ "'//'")))
      (if sp_1968
          (let ((sv_1969 (parse-ctx-res-val ctx)))
            (let ((sp_1970 (let rloop_1972 ((rcur_1973 sp_1968) (racc_1974 '()))
                      (let ((rnext_1975 (peg-ds:char-class ctx rcur_1973 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1975 (> rnext_1975 rcur_1973))
                            (rloop_1972 rnext_1975 (cons (parse-ctx-res-val ctx) racc_1974))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1974)) rcur_1973))))))
                (if sp_1970
                    (let ((sv_1971 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1969 sv_1971))
                          sp_1970))
                    #f)))
          #f)))

;;; Rule: block_comment [bare]
(define (c99ds-block_comment ctx env pos)
  (let ((sp_1976 (peg-ds:lit ctx pos "/*" 2 #\/ "'/*'")))
      (if sp_1976
          (let ((sv_1977 (parse-ctx-res-val ctx)))
            (let ((sp_1978 (let rloop_1980 ((rcur_1981 sp_1976) (racc_1982 '()))
                      (let ((rnext_1983 (let ((sp_1984 (let ((serr_1986 (parse-ctx-suppress-err? ctx)))
                                  (parse-ctx-suppress-err?-set! ctx #t)
                                  (let ((pred_1987 (peg-ds:lit ctx rcur_1981 "*/" 2 #\* "'*/'")))
                                    (parse-ctx-suppress-err?-set! ctx serr_1986)
                                    (if pred_1987
                                        #f
                                        (begin (parse-ctx-res-val-set! ctx #t) rcur_1981))))))
                            (if sp_1984
                                (let ((sv_1985 (parse-ctx-res-val ctx)))
                                  (let ((sp_1988 (peg-ds:any-char ctx sp_1984)))
                                      (if sp_1988
                                          (let ((sv_1989 (parse-ctx-res-val ctx)))
                                            (begin
                                                (parse-ctx-res-val-set! ctx (list sv_1985 sv_1989))
                                                sp_1988))
                                          #f)))
                                #f))))
                        (if (and rnext_1983 (> rnext_1983 rcur_1981))
                            (rloop_1980 rnext_1983 (cons (parse-ctx-res-val ctx) racc_1982))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1982)) rcur_1981))))))
                (if sp_1978
                    (let ((sv_1979 (parse-ctx-res-val ctx)))
                      (let ((sp_1990 (peg-ds:lit ctx sp_1978 "*/" 2 #\* "'*/'")))
                          (if sp_1990
                              (let ((sv_1991 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1977 sv_1979 sv_1991))
                                    sp_1990))
                              #f)))
                    #f)))
          #f)))

;;; Rule: pp_line [bare]
(define (c99ds-pp_line ctx env pos)
  (let ((sp_1992 (peg-ds:lit1 ctx pos #\# "#" "'#'")))
      (if sp_1992
          (let ((sv_1993 (parse-ctx-res-val ctx)))
            (let ((sp_1994 (let rloop_1996 ((rcur_1997 sp_1992) (racc_1998 '()))
                      (let ((rnext_1999 (peg-ds:char-class ctx rcur_1997 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1999 (> rnext_1999 rcur_1997))
                            (rloop_1996 rnext_1999 (cons (parse-ctx-res-val ctx) racc_1998))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1998)) rcur_1997))))))
                (if sp_1994
                    (let ((sv_1995 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1993 sv_1995))
                          sp_1994))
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
