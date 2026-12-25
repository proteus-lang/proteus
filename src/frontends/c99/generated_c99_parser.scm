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
      (c99ds-top_asm_decl ctx env pos)
      (c99ds-function_definition ctx env pos)
      (c99ds-declaration ctx env pos)
      (c99ds-empty_external_decl ctx env pos)))))

;;; Rule: empty_external_decl [memo]
(define (c99ds-empty_external_decl ctx env pos)
  (peg-ds:rule-memo ctx 'empty_external_decl pos
    (lambda ()
      (let ((rdec_4 (let ((sp_0 (peg-ds:lit1 ctx pos #\; ";" "';'")))
      (if sp_0
          (let ((sv_1 (parse-ctx-res-val ctx)))
            (let ((sp_2 (c99ds-ws ctx env sp_0)))
                (if sp_2
                    (let ((sv_3 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1 sv_3))
                          sp_2))
                    #f)))
          #f))))
      (if rdec_4
          (c99ds-decorate-rule 'empty_external_decl ctx env pos rdec_4 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: top_asm_decl [memo]
(define (c99ds-top_asm_decl ctx env pos)
  (peg-ds:rule-memo ctx 'top_asm_decl pos
    (lambda ()
      (let ((rdec_27 (let ((sp_5 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_5
          (let ((sv_6 (parse-ctx-res-val ctx)))
            (let ((sp_7 (let ((serr_9 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_10 (c99ds-ident_cont ctx env sp_5)))
                        (parse-ctx-suppress-err?-set! ctx serr_9)
                        (if pred_10
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_5))))))
                (if sp_7
                    (let ((sv_8 (parse-ctx-res-val ctx)))
                      (let ((sp_11 (c99ds-ws ctx env sp_7)))
                          (if sp_11
                              (let ((sv_12 (parse-ctx-res-val ctx)))
                                (let ((sp_13 (peg-ds:lit1 ctx sp_11 #\( "(" "'('")))
                                    (if sp_13
                                        (let ((sv_14 (parse-ctx-res-val ctx)))
                                          (let ((sp_15 (c99ds-ws ctx env sp_13)))
                                              (if sp_15
                                                  (let ((sv_16 (parse-ctx-res-val ctx)))
                                                    (let ((sp_17 (c99ds-asm_template ctx env sp_15)))
                                                        (if sp_17
                                                            (let ((sv_18 (parse-ctx-res-val ctx)))
                                                              (let ((sp_19 (peg-ds:lit1 ctx sp_17 #\) ")" "')'")))
                                                                  (if sp_19
                                                                      (let ((sv_20 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_21 (c99ds-ws ctx env sp_19)))
                                                                            (if sp_21
                                                                                (let ((sv_22 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_23 (peg-ds:lit1 ctx sp_21 #\; ";" "';'")))
                                                                                      (if sp_23
                                                                                          (let ((sv_24 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_25 (c99ds-ws ctx env sp_23)))
                                                                                                (if sp_25
                                                                                                    (let ((sv_26 (parse-ctx-res-val ctx)))
                                                                                                      (begin
                                                                                                          (parse-ctx-res-val-set! ctx (list sv_6 sv_8 sv_12 sv_14 sv_16 sv_18 sv_20 sv_22 sv_24 sv_26))
                                                                                                          sp_25))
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
      (if rdec_27
          (c99ds-decorate-rule 'top_asm_decl ctx env pos rdec_27 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: function_definition [bare]
(define (c99ds-function_definition ctx env pos)
  (c99ds-override-function-definition ctx env pos))

;;; Rule: declaration_list [memo]
(define (c99ds-declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'declaration_list pos
    (lambda ()
      (let ((rp1_32 (c99ds-declaration ctx env pos)))
      (if rp1_32
          (let ((rv1_33 (parse-ctx-res-val ctx)))
            (if (<= rp1_32 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_33)) rp1_32)
                (let rloop_28 ((rcur_29 rp1_32) (racc_30 (list rv1_33)))
                  (let ((rnext_31 (c99ds-declaration ctx env rcur_29)))
                    (if (and rnext_31 (> rnext_31 rcur_29))
                        (rloop_28 rnext_31 (cons (parse-ctx-res-val ctx) racc_30))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_30)) rcur_29))))))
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
      (let ((rdec_43 (let ((sp_34 (c99ds-explicit_declaration_specifiers ctx env pos)))
      (if sp_34
          (let ((sv_35 (parse-ctx-res-val ctx)))
            (let ((sp_36 (let ((opt_38 (c99ds-init_declarator_list ctx env sp_34)))
                      (if opt_38
                          opt_38
                          (begin (parse-ctx-res-val-set! ctx #f) sp_34)))))
                (if sp_36
                    (let ((sv_37 (parse-ctx-res-val ctx)))
                      (let ((sp_39 (peg-ds:lit1 ctx sp_36 #\; ";" "';'")))
                          (if sp_39
                              (let ((sv_40 (parse-ctx-res-val ctx)))
                                (let ((sp_41 (c99ds-ws ctx env sp_39)))
                                    (if sp_41
                                        (let ((sv_42 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_35 sv_37 sv_40 sv_42))
                                              sp_41))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_43
          (c99ds-decorate-rule 'explicit_declaration ctx env pos rdec_43 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration [memo]
(define (c99ds-typedef_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration pos
    (lambda ()
      (let ((rdec_52 (let ((sp_44 (c99ds-typedef_declaration_specifiers ctx env pos)))
      (if sp_44
          (let ((sv_45 (parse-ctx-res-val ctx)))
            (let ((sp_46 (c99ds-typedef_init_declarator_list ctx env sp_44)))
                (if sp_46
                    (let ((sv_47 (parse-ctx-res-val ctx)))
                      (let ((sp_48 (peg-ds:lit1 ctx sp_46 #\; ";" "';'")))
                          (if sp_48
                              (let ((sv_49 (parse-ctx-res-val ctx)))
                                (let ((sp_50 (c99ds-ws ctx env sp_48)))
                                    (if sp_50
                                        (let ((sv_51 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_45 sv_47 sv_49 sv_51))
                                              sp_50))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_52
          (c99ds-decorate-rule 'typedef_declaration ctx env pos rdec_52 (parse-ctx-res-val ctx))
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
      (let ((rdec_91 (let ((sp_53 (let rloop_55 ((rcur_56 pos) (racc_57 '()))
            (let ((rnext_58 (let ((sp_59 (c99ds-decl_prefix ctx env rcur_56)))
                  (if sp_59
                      (let ((sv_60 (parse-ctx-res-val ctx)))
                        (let ((sp_61 (c99ds-ws ctx env sp_59)))
                            (if sp_61
                                (let ((sv_62 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_60 sv_62))
                                      sp_61))
                                #f)))
                      #f))))
              (if (and rnext_58 (> rnext_58 rcur_56))
                  (rloop_55 rnext_58 (cons (parse-ctx-res-val ctx) racc_57))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_57)) rcur_56))))))
      (if sp_53
          (let ((sv_54 (parse-ctx-res-val ctx)))
            (let ((sp_63 (or
                      (let ((sp_65 (c99ds-builtin_type_specifier ctx env sp_53)))
                          (if sp_65
                              (let ((sv_66 (parse-ctx-res-val ctx)))
                                (let ((sp_67 (let rloop_69 ((rcur_70 sp_65) (racc_71 '()))
                                          (let ((rnext_72 (let ((sp_73 (c99ds-ws ctx env rcur_70)))
                                                (if sp_73
                                                    (let ((sv_74 (parse-ctx-res-val ctx)))
                                                      (let ((sp_75 (or
                                                                (c99ds-decl_prefix ctx env sp_73)
                                                                (c99ds-builtin_type_specifier ctx env sp_73))))
                                                          (if sp_75
                                                              (let ((sv_76 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_74 sv_76))
                                                                    sp_75))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_72 (> rnext_72 rcur_70))
                                                (rloop_69 rnext_72 (cons (parse-ctx-res-val ctx) racc_71))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_71)) rcur_70))))))
                                    (if sp_67
                                        (let ((sv_68 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_66 sv_68))
                                              sp_67))
                                        #f)))
                              #f))
                      (let ((sp_77 (or
                                (c99ds-aggregate_or_enum_specifier ctx env sp_53)
                                (c99ds-typeof_specifier ctx env sp_53)
                                (c99ds-atomic_type_specifier ctx env sp_53))))
                          (if sp_77
                              (let ((sv_78 (parse-ctx-res-val ctx)))
                                (let ((sp_79 (let rloop_81 ((rcur_82 sp_77) (racc_83 '()))
                                          (let ((rnext_84 (let ((sp_85 (c99ds-ws ctx env rcur_82)))
                                                (if sp_85
                                                    (let ((sv_86 (parse-ctx-res-val ctx)))
                                                      (let ((sp_87 (c99ds-decl_prefix ctx env sp_85)))
                                                          (if sp_87
                                                              (let ((sv_88 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_86 sv_88))
                                                                    sp_87))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_84 (> rnext_84 rcur_82))
                                                (rloop_81 rnext_84 (cons (parse-ctx-res-val ctx) racc_83))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_83)) rcur_82))))))
                                    (if sp_79
                                        (let ((sv_80 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_78 sv_80))
                                              sp_79))
                                        #f)))
                              #f)))))
                (if sp_63
                    (let ((sv_64 (parse-ctx-res-val ctx)))
                      (let ((sp_89 (c99ds-ws ctx env sp_63)))
                          (if sp_89
                              (let ((sv_90 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_54 sv_64 sv_90))
                                    sp_89))
                              #f)))
                    #f)))
          #f))))
      (if rdec_91
          (c99ds-decorate-rule 'explicit_declaration_specifiers ctx env pos rdec_91 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration_specifiers [memo]
(define (c99ds-typedef_declaration_specifiers ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration_specifiers pos
    (lambda ()
      (let ((rdec_116 (let ((sp_92 (let rloop_94 ((rcur_95 pos) (racc_96 '()))
            (let ((rnext_97 (let ((sp_98 (c99ds-decl_prefix ctx env rcur_95)))
                  (if sp_98
                      (let ((sv_99 (parse-ctx-res-val ctx)))
                        (let ((sp_100 (c99ds-ws ctx env sp_98)))
                            (if sp_100
                                (let ((sv_101 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_99 sv_101))
                                      sp_100))
                                #f)))
                      #f))))
              (if (and rnext_97 (> rnext_97 rcur_95))
                  (rloop_94 rnext_97 (cons (parse-ctx-res-val ctx) racc_96))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_96)) rcur_95))))))
      (if sp_92
          (let ((sv_93 (parse-ctx-res-val ctx)))
            (let ((sp_102 (c99ds-typedef_name ctx env sp_92)))
                (if sp_102
                    (let ((sv_103 (parse-ctx-res-val ctx)))
                      (let ((sp_104 (let rloop_106 ((rcur_107 sp_102) (racc_108 '()))
                                (let ((rnext_109 (let ((sp_110 (c99ds-ws ctx env rcur_107)))
                                      (if sp_110
                                          (let ((sv_111 (parse-ctx-res-val ctx)))
                                            (let ((sp_112 (c99ds-decl_prefix ctx env sp_110)))
                                                (if sp_112
                                                    (let ((sv_113 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_111 sv_113))
                                                          sp_112))
                                                    #f)))
                                          #f))))
                                  (if (and rnext_109 (> rnext_109 rcur_107))
                                      (rloop_106 rnext_109 (cons (parse-ctx-res-val ctx) racc_108))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_108)) rcur_107))))))
                          (if sp_104
                              (let ((sv_105 (parse-ctx-res-val ctx)))
                                (let ((sp_114 (c99ds-ws ctx env sp_104)))
                                    (if sp_114
                                        (let ((sv_115 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_93 sv_103 sv_105 sv_115))
                                              sp_114))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_116
          (c99ds-decorate-rule 'typedef_declaration_specifiers ctx env pos rdec_116 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: decl_prefix [memo]
(define (c99ds-decl_prefix ctx env pos)
  (peg-ds:rule-memo ctx 'decl_prefix pos
    (lambda ()
      (or
      (c99ds-storage_class_specifier ctx env pos)
      (c99ds-type_qualifier ctx env pos)
      (c99ds-function_specifier ctx env pos)
      (let ((sp_117 (peg-ds:lit ctx pos "__extension__" 13 #\_ "'__extension__'")))
          (if sp_117
              (let ((sv_118 (parse-ctx-res-val ctx)))
                (let ((sp_119 (let ((serr_121 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_122 (c99ds-ident_cont ctx env sp_117)))
                            (parse-ctx-suppress-err?-set! ctx serr_121)
                            (if pred_122
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_117))))))
                    (if sp_119
                        (let ((sv_120 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_118 sv_120))
                              sp_119))
                        #f)))
              #f))
      (c99ds-gnu_attribute ctx env pos)))))

;;; Rule: typeof_specifier [memo]
(define (c99ds-typeof_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'typeof_specifier pos
    (lambda ()
      (let ((rdec_141 (let ((sp_123 (or
            (peg-ds:lit ctx pos "__typeof__" 10 #\_ "'__typeof__'")
            (peg-ds:lit ctx pos "__typeof" 8 #\_ "'__typeof'")
            (peg-ds:lit ctx pos "typeof" 6 #\t "'typeof'"))))
      (if sp_123
          (let ((sv_124 (parse-ctx-res-val ctx)))
            (let ((sp_125 (let ((serr_127 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_128 (c99ds-ident_cont ctx env sp_123)))
                        (parse-ctx-suppress-err?-set! ctx serr_127)
                        (if pred_128
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_123))))))
                (if sp_125
                    (let ((sv_126 (parse-ctx-res-val ctx)))
                      (let ((sp_129 (c99ds-ws ctx env sp_125)))
                          (if sp_129
                              (let ((sv_130 (parse-ctx-res-val ctx)))
                                (let ((sp_131 (peg-ds:lit1 ctx sp_129 #\( "(" "'('")))
                                    (if sp_131
                                        (let ((sv_132 (parse-ctx-res-val ctx)))
                                          (let ((sp_133 (c99ds-ws ctx env sp_131)))
                                              (if sp_133
                                                  (let ((sv_134 (parse-ctx-res-val ctx)))
                                                    (let ((sp_135 (or
                                                              (c99ds-type_name ctx env sp_133)
                                                              (c99ds-expr ctx env sp_133))))
                                                        (if sp_135
                                                            (let ((sv_136 (parse-ctx-res-val ctx)))
                                                              (let ((sp_137 (peg-ds:lit1 ctx sp_135 #\) ")" "')'")))
                                                                  (if sp_137
                                                                      (let ((sv_138 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_139 (c99ds-ws ctx env sp_137)))
                                                                            (if sp_139
                                                                                (let ((sv_140 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_124 sv_126 sv_130 sv_132 sv_134 sv_136 sv_138 sv_140))
                                                                                      sp_139))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_141
          (c99ds-decorate-rule 'typeof_specifier ctx env pos rdec_141 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: atomic_type_specifier [memo]
(define (c99ds-atomic_type_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'atomic_type_specifier pos
    (lambda ()
      (let ((rdec_160 (let ((sp_142 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
      (if sp_142
          (let ((sv_143 (parse-ctx-res-val ctx)))
            (let ((sp_144 (let ((serr_146 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_147 (c99ds-ident_cont ctx env sp_142)))
                        (parse-ctx-suppress-err?-set! ctx serr_146)
                        (if pred_147
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_142))))))
                (if sp_144
                    (let ((sv_145 (parse-ctx-res-val ctx)))
                      (let ((sp_148 (c99ds-ws ctx env sp_144)))
                          (if sp_148
                              (let ((sv_149 (parse-ctx-res-val ctx)))
                                (let ((sp_150 (peg-ds:lit1 ctx sp_148 #\( "(" "'('")))
                                    (if sp_150
                                        (let ((sv_151 (parse-ctx-res-val ctx)))
                                          (let ((sp_152 (c99ds-ws ctx env sp_150)))
                                              (if sp_152
                                                  (let ((sv_153 (parse-ctx-res-val ctx)))
                                                    (let ((sp_154 (c99ds-type_name ctx env sp_152)))
                                                        (if sp_154
                                                            (let ((sv_155 (parse-ctx-res-val ctx)))
                                                              (let ((sp_156 (peg-ds:lit1 ctx sp_154 #\) ")" "')'")))
                                                                  (if sp_156
                                                                      (let ((sv_157 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_158 (c99ds-ws ctx env sp_156)))
                                                                            (if sp_158
                                                                                (let ((sv_159 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_143 sv_145 sv_149 sv_151 sv_153 sv_155 sv_157 sv_159))
                                                                                      sp_158))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_160
          (c99ds-decorate-rule 'atomic_type_specifier ctx env pos rdec_160 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: gnu_attribute [memo]
(define (c99ds-gnu_attribute ctx env pos)
  (peg-ds:rule-memo ctx 'gnu_attribute pos
    (lambda ()
      (let ((rdec_188 (let ((sp_161 (or
            (peg-ds:lit ctx pos "__attribute__" 13 #\_ "'__attribute__'")
            (peg-ds:lit ctx pos "__attribute" 11 #\_ "'__attribute'"))))
      (if sp_161
          (let ((sv_162 (parse-ctx-res-val ctx)))
            (let ((sp_163 (let ((serr_165 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_166 (c99ds-ident_cont ctx env sp_161)))
                        (parse-ctx-suppress-err?-set! ctx serr_165)
                        (if pred_166
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_161))))))
                (if sp_163
                    (let ((sv_164 (parse-ctx-res-val ctx)))
                      (let ((sp_167 (c99ds-ws ctx env sp_163)))
                          (if sp_167
                              (let ((sv_168 (parse-ctx-res-val ctx)))
                                (let ((sp_169 (peg-ds:lit1 ctx sp_167 #\( "(" "'('")))
                                    (if sp_169
                                        (let ((sv_170 (parse-ctx-res-val ctx)))
                                          (let ((sp_171 (c99ds-ws ctx env sp_169)))
                                              (if sp_171
                                                  (let ((sv_172 (parse-ctx-res-val ctx)))
                                                    (let ((sp_173 (peg-ds:lit1 ctx sp_171 #\( "(" "'('")))
                                                        (if sp_173
                                                            (let ((sv_174 (parse-ctx-res-val ctx)))
                                                              (let ((sp_175 (c99ds-ws ctx env sp_173)))
                                                                  (if sp_175
                                                                      (let ((sv_176 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_177 (let ((opt_179 (c99ds-attr_arg_list ctx env sp_175)))
                                                                                  (if opt_179
                                                                                      opt_179
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_175)))))
                                                                            (if sp_177
                                                                                (let ((sv_178 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_180 (peg-ds:lit1 ctx sp_177 #\) ")" "')'")))
                                                                                      (if sp_180
                                                                                          (let ((sv_181 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_182 (c99ds-ws ctx env sp_180)))
                                                                                                (if sp_182
                                                                                                    (let ((sv_183 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_184 (peg-ds:lit1 ctx sp_182 #\) ")" "')'")))
                                                                                                          (if sp_184
                                                                                                              (let ((sv_185 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_186 (c99ds-ws ctx env sp_184)))
                                                                                                                    (if sp_186
                                                                                                                        (let ((sv_187 (parse-ctx-res-val ctx)))
                                                                                                                          (begin
                                                                                                                              (parse-ctx-res-val-set! ctx (list sv_162 sv_164 sv_168 sv_170 sv_172 sv_174 sv_176 sv_178 sv_181 sv_183 sv_185 sv_187))
                                                                                                                              sp_186))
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
      (if rdec_188
          (c99ds-decorate-rule 'gnu_attribute ctx env pos rdec_188 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg_list [memo]
(define (c99ds-attr_arg_list ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg_list pos
    (lambda ()
      (let ((rdec_205 (let ((sp_189 (let ((np_191 (c99ds-attr_arg ctx env pos)))
            (if np_191
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_191)
                #f))))
      (if sp_189
          (let ((sv_190 (parse-ctx-res-val ctx)))
            (let ((sp_192 (let ((np_194 (let rloop_195 ((rcur_196 sp_189) (racc_197 '()))
                            (let ((rnext_198 (let ((sp_199 (peg-ds:lit1 ctx rcur_196 #\, "," "','")))
                                  (if sp_199
                                      (let ((sv_200 (parse-ctx-res-val ctx)))
                                        (let ((sp_201 (c99ds-ws ctx env sp_199)))
                                            (if sp_201
                                                (let ((sv_202 (parse-ctx-res-val ctx)))
                                                  (let ((sp_203 (c99ds-attr_arg ctx env sp_201)))
                                                      (if sp_203
                                                          (let ((sv_204 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_200 sv_202 sv_204))
                                                                sp_203))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_198 (> rnext_198 rcur_196))
                                  (rloop_195 rnext_198 (cons (parse-ctx-res-val ctx) racc_197))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_197)) rcur_196))))))
                      (if np_194
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_194)
                          #f))))
                (if sp_192
                    (let ((sv_193 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_190 sv_193))
                          sp_192))
                    #f)))
          #f))))
      (if rdec_205
          (c99ds-decorate-rule 'attr_arg_list ctx env pos rdec_205 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg [memo]
(define (c99ds-attr_arg ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg pos
    (lambda ()
      (let ((rdec_212 (let ((rp1_210 (c99ds-attr_token ctx env pos)))
      (if rp1_210
          (let ((rv1_211 (parse-ctx-res-val ctx)))
            (if (<= rp1_210 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_211)) rp1_210)
                (let rloop_206 ((rcur_207 rp1_210) (racc_208 (list rv1_211)))
                  (let ((rnext_209 (c99ds-attr_token ctx env rcur_207)))
                    (if (and rnext_209 (> rnext_209 rcur_207))
                        (rloop_206 rnext_209 (cons (parse-ctx-res-val ctx) racc_208))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_208)) rcur_207))))))
          #f))))
      (if rdec_212
          (c99ds-decorate-rule 'attr_arg ctx env pos rdec_212 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_token [memo]
(define (c99ds-attr_token ctx env pos)
  (peg-ds:rule-memo ctx 'attr_token pos
    (lambda ()
      (or
      (let ((sp_213 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_213
              (let ((sv_214 (parse-ctx-res-val ctx)))
                (let ((sp_215 (c99ds-ws ctx env sp_213)))
                    (if sp_215
                        (let ((sv_216 (parse-ctx-res-val ctx)))
                          (let ((sp_217 (let rloop_219 ((rcur_220 sp_215) (racc_221 '()))
                                    (let ((rnext_222 (c99ds-attr_balanced ctx env rcur_220)))
                                      (if (and rnext_222 (> rnext_222 rcur_220))
                                          (rloop_219 rnext_222 (cons (parse-ctx-res-val ctx) racc_221))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_221)) rcur_220))))))
                              (if sp_217
                                  (let ((sv_218 (parse-ctx-res-val ctx)))
                                    (let ((sp_223 (peg-ds:lit1 ctx sp_217 #\) ")" "')'")))
                                        (if sp_223
                                            (let ((sv_224 (parse-ctx-res-val ctx)))
                                              (let ((sp_225 (c99ds-ws ctx env sp_223)))
                                                  (if sp_225
                                                      (let ((sv_226 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_214 sv_216 sv_218 sv_224 sv_226))
                                                            sp_225))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_227 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_227
              (let ((sv_228 (parse-ctx-res-val ctx)))
                (let ((sp_229 (c99ds-ws ctx env sp_227)))
                    (if sp_229
                        (let ((sv_230 (parse-ctx-res-val ctx)))
                          (let ((sp_231 (let rloop_233 ((rcur_234 sp_229) (racc_235 '()))
                                    (let ((rnext_236 (c99ds-attr_balanced ctx env rcur_234)))
                                      (if (and rnext_236 (> rnext_236 rcur_234))
                                          (rloop_233 rnext_236 (cons (parse-ctx-res-val ctx) racc_235))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_235)) rcur_234))))))
                              (if sp_231
                                  (let ((sv_232 (parse-ctx-res-val ctx)))
                                    (let ((sp_237 (peg-ds:lit1 ctx sp_231 #\] "]" "']'")))
                                        (if sp_237
                                            (let ((sv_238 (parse-ctx-res-val ctx)))
                                              (let ((sp_239 (c99ds-ws ctx env sp_237)))
                                                  (if sp_239
                                                      (let ((sv_240 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_228 sv_230 sv_232 sv_238 sv_240))
                                                            sp_239))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_241 (c99ds-string_literal ctx env pos)))
          (if sp_241
              (let ((sv_242 (parse-ctx-res-val ctx)))
                (let ((sp_243 (c99ds-ws ctx env sp_241)))
                    (if sp_243
                        (let ((sv_244 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_242 sv_244))
                              sp_243))
                        #f)))
              #f))
      (let ((sp_245 (c99ds-constant ctx env pos)))
          (if sp_245
              (let ((sv_246 (parse-ctx-res-val ctx)))
                (let ((sp_247 (c99ds-ws ctx env sp_245)))
                    (if sp_247
                        (let ((sv_248 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_246 sv_248))
                              sp_247))
                        #f)))
              #f))
      (let ((sp_249 (c99ds-c99_keyword ctx env pos)))
          (if sp_249
              (let ((sv_250 (parse-ctx-res-val ctx)))
                (let ((sp_251 (c99ds-ws ctx env sp_249)))
                    (if sp_251
                        (let ((sv_252 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_250 sv_252))
                              sp_251))
                        #f)))
              #f))
      (let ((sp_253 (c99ds-identifier ctx env pos)))
          (if sp_253
              (let ((sv_254 (parse-ctx-res-val ctx)))
                (let ((sp_255 (c99ds-ws ctx env sp_253)))
                    (if sp_255
                        (let ((sv_256 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_254 sv_256))
                              sp_255))
                        #f)))
              #f))
      (let ((sp_257 (let ((serr_259 (parse-ctx-suppress-err? ctx)))
                (parse-ctx-suppress-err?-set! ctx #t)
                (let ((pred_260 (or
                        (peg-ds:lit1 ctx pos #\( "(" "'('")
                        (peg-ds:lit1 ctx pos #\) ")" "')'")
                        (peg-ds:lit1 ctx pos #\[ "[" "'['")
                        (peg-ds:lit1 ctx pos #\] "]" "']'")
                        (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                        (peg-ds:lit1 ctx pos #\} "}" "'}'")
                        (peg-ds:lit1 ctx pos #\, "," "','"))))
                  (parse-ctx-suppress-err?-set! ctx serr_259)
                  (if pred_260
                      #f
                      (begin (parse-ctx-res-val-set! ctx #t) pos))))))
          (if sp_257
              (let ((sv_258 (parse-ctx-res-val ctx)))
                (let ((sp_261 (c99ds-c99_punctuator ctx env sp_257)))
                    (if sp_261
                        (let ((sv_262 (parse-ctx-res-val ctx)))
                          (let ((sp_263 (c99ds-ws ctx env sp_261)))
                              (if sp_263
                                  (let ((sv_264 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_258 sv_262 sv_264))
                                        sp_263))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: attr_balanced [memo]
(define (c99ds-attr_balanced ctx env pos)
  (peg-ds:rule-memo ctx 'attr_balanced pos
    (lambda ()
      (or
      (let ((sp_265 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_265
              (let ((sv_266 (parse-ctx-res-val ctx)))
                (let ((sp_267 (c99ds-ws ctx env sp_265)))
                    (if sp_267
                        (let ((sv_268 (parse-ctx-res-val ctx)))
                          (let ((sp_269 (let rloop_271 ((rcur_272 sp_267) (racc_273 '()))
                                    (let ((rnext_274 (c99ds-attr_balanced ctx env rcur_272)))
                                      (if (and rnext_274 (> rnext_274 rcur_272))
                                          (rloop_271 rnext_274 (cons (parse-ctx-res-val ctx) racc_273))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_273)) rcur_272))))))
                              (if sp_269
                                  (let ((sv_270 (parse-ctx-res-val ctx)))
                                    (let ((sp_275 (peg-ds:lit1 ctx sp_269 #\) ")" "')'")))
                                        (if sp_275
                                            (let ((sv_276 (parse-ctx-res-val ctx)))
                                              (let ((sp_277 (c99ds-ws ctx env sp_275)))
                                                  (if sp_277
                                                      (let ((sv_278 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_266 sv_268 sv_270 sv_276 sv_278))
                                                            sp_277))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_279 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_279
              (let ((sv_280 (parse-ctx-res-val ctx)))
                (let ((sp_281 (c99ds-ws ctx env sp_279)))
                    (if sp_281
                        (let ((sv_282 (parse-ctx-res-val ctx)))
                          (let ((sp_283 (let rloop_285 ((rcur_286 sp_281) (racc_287 '()))
                                    (let ((rnext_288 (c99ds-attr_balanced ctx env rcur_286)))
                                      (if (and rnext_288 (> rnext_288 rcur_286))
                                          (rloop_285 rnext_288 (cons (parse-ctx-res-val ctx) racc_287))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_287)) rcur_286))))))
                              (if sp_283
                                  (let ((sv_284 (parse-ctx-res-val ctx)))
                                    (let ((sp_289 (peg-ds:lit1 ctx sp_283 #\] "]" "']'")))
                                        (if sp_289
                                            (let ((sv_290 (parse-ctx-res-val ctx)))
                                              (let ((sp_291 (c99ds-ws ctx env sp_289)))
                                                  (if sp_291
                                                      (let ((sv_292 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_280 sv_282 sv_284 sv_290 sv_292))
                                                            sp_291))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_293 (c99ds-string_literal ctx env pos)))
          (if sp_293
              (let ((sv_294 (parse-ctx-res-val ctx)))
                (let ((sp_295 (c99ds-ws ctx env sp_293)))
                    (if sp_295
                        (let ((sv_296 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_294 sv_296))
                              sp_295))
                        #f)))
              #f))
      (let ((sp_297 (c99ds-constant ctx env pos)))
          (if sp_297
              (let ((sv_298 (parse-ctx-res-val ctx)))
                (let ((sp_299 (c99ds-ws ctx env sp_297)))
                    (if sp_299
                        (let ((sv_300 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_298 sv_300))
                              sp_299))
                        #f)))
              #f))
      (let ((sp_301 (c99ds-c99_keyword ctx env pos)))
          (if sp_301
              (let ((sv_302 (parse-ctx-res-val ctx)))
                (let ((sp_303 (c99ds-ws ctx env sp_301)))
                    (if sp_303
                        (let ((sv_304 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_302 sv_304))
                              sp_303))
                        #f)))
              #f))
      (let ((sp_305 (c99ds-identifier ctx env pos)))
          (if sp_305
              (let ((sv_306 (parse-ctx-res-val ctx)))
                (let ((sp_307 (c99ds-ws ctx env sp_305)))
                    (if sp_307
                        (let ((sv_308 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_306 sv_308))
                              sp_307))
                        #f)))
              #f))
      (let ((sp_309 (peg-ds:lit1 ctx pos #\, "," "','")))
          (if sp_309
              (let ((sv_310 (parse-ctx-res-val ctx)))
                (let ((sp_311 (c99ds-ws ctx env sp_309)))
                    (if sp_311
                        (let ((sv_312 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_310 sv_312))
                              sp_311))
                        #f)))
              #f))
      (let ((sp_313 (let ((serr_315 (parse-ctx-suppress-err? ctx)))
                (parse-ctx-suppress-err?-set! ctx #t)
                (let ((pred_316 (or
                        (peg-ds:lit1 ctx pos #\( "(" "'('")
                        (peg-ds:lit1 ctx pos #\) ")" "')'")
                        (peg-ds:lit1 ctx pos #\[ "[" "'['")
                        (peg-ds:lit1 ctx pos #\] "]" "']'")
                        (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                        (peg-ds:lit1 ctx pos #\} "}" "'}'")
                        (peg-ds:lit1 ctx pos #\, "," "','"))))
                  (parse-ctx-suppress-err?-set! ctx serr_315)
                  (if pred_316
                      #f
                      (begin (parse-ctx-res-val-set! ctx #t) pos))))))
          (if sp_313
              (let ((sv_314 (parse-ctx-res-val ctx)))
                (let ((sp_317 (c99ds-c99_punctuator ctx env sp_313)))
                    (if sp_317
                        (let ((sv_318 (parse-ctx-res-val ctx)))
                          (let ((sp_319 (c99ds-ws ctx env sp_317)))
                              (if sp_319
                                  (let ((sv_320 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_314 sv_318 sv_320))
                                        sp_319))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: decl_asm_label [bare]
(define (c99ds-decl_asm_label ctx env pos)
  (let ((rdec_339 (let ((sp_321 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_321
          (let ((sv_322 (parse-ctx-res-val ctx)))
            (let ((sp_323 (let ((serr_325 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_326 (c99ds-ident_cont ctx env sp_321)))
                        (parse-ctx-suppress-err?-set! ctx serr_325)
                        (if pred_326
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_321))))))
                (if sp_323
                    (let ((sv_324 (parse-ctx-res-val ctx)))
                      (let ((sp_327 (c99ds-ws ctx env sp_323)))
                          (if sp_327
                              (let ((sv_328 (parse-ctx-res-val ctx)))
                                (let ((sp_329 (peg-ds:lit1 ctx sp_327 #\( "(" "'('")))
                                    (if sp_329
                                        (let ((sv_330 (parse-ctx-res-val ctx)))
                                          (let ((sp_331 (c99ds-ws ctx env sp_329)))
                                              (if sp_331
                                                  (let ((sv_332 (parse-ctx-res-val ctx)))
                                                    (let ((sp_333 (c99ds-asm_template ctx env sp_331)))
                                                        (if sp_333
                                                            (let ((sv_334 (parse-ctx-res-val ctx)))
                                                              (let ((sp_335 (peg-ds:lit1 ctx sp_333 #\) ")" "')'")))
                                                                  (if sp_335
                                                                      (let ((sv_336 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_337 (c99ds-ws ctx env sp_335)))
                                                                            (if sp_337
                                                                                (let ((sv_338 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_322 sv_324 sv_328 sv_330 sv_332 sv_334 sv_336 sv_338))
                                                                                      sp_337))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_339
          (c99ds-decorate-rule 'decl_asm_label ctx env pos rdec_339 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: init_declarator_list [memo]
(define (c99ds-init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator_list pos
    (lambda ()
      (let ((rdec_356 (let ((sp_340 (let ((np_342 (c99ds-init_declarator ctx env pos)))
            (if np_342
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_342)
                #f))))
      (if sp_340
          (let ((sv_341 (parse-ctx-res-val ctx)))
            (let ((sp_343 (let ((np_345 (let rloop_346 ((rcur_347 sp_340) (racc_348 '()))
                            (let ((rnext_349 (let ((sp_350 (peg-ds:lit1 ctx rcur_347 #\, "," "','")))
                                  (if sp_350
                                      (let ((sv_351 (parse-ctx-res-val ctx)))
                                        (let ((sp_352 (c99ds-ws ctx env sp_350)))
                                            (if sp_352
                                                (let ((sv_353 (parse-ctx-res-val ctx)))
                                                  (let ((sp_354 (c99ds-init_declarator ctx env sp_352)))
                                                      (if sp_354
                                                          (let ((sv_355 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_351 sv_353 sv_355))
                                                                sp_354))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_349 (> rnext_349 rcur_347))
                                  (rloop_346 rnext_349 (cons (parse-ctx-res-val ctx) racc_348))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_348)) rcur_347))))))
                      (if np_345
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_345)
                          #f))))
                (if sp_343
                    (let ((sv_344 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_341 sv_344))
                          sp_343))
                    #f)))
          #f))))
      (if rdec_356
          (c99ds-decorate-rule 'init_declarator_list ctx env pos rdec_356 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator_list [memo]
(define (c99ds-typedef_init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_init_declarator_list pos
    (lambda ()
      (let ((rdec_373 (let ((sp_357 (let ((np_359 (c99ds-typedef_init_declarator ctx env pos)))
            (if np_359
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_359)
                #f))))
      (if sp_357
          (let ((sv_358 (parse-ctx-res-val ctx)))
            (let ((sp_360 (let ((np_362 (let rloop_363 ((rcur_364 sp_357) (racc_365 '()))
                            (let ((rnext_366 (let ((sp_367 (peg-ds:lit1 ctx rcur_364 #\, "," "','")))
                                  (if sp_367
                                      (let ((sv_368 (parse-ctx-res-val ctx)))
                                        (let ((sp_369 (c99ds-ws ctx env sp_367)))
                                            (if sp_369
                                                (let ((sv_370 (parse-ctx-res-val ctx)))
                                                  (let ((sp_371 (c99ds-init_declarator ctx env sp_369)))
                                                      (if sp_371
                                                          (let ((sv_372 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_368 sv_370 sv_372))
                                                                sp_371))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_366 (> rnext_366 rcur_364))
                                  (rloop_363 rnext_366 (cons (parse-ctx-res-val ctx) racc_365))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_365)) rcur_364))))))
                      (if np_362
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_362)
                          #f))))
                (if sp_360
                    (let ((sv_361 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_358 sv_361))
                          sp_360))
                    #f)))
          #f))))
      (if rdec_373
          (c99ds-decorate-rule 'typedef_init_declarator_list ctx env pos rdec_373 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: init_declarator [memo]
(define (c99ds-init_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator pos
    (lambda ()
      (let ((rdec_394 (let ((sp_374 (c99ds-declarator ctx env pos)))
      (if sp_374
          (let ((sv_375 (parse-ctx-res-val ctx)))
            (let ((sp_376 (let ((opt_378 (c99ds-decl_asm_label ctx env sp_374)))
                      (if opt_378
                          opt_378
                          (begin (parse-ctx-res-val-set! ctx #f) sp_374)))))
                (if sp_376
                    (let ((sv_377 (parse-ctx-res-val ctx)))
                      (let ((sp_379 (let rloop_381 ((rcur_382 sp_376) (racc_383 '()))
                                (let ((rnext_384 (c99ds-gnu_attribute ctx env rcur_382)))
                                  (if (and rnext_384 (> rnext_384 rcur_382))
                                      (rloop_381 rnext_384 (cons (parse-ctx-res-val ctx) racc_383))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_383)) rcur_382))))))
                          (if sp_379
                              (let ((sv_380 (parse-ctx-res-val ctx)))
                                (let ((sp_385 (let ((opt_387 (let ((sp_388 (peg-ds:lit1 ctx sp_379 #\= "=" "'='")))
                                                (if sp_388
                                                    (let ((sv_389 (parse-ctx-res-val ctx)))
                                                      (let ((sp_390 (c99ds-ws ctx env sp_388)))
                                                          (if sp_390
                                                              (let ((sv_391 (parse-ctx-res-val ctx)))
                                                                (let ((sp_392 (c99ds-initializer ctx env sp_390)))
                                                                    (if sp_392
                                                                        (let ((sv_393 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_389 sv_391 sv_393))
                                                                              sp_392))
                                                                        #f)))
                                                              #f)))
                                                    #f))))
                                          (if opt_387
                                              opt_387
                                              (begin (parse-ctx-res-val-set! ctx #f) sp_379)))))
                                    (if sp_385
                                        (let ((sv_386 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_375 sv_377 sv_380 sv_386))
                                              sp_385))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_394
          (c99ds-decorate-rule 'init_declarator ctx env pos rdec_394 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator [bare]
(define (c99ds-typedef_init_declarator ctx env pos)
  (c99ds-override-typedef-init-declarator ctx env pos))

;;; Rule: storage_class_specifier [bare]
(define (c99ds-storage_class_specifier ctx env pos)
  (let ((rdec_401 (let ((sp_395 (or
            (peg-ds:lit ctx pos "typedef" 7 #\t "'typedef'")
            (peg-ds:lit ctx pos "extern" 6 #\e "'extern'")
            (peg-ds:lit ctx pos "static" 6 #\s "'static'")
            (peg-ds:lit ctx pos "auto" 4 #\a "'auto'")
            (peg-ds:lit ctx pos "register" 8 #\r "'register'"))))
      (if sp_395
          (let ((sv_396 (parse-ctx-res-val ctx)))
            (let ((sp_397 (let ((serr_399 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_400 (c99ds-ident_cont ctx env sp_395)))
                        (parse-ctx-suppress-err?-set! ctx serr_399)
                        (if pred_400
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_395))))))
                (if sp_397
                    (let ((sv_398 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_396 sv_398))
                          sp_397))
                    #f)))
          #f))))
      (if rdec_401
          (c99ds-decorate-rule 'storage_class_specifier ctx env pos rdec_401 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: builtin_type_specifier [bare]
(define (c99ds-builtin_type_specifier ctx env pos)
  (let ((rdec_408 (let ((sp_402 (or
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
      (if sp_402
          (let ((sv_403 (parse-ctx-res-val ctx)))
            (let ((sp_404 (let ((serr_406 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_407 (c99ds-ident_cont ctx env sp_402)))
                        (parse-ctx-suppress-err?-set! ctx serr_406)
                        (if pred_407
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_402))))))
                (if sp_404
                    (let ((sv_405 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_403 sv_405))
                          sp_404))
                    #f)))
          #f))))
      (if rdec_408
          (c99ds-decorate-rule 'builtin_type_specifier ctx env pos rdec_408 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: type_qualifier [bare]
(define (c99ds-type_qualifier ctx env pos)
  (let ((rdec_429 (or
      (let ((sp_409 (or
                (peg-ds:lit ctx pos "__const__" 9 #\_ "'__const__'")
                (peg-ds:lit ctx pos "__const" 7 #\_ "'__const'")
                (peg-ds:lit ctx pos "const" 5 #\c "'const'")
                (peg-ds:lit ctx pos "__restrict__" 12 #\_ "'__restrict__'")
                (peg-ds:lit ctx pos "__restrict" 10 #\_ "'__restrict'")
                (peg-ds:lit ctx pos "restrict" 8 #\r "'restrict'")
                (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
                (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
                (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'"))))
          (if sp_409
              (let ((sv_410 (parse-ctx-res-val ctx)))
                (let ((sp_411 (let ((serr_413 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_414 (c99ds-ident_cont ctx env sp_409)))
                            (parse-ctx-suppress-err?-set! ctx serr_413)
                            (if pred_414
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_409))))))
                    (if sp_411
                        (let ((sv_412 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_410 sv_412))
                              sp_411))
                        #f)))
              #f))
      (let ((sp_415 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
          (if sp_415
              (let ((sv_416 (parse-ctx-res-val ctx)))
                (let ((sp_417 (let ((serr_419 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_420 (c99ds-ident_cont ctx env sp_415)))
                            (parse-ctx-suppress-err?-set! ctx serr_419)
                            (if pred_420
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_415))))))
                    (if sp_417
                        (let ((sv_418 (parse-ctx-res-val ctx)))
                          (let ((sp_421 (let ((serr_423 (parse-ctx-suppress-err? ctx)))
                                    (parse-ctx-suppress-err?-set! ctx #t)
                                    (let ((pred_424 (let ((sp_425 (c99ds-ws ctx env sp_417)))
                                            (if sp_425
                                                (let ((sv_426 (parse-ctx-res-val ctx)))
                                                  (let ((sp_427 (peg-ds:lit1 ctx sp_425 #\( "(" "'('")))
                                                      (if sp_427
                                                          (let ((sv_428 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_426 sv_428))
                                                                sp_427))
                                                          #f)))
                                                #f))))
                                      (parse-ctx-suppress-err?-set! ctx serr_423)
                                      (if pred_424
                                          #f
                                          (begin (parse-ctx-res-val-set! ctx #t) sp_417))))))
                              (if sp_421
                                  (let ((sv_422 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_416 sv_418 sv_422))
                                        sp_421))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_429
          (c99ds-decorate-rule 'type_qualifier ctx env pos rdec_429 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: function_specifier [bare]
(define (c99ds-function_specifier ctx env pos)
  (let ((rdec_436 (let ((sp_430 (or
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'"))))
      (if sp_430
          (let ((sv_431 (parse-ctx-res-val ctx)))
            (let ((sp_432 (let ((serr_434 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_435 (c99ds-ident_cont ctx env sp_430)))
                        (parse-ctx-suppress-err?-set! ctx serr_434)
                        (if pred_435
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_430))))))
                (if sp_432
                    (let ((sv_433 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_431 sv_433))
                          sp_432))
                    #f)))
          #f))))
      (if rdec_436
          (c99ds-decorate-rule 'function_specifier ctx env pos rdec_436 (parse-ctx-res-val ctx))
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
      (let ((rdec_467 (or
      (let ((sp_437 (c99ds-struct_or_union ctx env pos)))
          (if sp_437
              (let ((sv_438 (parse-ctx-res-val ctx)))
                (let ((sp_439 (c99ds-ws ctx env sp_437)))
                    (if sp_439
                        (let ((sv_440 (parse-ctx-res-val ctx)))
                          (let ((sp_441 (let ((opt_443 (c99ds-identifier ctx env sp_439)))
                                    (if opt_443
                                        opt_443
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_439)))))
                              (if sp_441
                                  (let ((sv_442 (parse-ctx-res-val ctx)))
                                    (let ((sp_444 (c99ds-ws ctx env sp_441)))
                                        (if sp_444
                                            (let ((sv_445 (parse-ctx-res-val ctx)))
                                              (let ((sp_446 (peg-ds:lit1 ctx sp_444 #\{ "{" "'{'")))
                                                  (if sp_446
                                                      (let ((sv_447 (parse-ctx-res-val ctx)))
                                                        (let ((sp_448 (c99ds-ws ctx env sp_446)))
                                                            (if sp_448
                                                                (let ((sv_449 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_450 (let ((opt_452 (c99ds-struct_declaration_list ctx env sp_448)))
                                                                            (if opt_452
                                                                                opt_452
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_448)))))
                                                                      (if sp_450
                                                                          (let ((sv_451 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_453 (c99ds-ws ctx env sp_450)))
                                                                                (if sp_453
                                                                                    (let ((sv_454 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_455 (peg-ds:lit1 ctx sp_453 #\} "}" "'}'")))
                                                                                          (if sp_455
                                                                                              (let ((sv_456 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_457 (c99ds-ws ctx env sp_455)))
                                                                                                    (if sp_457
                                                                                                        (let ((sv_458 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_438 sv_440 sv_442 sv_445 sv_447 sv_449 sv_451 sv_454 sv_456 sv_458))
                                                                                                              sp_457))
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
      (let ((sp_459 (c99ds-struct_or_union ctx env pos)))
          (if sp_459
              (let ((sv_460 (parse-ctx-res-val ctx)))
                (let ((sp_461 (c99ds-ws ctx env sp_459)))
                    (if sp_461
                        (let ((sv_462 (parse-ctx-res-val ctx)))
                          (let ((sp_463 (c99ds-identifier ctx env sp_461)))
                              (if sp_463
                                  (let ((sv_464 (parse-ctx-res-val ctx)))
                                    (let ((sp_465 (c99ds-ws ctx env sp_463)))
                                        (if sp_465
                                            (let ((sv_466 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_460 sv_462 sv_464 sv_466))
                                                  sp_465))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_467
          (c99ds-decorate-rule 'struct_or_union_specifier ctx env pos rdec_467 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_or_union [bare]
(define (c99ds-struct_or_union ctx env pos)
  (let ((rdec_474 (let ((sp_468 (or
            (peg-ds:lit ctx pos "struct" 6 #\s "'struct'")
            (peg-ds:lit ctx pos "union" 5 #\u "'union'"))))
      (if sp_468
          (let ((sv_469 (parse-ctx-res-val ctx)))
            (let ((sp_470 (let ((serr_472 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_473 (c99ds-ident_cont ctx env sp_468)))
                        (parse-ctx-suppress-err?-set! ctx serr_472)
                        (if pred_473
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_468))))))
                (if sp_470
                    (let ((sv_471 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_469 sv_471))
                          sp_470))
                    #f)))
          #f))))
      (if rdec_474
          (c99ds-decorate-rule 'struct_or_union ctx env pos rdec_474 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: struct_declaration_list [memo]
(define (c99ds-struct_declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration_list pos
    (lambda ()
      (let ((rp1_479 (c99ds-struct_declaration ctx env pos)))
      (if rp1_479
          (let ((rv1_480 (parse-ctx-res-val ctx)))
            (if (<= rp1_479 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_480)) rp1_479)
                (let rloop_475 ((rcur_476 rp1_479) (racc_477 (list rv1_480)))
                  (let ((rnext_478 (c99ds-struct_declaration ctx env rcur_476)))
                    (if (and rnext_478 (> rnext_478 rcur_476))
                        (rloop_475 rnext_478 (cons (parse-ctx-res-val ctx) racc_477))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_477)) rcur_476))))))
          #f)))))

;;; Rule: struct_declaration [memo]
(define (c99ds-struct_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration pos
    (lambda ()
      (let ((rdec_490 (let ((sp_481 (c99ds-specifier_qualifier_list ctx env pos)))
      (if sp_481
          (let ((sv_482 (parse-ctx-res-val ctx)))
            (let ((sp_483 (let ((opt_485 (c99ds-struct_declarator_list ctx env sp_481)))
                      (if opt_485
                          opt_485
                          (begin (parse-ctx-res-val-set! ctx #f) sp_481)))))
                (if sp_483
                    (let ((sv_484 (parse-ctx-res-val ctx)))
                      (let ((sp_486 (peg-ds:lit1 ctx sp_483 #\; ";" "';'")))
                          (if sp_486
                              (let ((sv_487 (parse-ctx-res-val ctx)))
                                (let ((sp_488 (c99ds-ws ctx env sp_486)))
                                    (if sp_488
                                        (let ((sv_489 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_482 sv_484 sv_487 sv_489))
                                              sp_488))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_490
          (c99ds-decorate-rule 'struct_declaration ctx env pos rdec_490 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: specifier_qualifier_list [memo]
(define (c99ds-specifier_qualifier_list ctx env pos)
  (peg-ds:rule-memo ctx 'specifier_qualifier_list pos
    (lambda ()
      (let ((rdec_555 (or
      (let ((sp_491 (let rloop_493 ((rcur_494 pos) (racc_495 '()))
                (let ((rnext_496 (or
                      (let ((sp_497 (c99ds-type_qualifier ctx env rcur_494)))
                          (if sp_497
                              (let ((sv_498 (parse-ctx-res-val ctx)))
                                (let ((sp_499 (c99ds-ws ctx env sp_497)))
                                    (if sp_499
                                        (let ((sv_500 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_498 sv_500))
                                              sp_499))
                                        #f)))
                              #f))
                      (c99ds-gnu_attribute ctx env rcur_494))))
                  (if (and rnext_496 (> rnext_496 rcur_494))
                      (rloop_493 rnext_496 (cons (parse-ctx-res-val ctx) racc_495))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_495)) rcur_494))))))
          (if sp_491
              (let ((sv_492 (parse-ctx-res-val ctx)))
                (let ((sp_501 (or
                          (let ((sp_503 (c99ds-builtin_type_specifier ctx env sp_491)))
                              (if sp_503
                                  (let ((sv_504 (parse-ctx-res-val ctx)))
                                    (let ((sp_505 (let rloop_507 ((rcur_508 sp_503) (racc_509 '()))
                                              (let ((rnext_510 (let ((sp_511 (c99ds-ws ctx env rcur_508)))
                                                    (if sp_511
                                                        (let ((sv_512 (parse-ctx-res-val ctx)))
                                                          (let ((sp_513 (or
                                                                    (c99ds-type_qualifier ctx env sp_511)
                                                                    (c99ds-builtin_type_specifier ctx env sp_511)
                                                                    (c99ds-gnu_attribute ctx env sp_511))))
                                                              (if sp_513
                                                                  (let ((sv_514 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_512 sv_514))
                                                                        sp_513))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_510 (> rnext_510 rcur_508))
                                                    (rloop_507 rnext_510 (cons (parse-ctx-res-val ctx) racc_509))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_509)) rcur_508))))))
                                        (if sp_505
                                            (let ((sv_506 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_504 sv_506))
                                                  sp_505))
                                            #f)))
                                  #f))
                          (let ((sp_515 (or
                                    (c99ds-aggregate_or_enum_specifier ctx env sp_491)
                                    (c99ds-typeof_specifier ctx env sp_491)
                                    (c99ds-atomic_type_specifier ctx env sp_491))))
                              (if sp_515
                                  (let ((sv_516 (parse-ctx-res-val ctx)))
                                    (let ((sp_517 (let rloop_519 ((rcur_520 sp_515) (racc_521 '()))
                                              (let ((rnext_522 (let ((sp_523 (c99ds-ws ctx env rcur_520)))
                                                    (if sp_523
                                                        (let ((sv_524 (parse-ctx-res-val ctx)))
                                                          (let ((sp_525 (or
                                                                    (c99ds-type_qualifier ctx env sp_523)
                                                                    (c99ds-gnu_attribute ctx env sp_523))))
                                                              (if sp_525
                                                                  (let ((sv_526 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_524 sv_526))
                                                                        sp_525))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_522 (> rnext_522 rcur_520))
                                                    (rloop_519 rnext_522 (cons (parse-ctx-res-val ctx) racc_521))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_521)) rcur_520))))))
                                        (if sp_517
                                            (let ((sv_518 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_516 sv_518))
                                                  sp_517))
                                            #f)))
                                  #f))
                          (let ((sp_527 (c99ds-typedef_name ctx env sp_491)))
                              (if sp_527
                                  (let ((sv_528 (parse-ctx-res-val ctx)))
                                    (let ((sp_529 (let rloop_531 ((rcur_532 sp_527) (racc_533 '()))
                                              (let ((rnext_534 (let ((sp_535 (c99ds-ws ctx env rcur_532)))
                                                    (if sp_535
                                                        (let ((sv_536 (parse-ctx-res-val ctx)))
                                                          (let ((sp_537 (or
                                                                    (c99ds-type_qualifier ctx env sp_535)
                                                                    (c99ds-gnu_attribute ctx env sp_535))))
                                                              (if sp_537
                                                                  (let ((sv_538 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_536 sv_538))
                                                                        sp_537))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_534 (> rnext_534 rcur_532))
                                                    (rloop_531 rnext_534 (cons (parse-ctx-res-val ctx) racc_533))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_533)) rcur_532))))))
                                        (if sp_529
                                            (let ((sv_530 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_528 sv_530))
                                                  sp_529))
                                            #f)))
                                  #f)))))
                    (if sp_501
                        (let ((sv_502 (parse-ctx-res-val ctx)))
                          (let ((sp_539 (c99ds-ws ctx env sp_501)))
                              (if sp_539
                                  (let ((sv_540 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_492 sv_502 sv_540))
                                        sp_539))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_541 (or
                (c99ds-type_qualifier ctx env pos)
                (c99ds-gnu_attribute ctx env pos))))
          (if sp_541
              (let ((sv_542 (parse-ctx-res-val ctx)))
                (let ((sp_543 (let rloop_545 ((rcur_546 sp_541) (racc_547 '()))
                          (let ((rnext_548 (let ((sp_549 (c99ds-ws ctx env rcur_546)))
                                (if sp_549
                                    (let ((sv_550 (parse-ctx-res-val ctx)))
                                      (let ((sp_551 (or
                                                (c99ds-type_qualifier ctx env sp_549)
                                                (c99ds-gnu_attribute ctx env sp_549))))
                                          (if sp_551
                                              (let ((sv_552 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_550 sv_552))
                                                    sp_551))
                                              #f)))
                                    #f))))
                            (if (and rnext_548 (> rnext_548 rcur_546))
                                (rloop_545 rnext_548 (cons (parse-ctx-res-val ctx) racc_547))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_547)) rcur_546))))))
                    (if sp_543
                        (let ((sv_544 (parse-ctx-res-val ctx)))
                          (let ((sp_553 (c99ds-ws ctx env sp_543)))
                              (if sp_553
                                  (let ((sv_554 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_542 sv_544 sv_554))
                                        sp_553))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_555
          (c99ds-decorate-rule 'specifier_qualifier_list ctx env pos rdec_555 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator_list [memo]
(define (c99ds-struct_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator_list pos
    (lambda ()
      (let ((rdec_572 (let ((sp_556 (let ((np_558 (c99ds-struct_declarator ctx env pos)))
            (if np_558
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_558)
                #f))))
      (if sp_556
          (let ((sv_557 (parse-ctx-res-val ctx)))
            (let ((sp_559 (let ((np_561 (let rloop_562 ((rcur_563 sp_556) (racc_564 '()))
                            (let ((rnext_565 (let ((sp_566 (peg-ds:lit1 ctx rcur_563 #\, "," "','")))
                                  (if sp_566
                                      (let ((sv_567 (parse-ctx-res-val ctx)))
                                        (let ((sp_568 (c99ds-ws ctx env sp_566)))
                                            (if sp_568
                                                (let ((sv_569 (parse-ctx-res-val ctx)))
                                                  (let ((sp_570 (c99ds-struct_declarator ctx env sp_568)))
                                                      (if sp_570
                                                          (let ((sv_571 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_567 sv_569 sv_571))
                                                                sp_570))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_565 (> rnext_565 rcur_563))
                                  (rloop_562 rnext_565 (cons (parse-ctx-res-val ctx) racc_564))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_564)) rcur_563))))))
                      (if np_561
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_561)
                          #f))))
                (if sp_559
                    (let ((sv_560 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_557 sv_560))
                          sp_559))
                    #f)))
          #f))))
      (if rdec_572
          (c99ds-decorate-rule 'struct_declarator_list ctx env pos rdec_572 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator [memo]
(define (c99ds-struct_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator pos
    (lambda ()
      (let ((rdec_596 (or
      (let ((sp_573 (let ((opt_575 (c99ds-declarator ctx env pos)))
                (if opt_575
                    opt_575
                    (begin (parse-ctx-res-val-set! ctx #f) pos)))))
          (if sp_573
              (let ((sv_574 (parse-ctx-res-val ctx)))
                (let ((sp_576 (peg-ds:lit1 ctx sp_573 #\: ":" "':'")))
                    (if sp_576
                        (let ((sv_577 (parse-ctx-res-val ctx)))
                          (let ((sp_578 (c99ds-ws ctx env sp_576)))
                              (if sp_578
                                  (let ((sv_579 (parse-ctx-res-val ctx)))
                                    (let ((sp_580 (c99ds-constant_expr ctx env sp_578)))
                                        (if sp_580
                                            (let ((sv_581 (parse-ctx-res-val ctx)))
                                              (let ((sp_582 (let rloop_584 ((rcur_585 sp_580) (racc_586 '()))
                                                        (let ((rnext_587 (c99ds-gnu_attribute ctx env rcur_585)))
                                                          (if (and rnext_587 (> rnext_587 rcur_585))
                                                              (rloop_584 rnext_587 (cons (parse-ctx-res-val ctx) racc_586))
                                                              (begin (parse-ctx-res-val-set! ctx (reverse racc_586)) rcur_585))))))
                                                  (if sp_582
                                                      (let ((sv_583 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_574 sv_577 sv_579 sv_581 sv_583))
                                                            sp_582))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_588 (c99ds-declarator ctx env pos)))
          (if sp_588
              (let ((sv_589 (parse-ctx-res-val ctx)))
                (let ((sp_590 (let rloop_592 ((rcur_593 sp_588) (racc_594 '()))
                          (let ((rnext_595 (c99ds-gnu_attribute ctx env rcur_593)))
                            (if (and rnext_595 (> rnext_595 rcur_593))
                                (rloop_592 rnext_595 (cons (parse-ctx-res-val ctx) racc_594))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_594)) rcur_593))))))
                    (if sp_590
                        (let ((sv_591 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_589 sv_591))
                              sp_590))
                        #f)))
              #f)))))
      (if rdec_596
          (c99ds-decorate-rule 'struct_declarator ctx env pos rdec_596 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enum_specifier [memo]
(define (c99ds-enum_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'enum_specifier pos
    (lambda ()
      (let ((rdec_639 (or
      (let ((sp_597 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_597
              (let ((sv_598 (parse-ctx-res-val ctx)))
                (let ((sp_599 (let ((serr_601 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_602 (c99ds-ident_cont ctx env sp_597)))
                            (parse-ctx-suppress-err?-set! ctx serr_601)
                            (if pred_602
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_597))))))
                    (if sp_599
                        (let ((sv_600 (parse-ctx-res-val ctx)))
                          (let ((sp_603 (c99ds-ws ctx env sp_599)))
                              (if sp_603
                                  (let ((sv_604 (parse-ctx-res-val ctx)))
                                    (let ((sp_605 (let ((opt_607 (c99ds-identifier ctx env sp_603)))
                                              (if opt_607
                                                  opt_607
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_603)))))
                                        (if sp_605
                                            (let ((sv_606 (parse-ctx-res-val ctx)))
                                              (let ((sp_608 (c99ds-ws ctx env sp_605)))
                                                  (if sp_608
                                                      (let ((sv_609 (parse-ctx-res-val ctx)))
                                                        (let ((sp_610 (peg-ds:lit1 ctx sp_608 #\{ "{" "'{'")))
                                                            (if sp_610
                                                                (let ((sv_611 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_612 (c99ds-ws ctx env sp_610)))
                                                                      (if sp_612
                                                                          (let ((sv_613 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_614 (c99ds-enumerator_list ctx env sp_612)))
                                                                                (if sp_614
                                                                                    (let ((sv_615 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_616 (let ((opt_618 (let ((sp_619 (peg-ds:lit1 ctx sp_614 #\, "," "','")))
                                                                                                      (if sp_619
                                                                                                          (let ((sv_620 (parse-ctx-res-val ctx)))
                                                                                                            (let ((sp_621 (c99ds-ws ctx env sp_619)))
                                                                                                                (if sp_621
                                                                                                                    (let ((sv_622 (parse-ctx-res-val ctx)))
                                                                                                                      (begin
                                                                                                                          (parse-ctx-res-val-set! ctx (list sv_620 sv_622))
                                                                                                                          sp_621))
                                                                                                                    #f)))
                                                                                                          #f))))
                                                                                                (if opt_618
                                                                                                    opt_618
                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_614)))))
                                                                                          (if sp_616
                                                                                              (let ((sv_617 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_623 (peg-ds:lit1 ctx sp_616 #\} "}" "'}'")))
                                                                                                    (if sp_623
                                                                                                        (let ((sv_624 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_625 (c99ds-ws ctx env sp_623)))
                                                                                                              (if sp_625
                                                                                                                  (let ((sv_626 (parse-ctx-res-val ctx)))
                                                                                                                    (begin
                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_598 sv_600 sv_604 sv_606 sv_609 sv_611 sv_613 sv_615 sv_617 sv_624 sv_626))
                                                                                                                        sp_625))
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
      (let ((sp_627 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_627
              (let ((sv_628 (parse-ctx-res-val ctx)))
                (let ((sp_629 (let ((serr_631 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_632 (c99ds-ident_cont ctx env sp_627)))
                            (parse-ctx-suppress-err?-set! ctx serr_631)
                            (if pred_632
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_627))))))
                    (if sp_629
                        (let ((sv_630 (parse-ctx-res-val ctx)))
                          (let ((sp_633 (c99ds-ws ctx env sp_629)))
                              (if sp_633
                                  (let ((sv_634 (parse-ctx-res-val ctx)))
                                    (let ((sp_635 (c99ds-identifier ctx env sp_633)))
                                        (if sp_635
                                            (let ((sv_636 (parse-ctx-res-val ctx)))
                                              (let ((sp_637 (c99ds-ws ctx env sp_635)))
                                                  (if sp_637
                                                      (let ((sv_638 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_628 sv_630 sv_634 sv_636 sv_638))
                                                            sp_637))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_639
          (c99ds-decorate-rule 'enum_specifier ctx env pos rdec_639 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator_list [memo]
(define (c99ds-enumerator_list ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator_list pos
    (lambda ()
      (let ((rdec_660 (let ((sp_640 (let ((np_642 (c99ds-enumerator ctx env pos)))
            (if np_642
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_642)
                #f))))
      (if sp_640
          (let ((sv_641 (parse-ctx-res-val ctx)))
            (let ((sp_643 (let ((np_645 (let rloop_646 ((rcur_647 sp_640) (racc_648 '()))
                            (let ((rnext_649 (let ((sp_650 (peg-ds:lit1 ctx rcur_647 #\, "," "','")))
                                  (if sp_650
                                      (let ((sv_651 (parse-ctx-res-val ctx)))
                                        (let ((sp_652 (c99ds-ws ctx env sp_650)))
                                            (if sp_652
                                                (let ((sv_653 (parse-ctx-res-val ctx)))
                                                  (let ((sp_654 (let ((serr_656 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_657 (peg-ds:lit1 ctx sp_652 #\} "}" "'}'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_656)
                                                              (if pred_657
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_652))))))
                                                      (if sp_654
                                                          (let ((sv_655 (parse-ctx-res-val ctx)))
                                                            (let ((sp_658 (c99ds-enumerator ctx env sp_654)))
                                                                (if sp_658
                                                                    (let ((sv_659 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_651 sv_653 sv_655 sv_659))
                                                                          sp_658))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_649 (> rnext_649 rcur_647))
                                  (rloop_646 rnext_649 (cons (parse-ctx-res-val ctx) racc_648))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_648)) rcur_647))))))
                      (if np_645
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_645)
                          #f))))
                (if sp_643
                    (let ((sv_644 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_641 sv_644))
                          sp_643))
                    #f)))
          #f))))
      (if rdec_660
          (c99ds-decorate-rule 'enumerator_list ctx env pos rdec_660 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator [memo]
(define (c99ds-enumerator ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator pos
    (lambda ()
      (let ((rdec_672 (let ((sp_661 (c99ds-enumeration_constant ctx env pos)))
      (if sp_661
          (let ((sv_662 (parse-ctx-res-val ctx)))
            (let ((sp_663 (let ((opt_665 (let ((sp_666 (peg-ds:lit1 ctx sp_661 #\= "=" "'='")))
                            (if sp_666
                                (let ((sv_667 (parse-ctx-res-val ctx)))
                                  (let ((sp_668 (c99ds-ws ctx env sp_666)))
                                      (if sp_668
                                          (let ((sv_669 (parse-ctx-res-val ctx)))
                                            (let ((sp_670 (c99ds-constant_expr ctx env sp_668)))
                                                (if sp_670
                                                    (let ((sv_671 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_667 sv_669 sv_671))
                                                          sp_670))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_665
                          opt_665
                          (begin (parse-ctx-res-val-set! ctx #f) sp_661)))))
                (if sp_663
                    (let ((sv_664 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_662 sv_664))
                          sp_663))
                    #f)))
          #f))))
      (if rdec_672
          (c99ds-decorate-rule 'enumerator ctx env pos rdec_672 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumeration_constant [bare]
(define (c99ds-enumeration_constant ctx env pos)
  (let ((sp_673 (c99ds-identifier ctx env pos)))
      (if sp_673
          (let ((sv_674 (parse-ctx-res-val ctx)))
            (let ((sp_675 (c99ds-ws ctx env sp_673)))
                (if sp_675
                    (let ((sv_676 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_674 sv_676))
                          sp_675))
                    #f)))
          #f)))

;;; Rule: typedef_name [bare]
(define (c99ds-typedef_name ctx env pos)
  (let ((rdec_677 (c99ds-identifier ctx env pos)))
      (if rdec_677
          (c99ds-decorate-rule 'typedef_name ctx env pos rdec_677 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: declarator [memo]
(define (c99ds-declarator ctx env pos)
  (peg-ds:rule-memo ctx 'declarator pos
    (lambda ()
      (let ((rdec_683 (let ((sp_678 (let ((opt_680 (c99ds-pointer ctx env pos)))
            (if opt_680
                opt_680
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_678
          (let ((sv_679 (parse-ctx-res-val ctx)))
            (let ((sp_681 (c99ds-direct_declarator ctx env sp_678)))
                (if sp_681
                    (let ((sv_682 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_679 sv_682))
                          sp_681))
                    #f)))
          #f))))
      (if rdec_683
          (c99ds-decorate-rule 'declarator ctx env pos rdec_683 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: direct_declarator [lr]
(define (c99ds-direct_declarator ctx env pos)
  (peg-ds:rule-lr ctx 'direct_declarator pos
    (lambda ()
      (let ((rdec_801 (or
      (let ((sp_684 (c99ds-direct_declarator ctx env pos)))
          (if sp_684
              (let ((sv_685 (parse-ctx-res-val ctx)))
                (let ((sp_686 (peg-ds:lit1 ctx sp_684 #\[ "[" "'['")))
                    (if sp_686
                        (let ((sv_687 (parse-ctx-res-val ctx)))
                          (let ((sp_688 (c99ds-ws ctx env sp_686)))
                              (if sp_688
                                  (let ((sv_689 (parse-ctx-res-val ctx)))
                                    (let ((sp_690 (peg-ds:lit ctx sp_688 "static" 6 #\s "'static'")))
                                        (if sp_690
                                            (let ((sv_691 (parse-ctx-res-val ctx)))
                                              (let ((sp_692 (let ((serr_694 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_695 (c99ds-ident_cont ctx env sp_690)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_694)
                                                          (if pred_695
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_690))))))
                                                  (if sp_692
                                                      (let ((sv_693 (parse-ctx-res-val ctx)))
                                                        (let ((sp_696 (c99ds-ws ctx env sp_692)))
                                                            (if sp_696
                                                                (let ((sv_697 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_698 (let ((opt_700 (c99ds-type_qualifier_list ctx env sp_696)))
                                                                            (if opt_700
                                                                                opt_700
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_696)))))
                                                                      (if sp_698
                                                                          (let ((sv_699 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_701 (c99ds-assignment_expr ctx env sp_698)))
                                                                                (if sp_701
                                                                                    (let ((sv_702 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_703 (peg-ds:lit1 ctx sp_701 #\] "]" "']'")))
                                                                                          (if sp_703
                                                                                              (let ((sv_704 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_705 (c99ds-ws ctx env sp_703)))
                                                                                                    (if sp_705
                                                                                                        (let ((sv_706 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_685 sv_687 sv_689 sv_691 sv_693 sv_697 sv_699 sv_702 sv_704 sv_706))
                                                                                                              sp_705))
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
      (let ((sp_707 (c99ds-direct_declarator ctx env pos)))
          (if sp_707
              (let ((sv_708 (parse-ctx-res-val ctx)))
                (let ((sp_709 (peg-ds:lit1 ctx sp_707 #\[ "[" "'['")))
                    (if sp_709
                        (let ((sv_710 (parse-ctx-res-val ctx)))
                          (let ((sp_711 (c99ds-ws ctx env sp_709)))
                              (if sp_711
                                  (let ((sv_712 (parse-ctx-res-val ctx)))
                                    (let ((sp_713 (c99ds-type_qualifier_list ctx env sp_711)))
                                        (if sp_713
                                            (let ((sv_714 (parse-ctx-res-val ctx)))
                                              (let ((sp_715 (peg-ds:lit ctx sp_713 "static" 6 #\s "'static'")))
                                                  (if sp_715
                                                      (let ((sv_716 (parse-ctx-res-val ctx)))
                                                        (let ((sp_717 (let ((serr_719 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_720 (c99ds-ident_cont ctx env sp_715)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_719)
                                                                    (if pred_720
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_715))))))
                                                            (if sp_717
                                                                (let ((sv_718 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_721 (c99ds-ws ctx env sp_717)))
                                                                      (if sp_721
                                                                          (let ((sv_722 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_723 (c99ds-assignment_expr ctx env sp_721)))
                                                                                (if sp_723
                                                                                    (let ((sv_724 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_725 (peg-ds:lit1 ctx sp_723 #\] "]" "']'")))
                                                                                          (if sp_725
                                                                                              (let ((sv_726 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_727 (c99ds-ws ctx env sp_725)))
                                                                                                    (if sp_727
                                                                                                        (let ((sv_728 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_708 sv_710 sv_712 sv_714 sv_716 sv_718 sv_722 sv_724 sv_726 sv_728))
                                                                                                              sp_727))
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
      (let ((sp_729 (c99ds-direct_declarator ctx env pos)))
          (if sp_729
              (let ((sv_730 (parse-ctx-res-val ctx)))
                (let ((sp_731 (peg-ds:lit1 ctx sp_729 #\[ "[" "'['")))
                    (if sp_731
                        (let ((sv_732 (parse-ctx-res-val ctx)))
                          (let ((sp_733 (c99ds-ws ctx env sp_731)))
                              (if sp_733
                                  (let ((sv_734 (parse-ctx-res-val ctx)))
                                    (let ((sp_735 (let ((opt_737 (c99ds-type_qualifier_list ctx env sp_733)))
                                              (if opt_737
                                                  opt_737
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_733)))))
                                        (if sp_735
                                            (let ((sv_736 (parse-ctx-res-val ctx)))
                                              (let ((sp_738 (peg-ds:lit1 ctx sp_735 #\* "*" "'*'")))
                                                  (if sp_738
                                                      (let ((sv_739 (parse-ctx-res-val ctx)))
                                                        (let ((sp_740 (c99ds-ws ctx env sp_738)))
                                                            (if sp_740
                                                                (let ((sv_741 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_742 (peg-ds:lit1 ctx sp_740 #\] "]" "']'")))
                                                                      (if sp_742
                                                                          (let ((sv_743 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_744 (c99ds-ws ctx env sp_742)))
                                                                                (if sp_744
                                                                                    (let ((sv_745 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_730 sv_732 sv_734 sv_736 sv_739 sv_741 sv_743 sv_745))
                                                                                          sp_744))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_746 (c99ds-direct_declarator ctx env pos)))
          (if sp_746
              (let ((sv_747 (parse-ctx-res-val ctx)))
                (let ((sp_748 (peg-ds:lit1 ctx sp_746 #\[ "[" "'['")))
                    (if sp_748
                        (let ((sv_749 (parse-ctx-res-val ctx)))
                          (let ((sp_750 (c99ds-ws ctx env sp_748)))
                              (if sp_750
                                  (let ((sv_751 (parse-ctx-res-val ctx)))
                                    (let ((sp_752 (let ((opt_754 (c99ds-type_qualifier_list ctx env sp_750)))
                                              (if opt_754
                                                  opt_754
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_750)))))
                                        (if sp_752
                                            (let ((sv_753 (parse-ctx-res-val ctx)))
                                              (let ((sp_755 (let ((opt_757 (c99ds-assignment_expr ctx env sp_752)))
                                                        (if opt_757
                                                            opt_757
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_752)))))
                                                  (if sp_755
                                                      (let ((sv_756 (parse-ctx-res-val ctx)))
                                                        (let ((sp_758 (peg-ds:lit1 ctx sp_755 #\] "]" "']'")))
                                                            (if sp_758
                                                                (let ((sv_759 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_760 (c99ds-ws ctx env sp_758)))
                                                                      (if sp_760
                                                                          (let ((sv_761 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_747 sv_749 sv_751 sv_753 sv_756 sv_759 sv_761))
                                                                                sp_760))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_762 (c99ds-direct_declarator ctx env pos)))
          (if sp_762
              (let ((sv_763 (parse-ctx-res-val ctx)))
                (let ((sp_764 (peg-ds:lit1 ctx sp_762 #\( "(" "'('")))
                    (if sp_764
                        (let ((sv_765 (parse-ctx-res-val ctx)))
                          (let ((sp_766 (c99ds-ws ctx env sp_764)))
                              (if sp_766
                                  (let ((sv_767 (parse-ctx-res-val ctx)))
                                    (let ((sp_768 (c99ds-parameter_type_list ctx env sp_766)))
                                        (if sp_768
                                            (let ((sv_769 (parse-ctx-res-val ctx)))
                                              (let ((sp_770 (peg-ds:lit1 ctx sp_768 #\) ")" "')'")))
                                                  (if sp_770
                                                      (let ((sv_771 (parse-ctx-res-val ctx)))
                                                        (let ((sp_772 (c99ds-ws ctx env sp_770)))
                                                            (if sp_772
                                                                (let ((sv_773 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_763 sv_765 sv_767 sv_769 sv_771 sv_773))
                                                                      sp_772))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_774 (c99ds-direct_declarator ctx env pos)))
          (if sp_774
              (let ((sv_775 (parse-ctx-res-val ctx)))
                (let ((sp_776 (peg-ds:lit1 ctx sp_774 #\( "(" "'('")))
                    (if sp_776
                        (let ((sv_777 (parse-ctx-res-val ctx)))
                          (let ((sp_778 (c99ds-ws ctx env sp_776)))
                              (if sp_778
                                  (let ((sv_779 (parse-ctx-res-val ctx)))
                                    (let ((sp_780 (let ((opt_782 (c99ds-identifier_list ctx env sp_778)))
                                              (if opt_782
                                                  opt_782
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_778)))))
                                        (if sp_780
                                            (let ((sv_781 (parse-ctx-res-val ctx)))
                                              (let ((sp_783 (peg-ds:lit1 ctx sp_780 #\) ")" "')'")))
                                                  (if sp_783
                                                      (let ((sv_784 (parse-ctx-res-val ctx)))
                                                        (let ((sp_785 (c99ds-ws ctx env sp_783)))
                                                            (if sp_785
                                                                (let ((sv_786 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_775 sv_777 sv_779 sv_781 sv_784 sv_786))
                                                                      sp_785))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_787 (c99ds-identifier ctx env pos)))
          (if sp_787
              (let ((sv_788 (parse-ctx-res-val ctx)))
                (let ((sp_789 (c99ds-ws ctx env sp_787)))
                    (if sp_789
                        (let ((sv_790 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_788 sv_790))
                              sp_789))
                        #f)))
              #f))
      (let ((sp_791 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_791
              (let ((sv_792 (parse-ctx-res-val ctx)))
                (let ((sp_793 (c99ds-ws ctx env sp_791)))
                    (if sp_793
                        (let ((sv_794 (parse-ctx-res-val ctx)))
                          (let ((sp_795 (c99ds-declarator ctx env sp_793)))
                              (if sp_795
                                  (let ((sv_796 (parse-ctx-res-val ctx)))
                                    (let ((sp_797 (peg-ds:lit1 ctx sp_795 #\) ")" "')'")))
                                        (if sp_797
                                            (let ((sv_798 (parse-ctx-res-val ctx)))
                                              (let ((sp_799 (c99ds-ws ctx env sp_797)))
                                                  (if sp_799
                                                      (let ((sv_800 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_792 sv_794 sv_796 sv_798 sv_800))
                                                            sp_799))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_801
          (c99ds-decorate-rule 'direct_declarator ctx env pos rdec_801 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: pointer [memo]
(define (c99ds-pointer ctx env pos)
  (peg-ds:rule-memo ctx 'pointer pos
    (lambda ()
      (let ((rdec_822 (let ((rp1_806 (let ((sp_808 (peg-ds:lit1 ctx pos #\* "*" "'*'")))
            (if sp_808
                (let ((sv_809 (parse-ctx-res-val ctx)))
                  (let ((sp_810 (c99ds-ws ctx env sp_808)))
                      (if sp_810
                          (let ((sv_811 (parse-ctx-res-val ctx)))
                            (let ((sp_812 (let ((opt_814 (c99ds-type_qualifier_list ctx env sp_810)))
                                      (if opt_814
                                          opt_814
                                          (begin (parse-ctx-res-val-set! ctx #f) sp_810)))))
                                (if sp_812
                                    (let ((sv_813 (parse-ctx-res-val ctx)))
                                      (begin
                                          (parse-ctx-res-val-set! ctx (list sv_809 sv_811 sv_813))
                                          sp_812))
                                    #f)))
                          #f)))
                #f))))
      (if rp1_806
          (let ((rv1_807 (parse-ctx-res-val ctx)))
            (if (<= rp1_806 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_807)) rp1_806)
                (let rloop_802 ((rcur_803 rp1_806) (racc_804 (list rv1_807)))
                  (let ((rnext_805 (let ((sp_815 (peg-ds:lit1 ctx rcur_803 #\* "*" "'*'")))
                    (if sp_815
                        (let ((sv_816 (parse-ctx-res-val ctx)))
                          (let ((sp_817 (c99ds-ws ctx env sp_815)))
                              (if sp_817
                                  (let ((sv_818 (parse-ctx-res-val ctx)))
                                    (let ((sp_819 (let ((opt_821 (c99ds-type_qualifier_list ctx env sp_817)))
                                              (if opt_821
                                                  opt_821
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_817)))))
                                        (if sp_819
                                            (let ((sv_820 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_816 sv_818 sv_820))
                                                  sp_819))
                                            #f)))
                                  #f)))
                        #f))))
                    (if (and rnext_805 (> rnext_805 rcur_803))
                        (rloop_802 rnext_805 (cons (parse-ctx-res-val ctx) racc_804))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_804)) rcur_803))))))
          #f))))
      (if rdec_822
          (c99ds-decorate-rule 'pointer ctx env pos rdec_822 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: type_qualifier_list [bare]
(define (c99ds-type_qualifier_list ctx env pos)
  (let ((rp1_827 (let ((sp_829 (c99ds-type_qualifier ctx env pos)))
            (if sp_829
                (let ((sv_830 (parse-ctx-res-val ctx)))
                  (let ((sp_831 (c99ds-ws ctx env sp_829)))
                      (if sp_831
                          (let ((sv_832 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_830 sv_832))
                                sp_831))
                          #f)))
                #f))))
      (if rp1_827
          (let ((rv1_828 (parse-ctx-res-val ctx)))
            (if (<= rp1_827 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_828)) rp1_827)
                (let rloop_823 ((rcur_824 rp1_827) (racc_825 (list rv1_828)))
                  (let ((rnext_826 (let ((sp_833 (c99ds-type_qualifier ctx env rcur_824)))
                    (if sp_833
                        (let ((sv_834 (parse-ctx-res-val ctx)))
                          (let ((sp_835 (c99ds-ws ctx env sp_833)))
                              (if sp_835
                                  (let ((sv_836 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_834 sv_836))
                                        sp_835))
                                  #f)))
                        #f))))
                    (if (and rnext_826 (> rnext_826 rcur_824))
                        (rloop_823 rnext_826 (cons (parse-ctx-res-val ctx) racc_825))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_825)) rcur_824))))))
          #f)))

;;; Rule: parameter_type_list [memo]
(define (c99ds-parameter_type_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_type_list pos
    (lambda ()
      (let ((rdec_850 (let ((sp_837 (c99ds-parameter_list ctx env pos)))
      (if sp_837
          (let ((sv_838 (parse-ctx-res-val ctx)))
            (let ((sp_839 (let ((opt_841 (let ((sp_842 (peg-ds:lit1 ctx sp_837 #\, "," "','")))
                            (if sp_842
                                (let ((sv_843 (parse-ctx-res-val ctx)))
                                  (let ((sp_844 (c99ds-ws ctx env sp_842)))
                                      (if sp_844
                                          (let ((sv_845 (parse-ctx-res-val ctx)))
                                            (let ((sp_846 (peg-ds:lit ctx sp_844 "..." 3 #\. "'...'")))
                                                (if sp_846
                                                    (let ((sv_847 (parse-ctx-res-val ctx)))
                                                      (let ((sp_848 (c99ds-ws ctx env sp_846)))
                                                          (if sp_848
                                                              (let ((sv_849 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_843 sv_845 sv_847 sv_849))
                                                                    sp_848))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_841
                          opt_841
                          (begin (parse-ctx-res-val-set! ctx #f) sp_837)))))
                (if sp_839
                    (let ((sv_840 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_838 sv_840))
                          sp_839))
                    #f)))
          #f))))
      (if rdec_850
          (c99ds-decorate-rule 'parameter_type_list ctx env pos rdec_850 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_list [memo]
(define (c99ds-parameter_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_list pos
    (lambda ()
      (let ((rdec_871 (let ((sp_851 (let ((np_853 (c99ds-parameter_declaration ctx env pos)))
            (if np_853
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_853)
                #f))))
      (if sp_851
          (let ((sv_852 (parse-ctx-res-val ctx)))
            (let ((sp_854 (let ((np_856 (let rloop_857 ((rcur_858 sp_851) (racc_859 '()))
                            (let ((rnext_860 (let ((sp_861 (peg-ds:lit1 ctx rcur_858 #\, "," "','")))
                                  (if sp_861
                                      (let ((sv_862 (parse-ctx-res-val ctx)))
                                        (let ((sp_863 (c99ds-ws ctx env sp_861)))
                                            (if sp_863
                                                (let ((sv_864 (parse-ctx-res-val ctx)))
                                                  (let ((sp_865 (let ((serr_867 (parse-ctx-suppress-err? ctx)))
                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                            (let ((pred_868 (peg-ds:lit ctx sp_863 "..." 3 #\. "'...'")))
                                                              (parse-ctx-suppress-err?-set! ctx serr_867)
                                                              (if pred_868
                                                                  #f
                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_863))))))
                                                      (if sp_865
                                                          (let ((sv_866 (parse-ctx-res-val ctx)))
                                                            (let ((sp_869 (c99ds-parameter_declaration ctx env sp_865)))
                                                                (if sp_869
                                                                    (let ((sv_870 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_862 sv_864 sv_866 sv_870))
                                                                          sp_869))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_860 (> rnext_860 rcur_858))
                                  (rloop_857 rnext_860 (cons (parse-ctx-res-val ctx) racc_859))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_859)) rcur_858))))))
                      (if np_856
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_856)
                          #f))))
                (if sp_854
                    (let ((sv_855 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_852 sv_855))
                          sp_854))
                    #f)))
          #f))))
      (if rdec_871
          (c99ds-decorate-rule 'parameter_list ctx env pos rdec_871 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_declaration [memo]
(define (c99ds-parameter_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_declaration pos
    (lambda ()
      (let ((rdec_893 (let ((sp_872 (c99ds-declaration_specifiers ctx env pos)))
      (if sp_872
          (let ((sv_873 (parse-ctx-res-val ctx)))
            (let ((sp_874 (let ((opt_876 (or
                            (let ((sp_877 (c99ds-declarator ctx env sp_872)))
                                (if sp_877
                                    (let ((sv_878 (parse-ctx-res-val ctx)))
                                      (let ((sp_879 (let rloop_881 ((rcur_882 sp_877) (racc_883 '()))
                                                (let ((rnext_884 (c99ds-gnu_attribute ctx env rcur_882)))
                                                  (if (and rnext_884 (> rnext_884 rcur_882))
                                                      (rloop_881 rnext_884 (cons (parse-ctx-res-val ctx) racc_883))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_883)) rcur_882))))))
                                          (if sp_879
                                              (let ((sv_880 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_878 sv_880))
                                                    sp_879))
                                              #f)))
                                    #f))
                            (let ((sp_885 (c99ds-abstract_declarator ctx env sp_872)))
                                (if sp_885
                                    (let ((sv_886 (parse-ctx-res-val ctx)))
                                      (let ((sp_887 (let rloop_889 ((rcur_890 sp_885) (racc_891 '()))
                                                (let ((rnext_892 (c99ds-gnu_attribute ctx env rcur_890)))
                                                  (if (and rnext_892 (> rnext_892 rcur_890))
                                                      (rloop_889 rnext_892 (cons (parse-ctx-res-val ctx) racc_891))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_891)) rcur_890))))))
                                          (if sp_887
                                              (let ((sv_888 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_886 sv_888))
                                                    sp_887))
                                              #f)))
                                    #f)))))
                      (if opt_876
                          opt_876
                          (begin (parse-ctx-res-val-set! ctx #f) sp_872)))))
                (if sp_874
                    (let ((sv_875 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_873 sv_875))
                          sp_874))
                    #f)))
          #f))))
      (if rdec_893
          (c99ds-decorate-rule 'parameter_declaration ctx env pos rdec_893 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: identifier_list [bare]
(define (c99ds-identifier_list ctx env pos)
  (let ((sp_894 (let ((np_896 (c99ds-identifier ctx env pos)))
            (if np_896
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_896)
                #f))))
      (if sp_894
          (let ((sv_895 (parse-ctx-res-val ctx)))
            (let ((sp_897 (c99ds-ws ctx env sp_894)))
                (if sp_897
                    (let ((sv_898 (parse-ctx-res-val ctx)))
                      (let ((sp_899 (let ((np_901 (let rloop_902 ((rcur_903 sp_897) (racc_904 '()))
                                      (let ((rnext_905 (let ((sp_906 (peg-ds:lit1 ctx rcur_903 #\, "," "','")))
                                            (if sp_906
                                                (let ((sv_907 (parse-ctx-res-val ctx)))
                                                  (let ((sp_908 (c99ds-ws ctx env sp_906)))
                                                      (if sp_908
                                                          (let ((sv_909 (parse-ctx-res-val ctx)))
                                                            (let ((sp_910 (c99ds-identifier ctx env sp_908)))
                                                                (if sp_910
                                                                    (let ((sv_911 (parse-ctx-res-val ctx)))
                                                                      (let ((sp_912 (c99ds-ws ctx env sp_910)))
                                                                          (if sp_912
                                                                              (let ((sv_913 (parse-ctx-res-val ctx)))
                                                                                (begin
                                                                                    (parse-ctx-res-val-set! ctx (list sv_907 sv_909 sv_911 sv_913))
                                                                                    sp_912))
                                                                              #f)))
                                                                    #f)))
                                                          #f)))
                                                #f))))
                                        (if (and rnext_905 (> rnext_905 rcur_903))
                                            (rloop_902 rnext_905 (cons (parse-ctx-res-val ctx) racc_904))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_904)) rcur_903))))))
                                (if np_901
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                                      np_901)
                                    #f))))
                          (if sp_899
                              (let ((sv_900 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_895 sv_898 sv_900))
                                    sp_899))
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
      (let ((rdec_1096 (or
      (let ((sp_914 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_914
              (let ((sv_915 (parse-ctx-res-val ctx)))
                (let ((sp_916 (peg-ds:lit1 ctx sp_914 #\[ "[" "'['")))
                    (if sp_916
                        (let ((sv_917 (parse-ctx-res-val ctx)))
                          (let ((sp_918 (c99ds-ws ctx env sp_916)))
                              (if sp_918
                                  (let ((sv_919 (parse-ctx-res-val ctx)))
                                    (let ((sp_920 (peg-ds:lit ctx sp_918 "static" 6 #\s "'static'")))
                                        (if sp_920
                                            (let ((sv_921 (parse-ctx-res-val ctx)))
                                              (let ((sp_922 (let ((serr_924 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_925 (c99ds-ident_cont ctx env sp_920)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_924)
                                                          (if pred_925
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_920))))))
                                                  (if sp_922
                                                      (let ((sv_923 (parse-ctx-res-val ctx)))
                                                        (let ((sp_926 (c99ds-ws ctx env sp_922)))
                                                            (if sp_926
                                                                (let ((sv_927 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_928 (let ((opt_930 (c99ds-type_qualifier_list ctx env sp_926)))
                                                                            (if opt_930
                                                                                opt_930
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_926)))))
                                                                      (if sp_928
                                                                          (let ((sv_929 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_931 (c99ds-assignment_expr ctx env sp_928)))
                                                                                (if sp_931
                                                                                    (let ((sv_932 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_933 (peg-ds:lit1 ctx sp_931 #\] "]" "']'")))
                                                                                          (if sp_933
                                                                                              (let ((sv_934 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_935 (c99ds-ws ctx env sp_933)))
                                                                                                    (if sp_935
                                                                                                        (let ((sv_936 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_915 sv_917 sv_919 sv_921 sv_923 sv_927 sv_929 sv_932 sv_934 sv_936))
                                                                                                              sp_935))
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
      (let ((sp_937 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_937
              (let ((sv_938 (parse-ctx-res-val ctx)))
                (let ((sp_939 (peg-ds:lit1 ctx sp_937 #\[ "[" "'['")))
                    (if sp_939
                        (let ((sv_940 (parse-ctx-res-val ctx)))
                          (let ((sp_941 (c99ds-ws ctx env sp_939)))
                              (if sp_941
                                  (let ((sv_942 (parse-ctx-res-val ctx)))
                                    (let ((sp_943 (c99ds-type_qualifier_list ctx env sp_941)))
                                        (if sp_943
                                            (let ((sv_944 (parse-ctx-res-val ctx)))
                                              (let ((sp_945 (peg-ds:lit ctx sp_943 "static" 6 #\s "'static'")))
                                                  (if sp_945
                                                      (let ((sv_946 (parse-ctx-res-val ctx)))
                                                        (let ((sp_947 (let ((serr_949 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_950 (c99ds-ident_cont ctx env sp_945)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_949)
                                                                    (if pred_950
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_945))))))
                                                            (if sp_947
                                                                (let ((sv_948 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_951 (c99ds-ws ctx env sp_947)))
                                                                      (if sp_951
                                                                          (let ((sv_952 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_953 (c99ds-assignment_expr ctx env sp_951)))
                                                                                (if sp_953
                                                                                    (let ((sv_954 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_955 (peg-ds:lit1 ctx sp_953 #\] "]" "']'")))
                                                                                          (if sp_955
                                                                                              (let ((sv_956 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_957 (c99ds-ws ctx env sp_955)))
                                                                                                    (if sp_957
                                                                                                        (let ((sv_958 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_938 sv_940 sv_942 sv_944 sv_946 sv_948 sv_952 sv_954 sv_956 sv_958))
                                                                                                              sp_957))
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
      (let ((sp_959 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_959
              (let ((sv_960 (parse-ctx-res-val ctx)))
                (let ((sp_961 (peg-ds:lit1 ctx sp_959 #\[ "[" "'['")))
                    (if sp_961
                        (let ((sv_962 (parse-ctx-res-val ctx)))
                          (let ((sp_963 (c99ds-ws ctx env sp_961)))
                              (if sp_963
                                  (let ((sv_964 (parse-ctx-res-val ctx)))
                                    (let ((sp_965 (let ((opt_967 (c99ds-type_qualifier_list ctx env sp_963)))
                                              (if opt_967
                                                  opt_967
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_963)))))
                                        (if sp_965
                                            (let ((sv_966 (parse-ctx-res-val ctx)))
                                              (let ((sp_968 (peg-ds:lit1 ctx sp_965 #\* "*" "'*'")))
                                                  (if sp_968
                                                      (let ((sv_969 (parse-ctx-res-val ctx)))
                                                        (let ((sp_970 (c99ds-ws ctx env sp_968)))
                                                            (if sp_970
                                                                (let ((sv_971 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_972 (peg-ds:lit1 ctx sp_970 #\] "]" "']'")))
                                                                      (if sp_972
                                                                          (let ((sv_973 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_974 (c99ds-ws ctx env sp_972)))
                                                                                (if sp_974
                                                                                    (let ((sv_975 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_960 sv_962 sv_964 sv_966 sv_969 sv_971 sv_973 sv_975))
                                                                                          sp_974))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_976 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_976
              (let ((sv_977 (parse-ctx-res-val ctx)))
                (let ((sp_978 (peg-ds:lit1 ctx sp_976 #\[ "[" "'['")))
                    (if sp_978
                        (let ((sv_979 (parse-ctx-res-val ctx)))
                          (let ((sp_980 (c99ds-ws ctx env sp_978)))
                              (if sp_980
                                  (let ((sv_981 (parse-ctx-res-val ctx)))
                                    (let ((sp_982 (let ((opt_984 (c99ds-type_qualifier_list ctx env sp_980)))
                                              (if opt_984
                                                  opt_984
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_980)))))
                                        (if sp_982
                                            (let ((sv_983 (parse-ctx-res-val ctx)))
                                              (let ((sp_985 (let ((opt_987 (c99ds-assignment_expr ctx env sp_982)))
                                                        (if opt_987
                                                            opt_987
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_982)))))
                                                  (if sp_985
                                                      (let ((sv_986 (parse-ctx-res-val ctx)))
                                                        (let ((sp_988 (peg-ds:lit1 ctx sp_985 #\] "]" "']'")))
                                                            (if sp_988
                                                                (let ((sv_989 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_990 (c99ds-ws ctx env sp_988)))
                                                                      (if sp_990
                                                                          (let ((sv_991 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_977 sv_979 sv_981 sv_983 sv_986 sv_989 sv_991))
                                                                                sp_990))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_992 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_992
              (let ((sv_993 (parse-ctx-res-val ctx)))
                (let ((sp_994 (peg-ds:lit1 ctx sp_992 #\( "(" "'('")))
                    (if sp_994
                        (let ((sv_995 (parse-ctx-res-val ctx)))
                          (let ((sp_996 (c99ds-ws ctx env sp_994)))
                              (if sp_996
                                  (let ((sv_997 (parse-ctx-res-val ctx)))
                                    (let ((sp_998 (let ((opt_1000 (c99ds-parameter_type_list ctx env sp_996)))
                                              (if opt_1000
                                                  opt_1000
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_996)))))
                                        (if sp_998
                                            (let ((sv_999 (parse-ctx-res-val ctx)))
                                              (let ((sp_1001 (peg-ds:lit1 ctx sp_998 #\) ")" "')'")))
                                                  (if sp_1001
                                                      (let ((sv_1002 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1003 (c99ds-ws ctx env sp_1001)))
                                                            (if sp_1003
                                                                (let ((sv_1004 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_993 sv_995 sv_997 sv_999 sv_1002 sv_1004))
                                                                      sp_1003))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1005 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1005
              (let ((sv_1006 (parse-ctx-res-val ctx)))
                (let ((sp_1007 (c99ds-ws ctx env sp_1005)))
                    (if sp_1007
                        (let ((sv_1008 (parse-ctx-res-val ctx)))
                          (let ((sp_1009 (c99ds-abstract_declarator ctx env sp_1007)))
                              (if sp_1009
                                  (let ((sv_1010 (parse-ctx-res-val ctx)))
                                    (let ((sp_1011 (peg-ds:lit1 ctx sp_1009 #\) ")" "')'")))
                                        (if sp_1011
                                            (let ((sv_1012 (parse-ctx-res-val ctx)))
                                              (let ((sp_1013 (c99ds-ws ctx env sp_1011)))
                                                  (if sp_1013
                                                      (let ((sv_1014 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1006 sv_1008 sv_1010 sv_1012 sv_1014))
                                                            sp_1013))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1015 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1015
              (let ((sv_1016 (parse-ctx-res-val ctx)))
                (let ((sp_1017 (c99ds-ws ctx env sp_1015)))
                    (if sp_1017
                        (let ((sv_1018 (parse-ctx-res-val ctx)))
                          (let ((sp_1019 (peg-ds:lit ctx sp_1017 "static" 6 #\s "'static'")))
                              (if sp_1019
                                  (let ((sv_1020 (parse-ctx-res-val ctx)))
                                    (let ((sp_1021 (let ((serr_1023 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1024 (c99ds-ident_cont ctx env sp_1019)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1023)
                                                (if pred_1024
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1019))))))
                                        (if sp_1021
                                            (let ((sv_1022 (parse-ctx-res-val ctx)))
                                              (let ((sp_1025 (c99ds-ws ctx env sp_1021)))
                                                  (if sp_1025
                                                      (let ((sv_1026 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1027 (let ((opt_1029 (c99ds-type_qualifier_list ctx env sp_1025)))
                                                                  (if opt_1029
                                                                      opt_1029
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1025)))))
                                                            (if sp_1027
                                                                (let ((sv_1028 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1030 (c99ds-assignment_expr ctx env sp_1027)))
                                                                      (if sp_1030
                                                                          (let ((sv_1031 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1032 (peg-ds:lit1 ctx sp_1030 #\] "]" "']'")))
                                                                                (if sp_1032
                                                                                    (let ((sv_1033 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1034 (c99ds-ws ctx env sp_1032)))
                                                                                          (if sp_1034
                                                                                              (let ((sv_1035 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1016 sv_1018 sv_1020 sv_1022 sv_1026 sv_1028 sv_1031 sv_1033 sv_1035))
                                                                                                    sp_1034))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1036 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1036
              (let ((sv_1037 (parse-ctx-res-val ctx)))
                (let ((sp_1038 (c99ds-ws ctx env sp_1036)))
                    (if sp_1038
                        (let ((sv_1039 (parse-ctx-res-val ctx)))
                          (let ((sp_1040 (c99ds-type_qualifier_list ctx env sp_1038)))
                              (if sp_1040
                                  (let ((sv_1041 (parse-ctx-res-val ctx)))
                                    (let ((sp_1042 (peg-ds:lit ctx sp_1040 "static" 6 #\s "'static'")))
                                        (if sp_1042
                                            (let ((sv_1043 (parse-ctx-res-val ctx)))
                                              (let ((sp_1044 (let ((serr_1046 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1047 (c99ds-ident_cont ctx env sp_1042)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1046)
                                                          (if pred_1047
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1042))))))
                                                  (if sp_1044
                                                      (let ((sv_1045 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1048 (c99ds-ws ctx env sp_1044)))
                                                            (if sp_1048
                                                                (let ((sv_1049 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1050 (c99ds-assignment_expr ctx env sp_1048)))
                                                                      (if sp_1050
                                                                          (let ((sv_1051 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1052 (peg-ds:lit1 ctx sp_1050 #\] "]" "']'")))
                                                                                (if sp_1052
                                                                                    (let ((sv_1053 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1054 (c99ds-ws ctx env sp_1052)))
                                                                                          (if sp_1054
                                                                                              (let ((sv_1055 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1037 sv_1039 sv_1041 sv_1043 sv_1045 sv_1049 sv_1051 sv_1053 sv_1055))
                                                                                                    sp_1054))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1056 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1056
              (let ((sv_1057 (parse-ctx-res-val ctx)))
                (let ((sp_1058 (c99ds-ws ctx env sp_1056)))
                    (if sp_1058
                        (let ((sv_1059 (parse-ctx-res-val ctx)))
                          (let ((sp_1060 (let ((opt_1062 (c99ds-type_qualifier_list ctx env sp_1058)))
                                    (if opt_1062
                                        opt_1062
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1058)))))
                              (if sp_1060
                                  (let ((sv_1061 (parse-ctx-res-val ctx)))
                                    (let ((sp_1063 (peg-ds:lit1 ctx sp_1060 #\* "*" "'*'")))
                                        (if sp_1063
                                            (let ((sv_1064 (parse-ctx-res-val ctx)))
                                              (let ((sp_1065 (c99ds-ws ctx env sp_1063)))
                                                  (if sp_1065
                                                      (let ((sv_1066 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1067 (peg-ds:lit1 ctx sp_1065 #\] "]" "']'")))
                                                            (if sp_1067
                                                                (let ((sv_1068 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1069 (c99ds-ws ctx env sp_1067)))
                                                                      (if sp_1069
                                                                          (let ((sv_1070 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1057 sv_1059 sv_1061 sv_1064 sv_1066 sv_1068 sv_1070))
                                                                                sp_1069))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1071 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1071
              (let ((sv_1072 (parse-ctx-res-val ctx)))
                (let ((sp_1073 (c99ds-ws ctx env sp_1071)))
                    (if sp_1073
                        (let ((sv_1074 (parse-ctx-res-val ctx)))
                          (let ((sp_1075 (let ((opt_1077 (c99ds-type_qualifier_list ctx env sp_1073)))
                                    (if opt_1077
                                        opt_1077
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1073)))))
                              (if sp_1075
                                  (let ((sv_1076 (parse-ctx-res-val ctx)))
                                    (let ((sp_1078 (let ((opt_1080 (c99ds-assignment_expr ctx env sp_1075)))
                                              (if opt_1080
                                                  opt_1080
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1075)))))
                                        (if sp_1078
                                            (let ((sv_1079 (parse-ctx-res-val ctx)))
                                              (let ((sp_1081 (peg-ds:lit1 ctx sp_1078 #\] "]" "']'")))
                                                  (if sp_1081
                                                      (let ((sv_1082 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1083 (c99ds-ws ctx env sp_1081)))
                                                            (if sp_1083
                                                                (let ((sv_1084 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1072 sv_1074 sv_1076 sv_1079 sv_1082 sv_1084))
                                                                      sp_1083))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1085 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1085
              (let ((sv_1086 (parse-ctx-res-val ctx)))
                (let ((sp_1087 (c99ds-ws ctx env sp_1085)))
                    (if sp_1087
                        (let ((sv_1088 (parse-ctx-res-val ctx)))
                          (let ((sp_1089 (let ((opt_1091 (c99ds-parameter_type_list ctx env sp_1087)))
                                    (if opt_1091
                                        opt_1091
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1087)))))
                              (if sp_1089
                                  (let ((sv_1090 (parse-ctx-res-val ctx)))
                                    (let ((sp_1092 (peg-ds:lit1 ctx sp_1089 #\) ")" "')'")))
                                        (if sp_1092
                                            (let ((sv_1093 (parse-ctx-res-val ctx)))
                                              (let ((sp_1094 (c99ds-ws ctx env sp_1092)))
                                                  (if sp_1094
                                                      (let ((sv_1095 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1086 sv_1088 sv_1090 sv_1093 sv_1095))
                                                            sp_1094))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1096
          (c99ds-decorate-rule 'direct_abstract_declarator ctx env pos rdec_1096 (parse-ctx-res-val ctx))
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
      (let ((rdec_1109 (let ((sp_1097 (let ((rp1_1103 (c99ds-designator ctx env pos)))
            (if rp1_1103
                (let ((rv1_1104 (parse-ctx-res-val ctx)))
                  (if (<= rp1_1103 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_1104)) rp1_1103)
                      (let rloop_1099 ((rcur_1100 rp1_1103) (racc_1101 (list rv1_1104)))
                        (let ((rnext_1102 (c99ds-designator ctx env rcur_1100)))
                          (if (and rnext_1102 (> rnext_1102 rcur_1100))
                              (rloop_1099 rnext_1102 (cons (parse-ctx-res-val ctx) racc_1101))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_1101)) rcur_1100))))))
                #f))))
      (if sp_1097
          (let ((sv_1098 (parse-ctx-res-val ctx)))
            (let ((sp_1105 (peg-ds:lit1 ctx sp_1097 #\= "=" "'='")))
                (if sp_1105
                    (let ((sv_1106 (parse-ctx-res-val ctx)))
                      (let ((sp_1107 (c99ds-ws ctx env sp_1105)))
                          (if sp_1107
                              (let ((sv_1108 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1098 sv_1106 sv_1108))
                                    sp_1107))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1109
          (c99ds-decorate-rule 'designation ctx env pos rdec_1109 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: designator [memo]
(define (c99ds-designator ctx env pos)
  (peg-ds:rule-memo ctx 'designator pos
    (lambda ()
      (let ((rdec_1128 (or
      (let ((sp_1110 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1110
              (let ((sv_1111 (parse-ctx-res-val ctx)))
                (let ((sp_1112 (c99ds-ws ctx env sp_1110)))
                    (if sp_1112
                        (let ((sv_1113 (parse-ctx-res-val ctx)))
                          (let ((sp_1114 (c99ds-constant_expr ctx env sp_1112)))
                              (if sp_1114
                                  (let ((sv_1115 (parse-ctx-res-val ctx)))
                                    (let ((sp_1116 (peg-ds:lit1 ctx sp_1114 #\] "]" "']'")))
                                        (if sp_1116
                                            (let ((sv_1117 (parse-ctx-res-val ctx)))
                                              (let ((sp_1118 (c99ds-ws ctx env sp_1116)))
                                                  (if sp_1118
                                                      (let ((sv_1119 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1111 sv_1113 sv_1115 sv_1117 sv_1119))
                                                            sp_1118))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1120 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1120
              (let ((sv_1121 (parse-ctx-res-val ctx)))
                (let ((sp_1122 (c99ds-ws ctx env sp_1120)))
                    (if sp_1122
                        (let ((sv_1123 (parse-ctx-res-val ctx)))
                          (let ((sp_1124 (c99ds-identifier ctx env sp_1122)))
                              (if sp_1124
                                  (let ((sv_1125 (parse-ctx-res-val ctx)))
                                    (let ((sp_1126 (c99ds-ws ctx env sp_1124)))
                                        (if sp_1126
                                            (let ((sv_1127 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1121 sv_1123 sv_1125 sv_1127))
                                                  sp_1126))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1128
          (c99ds-decorate-rule 'designator ctx env pos rdec_1128 (parse-ctx-res-val ctx))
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
  (let ((sp_1129 (or
            (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
            (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
            (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'")
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'")
            (peg-ds:lit ctx pos "goto" 4 #\g "'goto'"))))
      (if sp_1129
          (let ((sv_1130 (parse-ctx-res-val ctx)))
            (let ((sp_1131 (let ((serr_1133 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1134 (c99ds-ident_cont ctx env sp_1129)))
                        (parse-ctx-suppress-err?-set! ctx serr_1133)
                        (if pred_1134
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1129))))))
                (if sp_1131
                    (let ((sv_1132 (parse-ctx-res-val ctx)))
                      (let ((sp_1135 (c99ds-ws ctx env sp_1131)))
                          (if sp_1135
                              (let ((sv_1136 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1130 sv_1132 sv_1136))
                                    sp_1135))
                              #f)))
                    #f)))
          #f)))

;;; Rule: asm_goto_labels [memo]
(define (c99ds-asm_goto_labels ctx env pos)
  (peg-ds:rule-memo ctx 'asm_goto_labels pos
    (lambda ()
      (let ((sp_1137 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1137
          (let ((sv_1138 (parse-ctx-res-val ctx)))
            (let ((sp_1139 (c99ds-ws ctx env sp_1137)))
                (if sp_1139
                    (let ((sv_1140 (parse-ctx-res-val ctx)))
                      (let ((sp_1141 (let ((opt_1143 (let ((sp_1144 (c99ds-identifier ctx env sp_1139)))
                                      (if sp_1144
                                          (let ((sv_1145 (parse-ctx-res-val ctx)))
                                            (let ((sp_1146 (c99ds-ws ctx env sp_1144)))
                                                (if sp_1146
                                                    (let ((sv_1147 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1148 (let rloop_1150 ((rcur_1151 sp_1146) (racc_1152 '()))
                                                                (let ((rnext_1153 (let ((sp_1154 (peg-ds:lit1 ctx rcur_1151 #\, "," "','")))
                                                                      (if sp_1154
                                                                          (let ((sv_1155 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1156 (c99ds-ws ctx env sp_1154)))
                                                                                (if sp_1156
                                                                                    (let ((sv_1157 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1158 (c99ds-identifier ctx env sp_1156)))
                                                                                          (if sp_1158
                                                                                              (let ((sv_1159 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1160 (c99ds-ws ctx env sp_1158)))
                                                                                                    (if sp_1160
                                                                                                        (let ((sv_1161 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1155 sv_1157 sv_1159 sv_1161))
                                                                                                              sp_1160))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f))))
                                                                  (if (and rnext_1153 (> rnext_1153 rcur_1151))
                                                                      (rloop_1150 rnext_1153 (cons (parse-ctx-res-val ctx) racc_1152))
                                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1152)) rcur_1151))))))
                                                          (if sp_1148
                                                              (let ((sv_1149 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_1145 sv_1147 sv_1149))
                                                                    sp_1148))
                                                              #f)))
                                                    #f)))
                                          #f))))
                                (if opt_1143
                                    opt_1143
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1139)))))
                          (if sp_1141
                              (let ((sv_1142 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1138 sv_1140 sv_1142))
                                    sp_1141))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: asm_stmt [memo]
(define (c99ds-asm_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'asm_stmt pos
    (lambda ()
      (let ((rdec_1202 (let ((sp_1162 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_1162
          (let ((sv_1163 (parse-ctx-res-val ctx)))
            (let ((sp_1164 (let ((serr_1166 (parse-ctx-suppress-err? ctx)))
                      (parse-ctx-suppress-err?-set! ctx #t)
                      (let ((pred_1167 (c99ds-ident_cont ctx env sp_1162)))
                        (parse-ctx-suppress-err?-set! ctx serr_1166)
                        (if pred_1167
                            #f
                            (begin (parse-ctx-res-val-set! ctx #t) sp_1162))))))
                (if sp_1164
                    (let ((sv_1165 (parse-ctx-res-val ctx)))
                      (let ((sp_1168 (c99ds-ws ctx env sp_1164)))
                          (if sp_1168
                              (let ((sv_1169 (parse-ctx-res-val ctx)))
                                (let ((sp_1170 (let rloop_1172 ((rcur_1173 sp_1168) (racc_1174 '()))
                                          (let ((rnext_1175 (c99ds-asm_qual ctx env rcur_1173)))
                                            (if (and rnext_1175 (> rnext_1175 rcur_1173))
                                                (rloop_1172 rnext_1175 (cons (parse-ctx-res-val ctx) racc_1174))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1174)) rcur_1173))))))
                                    (if sp_1170
                                        (let ((sv_1171 (parse-ctx-res-val ctx)))
                                          (let ((sp_1176 (peg-ds:lit1 ctx sp_1170 #\( "(" "'('")))
                                              (if sp_1176
                                                  (let ((sv_1177 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1178 (c99ds-ws ctx env sp_1176)))
                                                        (if sp_1178
                                                            (let ((sv_1179 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1180 (c99ds-asm_template ctx env sp_1178)))
                                                                  (if sp_1180
                                                                      (let ((sv_1181 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1182 (let ((opt_1184 (c99ds-asm_outputs ctx env sp_1180)))
                                                                                  (if opt_1184
                                                                                      opt_1184
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1180)))))
                                                                            (if sp_1182
                                                                                (let ((sv_1183 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1185 (let ((opt_1187 (c99ds-asm_inputs ctx env sp_1182)))
                                                                                            (if opt_1187
                                                                                                opt_1187
                                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1182)))))
                                                                                      (if sp_1185
                                                                                          (let ((sv_1186 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1188 (let ((opt_1190 (c99ds-asm_clobbers ctx env sp_1185)))
                                                                                                      (if opt_1190
                                                                                                          opt_1190
                                                                                                          (begin (parse-ctx-res-val-set! ctx #f) sp_1185)))))
                                                                                                (if sp_1188
                                                                                                    (let ((sv_1189 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1191 (let ((opt_1193 (c99ds-asm_goto_labels ctx env sp_1188)))
                                                                                                                (if opt_1193
                                                                                                                    opt_1193
                                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1188)))))
                                                                                                          (if sp_1191
                                                                                                              (let ((sv_1192 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_1194 (peg-ds:lit1 ctx sp_1191 #\) ")" "')'")))
                                                                                                                    (if sp_1194
                                                                                                                        (let ((sv_1195 (parse-ctx-res-val ctx)))
                                                                                                                          (let ((sp_1196 (c99ds-ws ctx env sp_1194)))
                                                                                                                              (if sp_1196
                                                                                                                                  (let ((sv_1197 (parse-ctx-res-val ctx)))
                                                                                                                                    (let ((sp_1198 (peg-ds:lit1 ctx sp_1196 #\; ";" "';'")))
                                                                                                                                        (if sp_1198
                                                                                                                                            (let ((sv_1199 (parse-ctx-res-val ctx)))
                                                                                                                                              (let ((sp_1200 (c99ds-ws ctx env sp_1198)))
                                                                                                                                                  (if sp_1200
                                                                                                                                                      (let ((sv_1201 (parse-ctx-res-val ctx)))
                                                                                                                                                        (begin
                                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1163 sv_1165 sv_1169 sv_1171 sv_1177 sv_1179 sv_1181 sv_1183 sv_1186 sv_1189 sv_1192 sv_1195 sv_1197 sv_1199 sv_1201))
                                                                                                                                                            sp_1200))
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
      (if rdec_1202
          (c99ds-decorate-rule 'asm_stmt ctx env pos rdec_1202 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_template [memo]
(define (c99ds-asm_template ctx env pos)
  (peg-ds:rule-memo ctx 'asm_template pos
    (lambda ()
      (let ((rdec_1217 (let ((rp1_1207 (let ((sp_1209 (c99ds-string_literal ctx env pos)))
            (if sp_1209
                (let ((sv_1210 (parse-ctx-res-val ctx)))
                  (let ((sp_1211 (c99ds-ws ctx env sp_1209)))
                      (if sp_1211
                          (let ((sv_1212 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_1210 sv_1212))
                                sp_1211))
                          #f)))
                #f))))
      (if rp1_1207
          (let ((rv1_1208 (parse-ctx-res-val ctx)))
            (if (<= rp1_1207 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_1208)) rp1_1207)
                (let rloop_1203 ((rcur_1204 rp1_1207) (racc_1205 (list rv1_1208)))
                  (let ((rnext_1206 (let ((sp_1213 (c99ds-string_literal ctx env rcur_1204)))
                    (if sp_1213
                        (let ((sv_1214 (parse-ctx-res-val ctx)))
                          (let ((sp_1215 (c99ds-ws ctx env sp_1213)))
                              (if sp_1215
                                  (let ((sv_1216 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_1214 sv_1216))
                                        sp_1215))
                                  #f)))
                        #f))))
                    (if (and rnext_1206 (> rnext_1206 rcur_1204))
                        (rloop_1203 rnext_1206 (cons (parse-ctx-res-val ctx) racc_1205))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_1205)) rcur_1204))))))
          #f))))
      (if rdec_1217
          (c99ds-decorate-rule 'asm_template ctx env pos rdec_1217 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_outputs [memo]
(define (c99ds-asm_outputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_outputs pos
    (lambda ()
      (let ((rdec_1225 (let ((sp_1218 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1218
          (let ((sv_1219 (parse-ctx-res-val ctx)))
            (let ((sp_1220 (c99ds-ws ctx env sp_1218)))
                (if sp_1220
                    (let ((sv_1221 (parse-ctx-res-val ctx)))
                      (let ((sp_1222 (let ((opt_1224 (c99ds-asm_operand_list ctx env sp_1220)))
                                (if opt_1224
                                    opt_1224
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1220)))))
                          (if sp_1222
                              (let ((sv_1223 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1219 sv_1221 sv_1223))
                                    sp_1222))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1225
          (c99ds-decorate-rule 'asm_outputs ctx env pos rdec_1225 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_inputs [memo]
(define (c99ds-asm_inputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_inputs pos
    (lambda ()
      (let ((rdec_1233 (let ((sp_1226 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1226
          (let ((sv_1227 (parse-ctx-res-val ctx)))
            (let ((sp_1228 (c99ds-ws ctx env sp_1226)))
                (if sp_1228
                    (let ((sv_1229 (parse-ctx-res-val ctx)))
                      (let ((sp_1230 (let ((opt_1232 (c99ds-asm_operand_list ctx env sp_1228)))
                                (if opt_1232
                                    opt_1232
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1228)))))
                          (if sp_1230
                              (let ((sv_1231 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1227 sv_1229 sv_1231))
                                    sp_1230))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1233
          (c99ds-decorate-rule 'asm_inputs ctx env pos rdec_1233 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobbers [memo]
(define (c99ds-asm_clobbers ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobbers pos
    (lambda ()
      (let ((rdec_1241 (let ((sp_1234 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1234
          (let ((sv_1235 (parse-ctx-res-val ctx)))
            (let ((sp_1236 (c99ds-ws ctx env sp_1234)))
                (if sp_1236
                    (let ((sv_1237 (parse-ctx-res-val ctx)))
                      (let ((sp_1238 (let ((opt_1240 (c99ds-asm_clobber_list ctx env sp_1236)))
                                (if opt_1240
                                    opt_1240
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1236)))))
                          (if sp_1238
                              (let ((sv_1239 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1235 sv_1237 sv_1239))
                                    sp_1238))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1241
          (c99ds-decorate-rule 'asm_clobbers ctx env pos rdec_1241 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand_list [memo]
(define (c99ds-asm_operand_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand_list pos
    (lambda ()
      (let ((rdec_1258 (let ((sp_1242 (let ((np_1244 (c99ds-asm_operand ctx env pos)))
            (if np_1244
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1244)
                #f))))
      (if sp_1242
          (let ((sv_1243 (parse-ctx-res-val ctx)))
            (let ((sp_1245 (let ((np_1247 (let rloop_1248 ((rcur_1249 sp_1242) (racc_1250 '()))
                            (let ((rnext_1251 (let ((sp_1252 (peg-ds:lit1 ctx rcur_1249 #\, "," "','")))
                                  (if sp_1252
                                      (let ((sv_1253 (parse-ctx-res-val ctx)))
                                        (let ((sp_1254 (c99ds-ws ctx env sp_1252)))
                                            (if sp_1254
                                                (let ((sv_1255 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1256 (c99ds-asm_operand ctx env sp_1254)))
                                                      (if sp_1256
                                                          (let ((sv_1257 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1253 sv_1255 sv_1257))
                                                                sp_1256))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1251 (> rnext_1251 rcur_1249))
                                  (rloop_1248 rnext_1251 (cons (parse-ctx-res-val ctx) racc_1250))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1250)) rcur_1249))))))
                      (if np_1247
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1247)
                          #f))))
                (if sp_1245
                    (let ((sv_1246 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1243 sv_1246))
                          sp_1245))
                    #f)))
          #f))))
      (if rdec_1258
          (c99ds-decorate-rule 'asm_operand_list ctx env pos rdec_1258 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand [memo]
(define (c99ds-asm_operand ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand pos
    (lambda ()
      (let ((rdec_1286 (let ((sp_1259 (let ((opt_1261 (let ((sp_1262 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
                  (if sp_1262
                      (let ((sv_1263 (parse-ctx-res-val ctx)))
                        (let ((sp_1264 (c99ds-ws ctx env sp_1262)))
                            (if sp_1264
                                (let ((sv_1265 (parse-ctx-res-val ctx)))
                                  (let ((sp_1266 (c99ds-identifier ctx env sp_1264)))
                                      (if sp_1266
                                          (let ((sv_1267 (parse-ctx-res-val ctx)))
                                            (let ((sp_1268 (c99ds-ws ctx env sp_1266)))
                                                (if sp_1268
                                                    (let ((sv_1269 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1270 (peg-ds:lit1 ctx sp_1268 #\] "]" "']'")))
                                                          (if sp_1270
                                                              (let ((sv_1271 (parse-ctx-res-val ctx)))
                                                                (let ((sp_1272 (c99ds-ws ctx env sp_1270)))
                                                                    (if sp_1272
                                                                        (let ((sv_1273 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_1263 sv_1265 sv_1267 sv_1269 sv_1271 sv_1273))
                                                                              sp_1272))
                                                                        #f)))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f)))
                      #f))))
            (if opt_1261
                opt_1261
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1259
          (let ((sv_1260 (parse-ctx-res-val ctx)))
            (let ((sp_1274 (c99ds-asm_template ctx env sp_1259)))
                (if sp_1274
                    (let ((sv_1275 (parse-ctx-res-val ctx)))
                      (let ((sp_1276 (peg-ds:lit1 ctx sp_1274 #\( "(" "'('")))
                          (if sp_1276
                              (let ((sv_1277 (parse-ctx-res-val ctx)))
                                (let ((sp_1278 (c99ds-ws ctx env sp_1276)))
                                    (if sp_1278
                                        (let ((sv_1279 (parse-ctx-res-val ctx)))
                                          (let ((sp_1280 (c99ds-expr ctx env sp_1278)))
                                              (if sp_1280
                                                  (let ((sv_1281 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1282 (peg-ds:lit1 ctx sp_1280 #\) ")" "')'")))
                                                        (if sp_1282
                                                            (let ((sv_1283 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1284 (c99ds-ws ctx env sp_1282)))
                                                                  (if sp_1284
                                                                      (let ((sv_1285 (parse-ctx-res-val ctx)))
                                                                        (begin
                                                                            (parse-ctx-res-val-set! ctx (list sv_1260 sv_1275 sv_1277 sv_1279 sv_1281 sv_1283 sv_1285))
                                                                            sp_1284))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1286
          (c99ds-decorate-rule 'asm_operand ctx env pos rdec_1286 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobber_list [memo]
(define (c99ds-asm_clobber_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobber_list pos
    (lambda ()
      (let ((rdec_1303 (let ((sp_1287 (let ((np_1289 (c99ds-asm_template ctx env pos)))
            (if np_1289
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1289)
                #f))))
      (if sp_1287
          (let ((sv_1288 (parse-ctx-res-val ctx)))
            (let ((sp_1290 (let ((np_1292 (let rloop_1293 ((rcur_1294 sp_1287) (racc_1295 '()))
                            (let ((rnext_1296 (let ((sp_1297 (peg-ds:lit1 ctx rcur_1294 #\, "," "','")))
                                  (if sp_1297
                                      (let ((sv_1298 (parse-ctx-res-val ctx)))
                                        (let ((sp_1299 (c99ds-ws ctx env sp_1297)))
                                            (if sp_1299
                                                (let ((sv_1300 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1301 (c99ds-asm_template ctx env sp_1299)))
                                                      (if sp_1301
                                                          (let ((sv_1302 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1298 sv_1300 sv_1302))
                                                                sp_1301))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1296 (> rnext_1296 rcur_1294))
                                  (rloop_1293 rnext_1296 (cons (parse-ctx-res-val ctx) racc_1295))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1295)) rcur_1294))))))
                      (if np_1292
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1292)
                          #f))))
                (if sp_1290
                    (let ((sv_1291 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1288 sv_1291))
                          sp_1290))
                    #f)))
          #f))))
      (if rdec_1303
          (c99ds-decorate-rule 'asm_clobber_list ctx env pos rdec_1303 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: labeled_stmt [memo]
(define (c99ds-labeled_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'labeled_stmt pos
    (lambda ()
      (let ((rdec_1344 (or
      (let ((sp_1304 (peg-ds:lit ctx pos "case" 4 #\c "'case'")))
          (if sp_1304
              (let ((sv_1305 (parse-ctx-res-val ctx)))
                (let ((sp_1306 (let ((serr_1308 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1309 (c99ds-ident_cont ctx env sp_1304)))
                            (parse-ctx-suppress-err?-set! ctx serr_1308)
                            (if pred_1309
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1304))))))
                    (if sp_1306
                        (let ((sv_1307 (parse-ctx-res-val ctx)))
                          (let ((sp_1310 (c99ds-ws ctx env sp_1306)))
                              (if sp_1310
                                  (let ((sv_1311 (parse-ctx-res-val ctx)))
                                    (let ((sp_1312 (c99ds-constant_expr ctx env sp_1310)))
                                        (if sp_1312
                                            (let ((sv_1313 (parse-ctx-res-val ctx)))
                                              (let ((sp_1314 (peg-ds:lit1 ctx sp_1312 #\: ":" "':'")))
                                                  (if sp_1314
                                                      (let ((sv_1315 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1316 (c99ds-ws ctx env sp_1314)))
                                                            (if sp_1316
                                                                (let ((sv_1317 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1318 (c99ds-stmt ctx env sp_1316)))
                                                                      (if sp_1318
                                                                          (let ((sv_1319 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1305 sv_1307 sv_1311 sv_1313 sv_1315 sv_1317 sv_1319))
                                                                                sp_1318))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1320 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1320
              (let ((sv_1321 (parse-ctx-res-val ctx)))
                (let ((sp_1322 (let ((serr_1324 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1325 (c99ds-ident_cont ctx env sp_1320)))
                            (parse-ctx-suppress-err?-set! ctx serr_1324)
                            (if pred_1325
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1320))))))
                    (if sp_1322
                        (let ((sv_1323 (parse-ctx-res-val ctx)))
                          (let ((sp_1326 (c99ds-ws ctx env sp_1322)))
                              (if sp_1326
                                  (let ((sv_1327 (parse-ctx-res-val ctx)))
                                    (let ((sp_1328 (peg-ds:lit1 ctx sp_1326 #\: ":" "':'")))
                                        (if sp_1328
                                            (let ((sv_1329 (parse-ctx-res-val ctx)))
                                              (let ((sp_1330 (c99ds-ws ctx env sp_1328)))
                                                  (if sp_1330
                                                      (let ((sv_1331 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1332 (c99ds-stmt ctx env sp_1330)))
                                                            (if sp_1332
                                                                (let ((sv_1333 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1321 sv_1323 sv_1327 sv_1329 sv_1331 sv_1333))
                                                                      sp_1332))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1334 (c99ds-identifier ctx env pos)))
          (if sp_1334
              (let ((sv_1335 (parse-ctx-res-val ctx)))
                (let ((sp_1336 (c99ds-ws ctx env sp_1334)))
                    (if sp_1336
                        (let ((sv_1337 (parse-ctx-res-val ctx)))
                          (let ((sp_1338 (peg-ds:lit1 ctx sp_1336 #\: ":" "':'")))
                              (if sp_1338
                                  (let ((sv_1339 (parse-ctx-res-val ctx)))
                                    (let ((sp_1340 (c99ds-ws ctx env sp_1338)))
                                        (if sp_1340
                                            (let ((sv_1341 (parse-ctx-res-val ctx)))
                                              (let ((sp_1342 (c99ds-stmt ctx env sp_1340)))
                                                  (if sp_1342
                                                      (let ((sv_1343 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1335 sv_1337 sv_1339 sv_1341 sv_1343))
                                                            sp_1342))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1344
          (c99ds-decorate-rule 'labeled_stmt ctx env pos rdec_1344 (parse-ctx-res-val ctx))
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
      (let ((rdec_1398 (or
      (let ((sp_1345 (peg-ds:lit ctx pos "if" 2 #\i "'if'")))
          (if sp_1345
              (let ((sv_1346 (parse-ctx-res-val ctx)))
                (let ((sp_1347 (let ((serr_1349 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1350 (c99ds-ident_cont ctx env sp_1345)))
                            (parse-ctx-suppress-err?-set! ctx serr_1349)
                            (if pred_1350
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1345))))))
                    (if sp_1347
                        (let ((sv_1348 (parse-ctx-res-val ctx)))
                          (let ((sp_1351 (c99ds-ws ctx env sp_1347)))
                              (if sp_1351
                                  (let ((sv_1352 (parse-ctx-res-val ctx)))
                                    (let ((sp_1353 (peg-ds:lit1 ctx sp_1351 #\( "(" "'('")))
                                        (if sp_1353
                                            (let ((sv_1354 (parse-ctx-res-val ctx)))
                                              (let ((sp_1355 (c99ds-ws ctx env sp_1353)))
                                                  (if sp_1355
                                                      (let ((sv_1356 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1357 (c99ds-expr ctx env sp_1355)))
                                                            (if sp_1357
                                                                (let ((sv_1358 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1359 (peg-ds:lit1 ctx sp_1357 #\) ")" "')'")))
                                                                      (if sp_1359
                                                                          (let ((sv_1360 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1361 (c99ds-ws ctx env sp_1359)))
                                                                                (if sp_1361
                                                                                    (let ((sv_1362 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1363 (c99ds-stmt ctx env sp_1361)))
                                                                                          (if sp_1363
                                                                                              (let ((sv_1364 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1365 (let ((opt_1367 (let ((sp_1368 (peg-ds:lit ctx sp_1363 "else" 4 #\e "'else'")))
                                                                                                                (if sp_1368
                                                                                                                    (let ((sv_1369 (parse-ctx-res-val ctx)))
                                                                                                                      (let ((sp_1370 (let ((serr_1372 (parse-ctx-suppress-err? ctx)))
                                                                                                                                (parse-ctx-suppress-err?-set! ctx #t)
                                                                                                                                (let ((pred_1373 (c99ds-ident_cont ctx env sp_1368)))
                                                                                                                                  (parse-ctx-suppress-err?-set! ctx serr_1372)
                                                                                                                                  (if pred_1373
                                                                                                                                      #f
                                                                                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1368))))))
                                                                                                                          (if sp_1370
                                                                                                                              (let ((sv_1371 (parse-ctx-res-val ctx)))
                                                                                                                                (let ((sp_1374 (c99ds-ws ctx env sp_1370)))
                                                                                                                                    (if sp_1374
                                                                                                                                        (let ((sv_1375 (parse-ctx-res-val ctx)))
                                                                                                                                          (let ((sp_1376 (c99ds-stmt ctx env sp_1374)))
                                                                                                                                              (if sp_1376
                                                                                                                                                  (let ((sv_1377 (parse-ctx-res-val ctx)))
                                                                                                                                                    (begin
                                                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_1369 sv_1371 sv_1375 sv_1377))
                                                                                                                                                        sp_1376))
                                                                                                                                                  #f)))
                                                                                                                                        #f)))
                                                                                                                              #f)))
                                                                                                                    #f))))
                                                                                                          (if opt_1367
                                                                                                              opt_1367
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1363)))))
                                                                                                    (if sp_1365
                                                                                                        (let ((sv_1366 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1346 sv_1348 sv_1352 sv_1354 sv_1356 sv_1358 sv_1360 sv_1362 sv_1364 sv_1366))
                                                                                                              sp_1365))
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
      (let ((sp_1378 (peg-ds:lit ctx pos "switch" 6 #\s "'switch'")))
          (if sp_1378
              (let ((sv_1379 (parse-ctx-res-val ctx)))
                (let ((sp_1380 (let ((serr_1382 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1383 (c99ds-ident_cont ctx env sp_1378)))
                            (parse-ctx-suppress-err?-set! ctx serr_1382)
                            (if pred_1383
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1378))))))
                    (if sp_1380
                        (let ((sv_1381 (parse-ctx-res-val ctx)))
                          (let ((sp_1384 (c99ds-ws ctx env sp_1380)))
                              (if sp_1384
                                  (let ((sv_1385 (parse-ctx-res-val ctx)))
                                    (let ((sp_1386 (peg-ds:lit1 ctx sp_1384 #\( "(" "'('")))
                                        (if sp_1386
                                            (let ((sv_1387 (parse-ctx-res-val ctx)))
                                              (let ((sp_1388 (c99ds-ws ctx env sp_1386)))
                                                  (if sp_1388
                                                      (let ((sv_1389 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1390 (c99ds-expr ctx env sp_1388)))
                                                            (if sp_1390
                                                                (let ((sv_1391 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1392 (peg-ds:lit1 ctx sp_1390 #\) ")" "')'")))
                                                                      (if sp_1392
                                                                          (let ((sv_1393 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1394 (c99ds-ws ctx env sp_1392)))
                                                                                (if sp_1394
                                                                                    (let ((sv_1395 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1396 (c99ds-stmt ctx env sp_1394)))
                                                                                          (if sp_1396
                                                                                              (let ((sv_1397 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1379 sv_1381 sv_1385 sv_1387 sv_1389 sv_1391 sv_1393 sv_1395 sv_1397))
                                                                                                    sp_1396))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1398
          (c99ds-decorate-rule 'selection_stmt ctx env pos rdec_1398 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: iteration_stmt [memo]
(define (c99ds-iteration_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'iteration_stmt pos
    (lambda ()
      (let ((rdec_1488 (or
      (let ((sp_1399 (peg-ds:lit ctx pos "while" 5 #\w "'while'")))
          (if sp_1399
              (let ((sv_1400 (parse-ctx-res-val ctx)))
                (let ((sp_1401 (let ((serr_1403 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1404 (c99ds-ident_cont ctx env sp_1399)))
                            (parse-ctx-suppress-err?-set! ctx serr_1403)
                            (if pred_1404
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1399))))))
                    (if sp_1401
                        (let ((sv_1402 (parse-ctx-res-val ctx)))
                          (let ((sp_1405 (c99ds-ws ctx env sp_1401)))
                              (if sp_1405
                                  (let ((sv_1406 (parse-ctx-res-val ctx)))
                                    (let ((sp_1407 (peg-ds:lit1 ctx sp_1405 #\( "(" "'('")))
                                        (if sp_1407
                                            (let ((sv_1408 (parse-ctx-res-val ctx)))
                                              (let ((sp_1409 (c99ds-ws ctx env sp_1407)))
                                                  (if sp_1409
                                                      (let ((sv_1410 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1411 (c99ds-expr ctx env sp_1409)))
                                                            (if sp_1411
                                                                (let ((sv_1412 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1413 (peg-ds:lit1 ctx sp_1411 #\) ")" "')'")))
                                                                      (if sp_1413
                                                                          (let ((sv_1414 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1415 (c99ds-ws ctx env sp_1413)))
                                                                                (if sp_1415
                                                                                    (let ((sv_1416 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1417 (c99ds-stmt ctx env sp_1415)))
                                                                                          (if sp_1417
                                                                                              (let ((sv_1418 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1400 sv_1402 sv_1406 sv_1408 sv_1410 sv_1412 sv_1414 sv_1416 sv_1418))
                                                                                                    sp_1417))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1419 (peg-ds:lit ctx pos "do" 2 #\d "'do'")))
          (if sp_1419
              (let ((sv_1420 (parse-ctx-res-val ctx)))
                (let ((sp_1421 (let ((serr_1423 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1424 (c99ds-ident_cont ctx env sp_1419)))
                            (parse-ctx-suppress-err?-set! ctx serr_1423)
                            (if pred_1424
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1419))))))
                    (if sp_1421
                        (let ((sv_1422 (parse-ctx-res-val ctx)))
                          (let ((sp_1425 (c99ds-ws ctx env sp_1421)))
                              (if sp_1425
                                  (let ((sv_1426 (parse-ctx-res-val ctx)))
                                    (let ((sp_1427 (c99ds-stmt ctx env sp_1425)))
                                        (if sp_1427
                                            (let ((sv_1428 (parse-ctx-res-val ctx)))
                                              (let ((sp_1429 (peg-ds:lit ctx sp_1427 "while" 5 #\w "'while'")))
                                                  (if sp_1429
                                                      (let ((sv_1430 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1431 (let ((serr_1433 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1434 (c99ds-ident_cont ctx env sp_1429)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1433)
                                                                    (if pred_1434
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1429))))))
                                                            (if sp_1431
                                                                (let ((sv_1432 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1435 (c99ds-ws ctx env sp_1431)))
                                                                      (if sp_1435
                                                                          (let ((sv_1436 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1437 (peg-ds:lit1 ctx sp_1435 #\( "(" "'('")))
                                                                                (if sp_1437
                                                                                    (let ((sv_1438 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1439 (c99ds-ws ctx env sp_1437)))
                                                                                          (if sp_1439
                                                                                              (let ((sv_1440 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1441 (c99ds-expr ctx env sp_1439)))
                                                                                                    (if sp_1441
                                                                                                        (let ((sv_1442 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1443 (peg-ds:lit1 ctx sp_1441 #\) ")" "')'")))
                                                                                                              (if sp_1443
                                                                                                                  (let ((sv_1444 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1445 (c99ds-ws ctx env sp_1443)))
                                                                                                                        (if sp_1445
                                                                                                                            (let ((sv_1446 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1447 (peg-ds:lit1 ctx sp_1445 #\; ";" "';'")))
                                                                                                                                  (if sp_1447
                                                                                                                                      (let ((sv_1448 (parse-ctx-res-val ctx)))
                                                                                                                                        (let ((sp_1449 (c99ds-ws ctx env sp_1447)))
                                                                                                                                            (if sp_1449
                                                                                                                                                (let ((sv_1450 (parse-ctx-res-val ctx)))
                                                                                                                                                  (begin
                                                                                                                                                      (parse-ctx-res-val-set! ctx (list sv_1420 sv_1422 sv_1426 sv_1428 sv_1430 sv_1432 sv_1436 sv_1438 sv_1440 sv_1442 sv_1444 sv_1446 sv_1448 sv_1450))
                                                                                                                                                      sp_1449))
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
      (let ((sp_1451 (peg-ds:lit ctx pos "for" 3 #\f "'for'")))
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
                                    (let ((sp_1459 (peg-ds:lit1 ctx sp_1457 #\( "(" "'('")))
                                        (if sp_1459
                                            (let ((sv_1460 (parse-ctx-res-val ctx)))
                                              (let ((sp_1461 (c99ds-ws ctx env sp_1459)))
                                                  (if sp_1461
                                                      (let ((sv_1462 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1463 (or
                                                                  (c99ds-declaration ctx env sp_1461)
                                                                  (let ((sp_1465 (let ((opt_1467 (c99ds-expr ctx env sp_1461)))
                                                                            (if opt_1467
                                                                                opt_1467
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1461)))))
                                                                      (if sp_1465
                                                                          (let ((sv_1466 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1468 (peg-ds:lit1 ctx sp_1465 #\; ";" "';'")))
                                                                                (if sp_1468
                                                                                    (let ((sv_1469 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1470 (c99ds-ws ctx env sp_1468)))
                                                                                          (if sp_1470
                                                                                              (let ((sv_1471 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1466 sv_1469 sv_1471))
                                                                                                    sp_1470))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))))
                                                            (if sp_1463
                                                                (let ((sv_1464 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1472 (let ((opt_1474 (c99ds-expr ctx env sp_1463)))
                                                                            (if opt_1474
                                                                                opt_1474
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1463)))))
                                                                      (if sp_1472
                                                                          (let ((sv_1473 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1475 (peg-ds:lit1 ctx sp_1472 #\; ";" "';'")))
                                                                                (if sp_1475
                                                                                    (let ((sv_1476 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1477 (c99ds-ws ctx env sp_1475)))
                                                                                          (if sp_1477
                                                                                              (let ((sv_1478 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1479 (let ((opt_1481 (c99ds-expr ctx env sp_1477)))
                                                                                                          (if opt_1481
                                                                                                              opt_1481
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1477)))))
                                                                                                    (if sp_1479
                                                                                                        (let ((sv_1480 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1482 (peg-ds:lit1 ctx sp_1479 #\) ")" "')'")))
                                                                                                              (if sp_1482
                                                                                                                  (let ((sv_1483 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1484 (c99ds-ws ctx env sp_1482)))
                                                                                                                        (if sp_1484
                                                                                                                            (let ((sv_1485 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1486 (c99ds-stmt ctx env sp_1484)))
                                                                                                                                  (if sp_1486
                                                                                                                                      (let ((sv_1487 (parse-ctx-res-val ctx)))
                                                                                                                                        (begin
                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1452 sv_1454 sv_1458 sv_1460 sv_1462 sv_1464 sv_1473 sv_1476 sv_1478 sv_1480 sv_1483 sv_1485 sv_1487))
                                                                                                                                            sp_1486))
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
      (if rdec_1488
          (c99ds-decorate-rule 'iteration_stmt ctx env pos rdec_1488 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: jump_stmt [memo]
(define (c99ds-jump_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'jump_stmt pos
    (lambda ()
      (let ((rdec_1544 (or
      (let ((sp_1489 (peg-ds:lit ctx pos "goto" 4 #\g "'goto'")))
          (if sp_1489
              (let ((sv_1490 (parse-ctx-res-val ctx)))
                (let ((sp_1491 (let ((serr_1493 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1494 (c99ds-ident_cont ctx env sp_1489)))
                            (parse-ctx-suppress-err?-set! ctx serr_1493)
                            (if pred_1494
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1489))))))
                    (if sp_1491
                        (let ((sv_1492 (parse-ctx-res-val ctx)))
                          (let ((sp_1495 (c99ds-ws ctx env sp_1491)))
                              (if sp_1495
                                  (let ((sv_1496 (parse-ctx-res-val ctx)))
                                    (let ((sp_1497 (c99ds-identifier ctx env sp_1495)))
                                        (if sp_1497
                                            (let ((sv_1498 (parse-ctx-res-val ctx)))
                                              (let ((sp_1499 (c99ds-ws ctx env sp_1497)))
                                                  (if sp_1499
                                                      (let ((sv_1500 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1501 (peg-ds:lit1 ctx sp_1499 #\; ";" "';'")))
                                                            (if sp_1501
                                                                (let ((sv_1502 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1503 (c99ds-ws ctx env sp_1501)))
                                                                      (if sp_1503
                                                                          (let ((sv_1504 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1490 sv_1492 sv_1496 sv_1498 sv_1500 sv_1502 sv_1504))
                                                                                sp_1503))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1505 (peg-ds:lit ctx pos "continue" 8 #\c "'continue'")))
          (if sp_1505
              (let ((sv_1506 (parse-ctx-res-val ctx)))
                (let ((sp_1507 (let ((serr_1509 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1510 (c99ds-ident_cont ctx env sp_1505)))
                            (parse-ctx-suppress-err?-set! ctx serr_1509)
                            (if pred_1510
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1505))))))
                    (if sp_1507
                        (let ((sv_1508 (parse-ctx-res-val ctx)))
                          (let ((sp_1511 (c99ds-ws ctx env sp_1507)))
                              (if sp_1511
                                  (let ((sv_1512 (parse-ctx-res-val ctx)))
                                    (let ((sp_1513 (peg-ds:lit1 ctx sp_1511 #\; ";" "';'")))
                                        (if sp_1513
                                            (let ((sv_1514 (parse-ctx-res-val ctx)))
                                              (let ((sp_1515 (c99ds-ws ctx env sp_1513)))
                                                  (if sp_1515
                                                      (let ((sv_1516 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1506 sv_1508 sv_1512 sv_1514 sv_1516))
                                                            sp_1515))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1517 (peg-ds:lit ctx pos "break" 5 #\b "'break'")))
          (if sp_1517
              (let ((sv_1518 (parse-ctx-res-val ctx)))
                (let ((sp_1519 (let ((serr_1521 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1522 (c99ds-ident_cont ctx env sp_1517)))
                            (parse-ctx-suppress-err?-set! ctx serr_1521)
                            (if pred_1522
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1517))))))
                    (if sp_1519
                        (let ((sv_1520 (parse-ctx-res-val ctx)))
                          (let ((sp_1523 (c99ds-ws ctx env sp_1519)))
                              (if sp_1523
                                  (let ((sv_1524 (parse-ctx-res-val ctx)))
                                    (let ((sp_1525 (peg-ds:lit1 ctx sp_1523 #\; ";" "';'")))
                                        (if sp_1525
                                            (let ((sv_1526 (parse-ctx-res-val ctx)))
                                              (let ((sp_1527 (c99ds-ws ctx env sp_1525)))
                                                  (if sp_1527
                                                      (let ((sv_1528 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1518 sv_1520 sv_1524 sv_1526 sv_1528))
                                                            sp_1527))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1529 (peg-ds:lit ctx pos "return" 6 #\r "'return'")))
          (if sp_1529
              (let ((sv_1530 (parse-ctx-res-val ctx)))
                (let ((sp_1531 (let ((serr_1533 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1534 (c99ds-ident_cont ctx env sp_1529)))
                            (parse-ctx-suppress-err?-set! ctx serr_1533)
                            (if pred_1534
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1529))))))
                    (if sp_1531
                        (let ((sv_1532 (parse-ctx-res-val ctx)))
                          (let ((sp_1535 (c99ds-ws ctx env sp_1531)))
                              (if sp_1535
                                  (let ((sv_1536 (parse-ctx-res-val ctx)))
                                    (let ((sp_1537 (let ((opt_1539 (c99ds-expr ctx env sp_1535)))
                                              (if opt_1539
                                                  opt_1539
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1535)))))
                                        (if sp_1537
                                            (let ((sv_1538 (parse-ctx-res-val ctx)))
                                              (let ((sp_1540 (peg-ds:lit1 ctx sp_1537 #\; ";" "';'")))
                                                  (if sp_1540
                                                      (let ((sv_1541 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1542 (c99ds-ws ctx env sp_1540)))
                                                            (if sp_1542
                                                                (let ((sv_1543 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1530 sv_1532 sv_1536 sv_1538 sv_1541 sv_1543))
                                                                      sp_1542))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1544
          (c99ds-decorate-rule 'jump_stmt ctx env pos rdec_1544 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: expr [bare]
(define (c99ds-expr ctx env pos)
  (c99ds-override-expr ctx env pos))

;;; Rule: assignment_expr [bare]
(define (c99ds-assignment_expr ctx env pos)
  (c99ds-override-assignment-expr ctx env pos))

;;; Rule: assignment_operator [bare]
(define (c99ds-assignment_operator ctx env pos)
  (let ((rdec_1551 (or
      (let ((sp_1545 (peg-ds:lit1 ctx pos #\= "=" "'='")))
          (if sp_1545
              (let ((sv_1546 (parse-ctx-res-val ctx)))
                (let ((sp_1547 (let ((serr_1549 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1550 (peg-ds:lit1 ctx sp_1545 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1549)
                            (if pred_1550
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1545))))))
                    (if sp_1547
                        (let ((sv_1548 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1546 sv_1548))
                              sp_1547))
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
      (if rdec_1551
          (c99ds-decorate-rule 'assignment_operator ctx env pos rdec_1551 (parse-ctx-res-val ctx))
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
      (let ((rdec_1562 (let ((sp_1552 (c99ds-identifier ctx env pos)))
      (if sp_1552
          (let ((sv_1553 (parse-ctx-res-val ctx)))
            (let ((sp_1554 (c99ds-ws ctx env sp_1552)))
                (if sp_1554
                    (let ((sv_1555 (parse-ctx-res-val ctx)))
                      (let ((sp_1556 (let rloop_1558 ((rcur_1559 sp_1554) (racc_1560 '()))
                                (let ((rnext_1561 (c99ds-offsetof_designator_suffix ctx env rcur_1559)))
                                  (if (and rnext_1561 (> rnext_1561 rcur_1559))
                                      (rloop_1558 rnext_1561 (cons (parse-ctx-res-val ctx) racc_1560))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1560)) rcur_1559))))))
                          (if sp_1556
                              (let ((sv_1557 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1553 sv_1555 sv_1557))
                                    sp_1556))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1562
          (c99ds-decorate-rule 'offsetof_member_designator ctx env pos rdec_1562 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: offsetof_designator_suffix [bare]
(define (c99ds-offsetof_designator_suffix ctx env pos)
  (let ((rdec_1581 (or
      (let ((sp_1563 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1563
              (let ((sv_1564 (parse-ctx-res-val ctx)))
                (let ((sp_1565 (c99ds-ws ctx env sp_1563)))
                    (if sp_1565
                        (let ((sv_1566 (parse-ctx-res-val ctx)))
                          (let ((sp_1567 (c99ds-identifier ctx env sp_1565)))
                              (if sp_1567
                                  (let ((sv_1568 (parse-ctx-res-val ctx)))
                                    (let ((sp_1569 (c99ds-ws ctx env sp_1567)))
                                        (if sp_1569
                                            (let ((sv_1570 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1564 sv_1566 sv_1568 sv_1570))
                                                  sp_1569))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1571 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1571
              (let ((sv_1572 (parse-ctx-res-val ctx)))
                (let ((sp_1573 (c99ds-ws ctx env sp_1571)))
                    (if sp_1573
                        (let ((sv_1574 (parse-ctx-res-val ctx)))
                          (let ((sp_1575 (c99ds-constant_expr ctx env sp_1573)))
                              (if sp_1575
                                  (let ((sv_1576 (parse-ctx-res-val ctx)))
                                    (let ((sp_1577 (peg-ds:lit1 ctx sp_1575 #\] "]" "']'")))
                                        (if sp_1577
                                            (let ((sv_1578 (parse-ctx-res-val ctx)))
                                              (let ((sp_1579 (c99ds-ws ctx env sp_1577)))
                                                  (if sp_1579
                                                      (let ((sv_1580 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1572 sv_1574 sv_1576 sv_1578 sv_1580))
                                                            sp_1579))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1581
          (c99ds-decorate-rule 'offsetof_designator_suffix ctx env pos rdec_1581 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: unary_operator [bare]
(define (c99ds-unary_operator ctx env pos)
  (let ((rdec_1606 (or
      (let ((sp_1582 (peg-ds:lit1 ctx pos #\& "&" "'&'")))
          (if sp_1582
              (let ((sv_1583 (parse-ctx-res-val ctx)))
                (let ((sp_1584 (let ((serr_1586 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1587 (peg-ds:lit1 ctx sp_1582 #\& "&" "'&'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1586)
                            (if pred_1587
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1582))))))
                    (if sp_1584
                        (let ((sv_1585 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1583 sv_1585))
                              sp_1584))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\* "*" "'*'")
      (let ((sp_1588 (peg-ds:lit1 ctx pos #\+ "+" "'+'")))
          (if sp_1588
              (let ((sv_1589 (parse-ctx-res-val ctx)))
                (let ((sp_1590 (let ((serr_1592 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1593 (peg-ds:lit1 ctx sp_1588 #\+ "+" "'+'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1592)
                            (if pred_1593
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1588))))))
                    (if sp_1590
                        (let ((sv_1591 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1589 sv_1591))
                              sp_1590))
                        #f)))
              #f))
      (let ((sp_1594 (peg-ds:lit1 ctx pos #\- "-" "'-'")))
          (if sp_1594
              (let ((sv_1595 (parse-ctx-res-val ctx)))
                (let ((sp_1596 (let ((serr_1598 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1599 (peg-ds:lit1 ctx sp_1594 #\- "-" "'-'")))
                            (parse-ctx-suppress-err?-set! ctx serr_1598)
                            (if pred_1599
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1594))))))
                    (if sp_1596
                        (let ((sv_1597 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1595 sv_1597))
                              sp_1596))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\~ "~" "'~'")
      (let ((sp_1600 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
          (if sp_1600
              (let ((sv_1601 (parse-ctx-res-val ctx)))
                (let ((sp_1602 (let ((serr_1604 (parse-ctx-suppress-err? ctx)))
                          (parse-ctx-suppress-err?-set! ctx #t)
                          (let ((pred_1605 (peg-ds:lit1 ctx sp_1600 #\= "=" "'='")))
                            (parse-ctx-suppress-err?-set! ctx serr_1604)
                            (if pred_1605
                                #f
                                (begin (parse-ctx-res-val-set! ctx #t) sp_1600))))))
                    (if sp_1602
                        (let ((sv_1603 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1601 sv_1603))
                              sp_1602))
                        #f)))
              #f)))))
      (if rdec_1606
          (c99ds-decorate-rule 'unary_operator ctx env pos rdec_1606 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: postfix_expr [bare]
(define (c99ds-postfix_expr ctx env pos)
  (c99ds-override-postfix-expr ctx env pos))

;;; Rule: argument_expr_list [bare]
(define (c99ds-argument_expr_list ctx env pos)
  (c99ds-override-argument-expr-list ctx env pos))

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
      (let ((sp_1607 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1607
              (let ((sv_1608 (parse-ctx-res-val ctx)))
                (let ((sp_1609 (let rloop_1611 ((rcur_1612 sp_1607) (racc_1613 '()))
                          (let ((rnext_1614 (peg-ds:char-class ctx rcur_1612 *c99ds-cc-2* "[0-9a-fA-F]")))
                            (if (and rnext_1614 (> rnext_1614 rcur_1612))
                                (rloop_1611 rnext_1614 (cons (parse-ctx-res-val ctx) racc_1613))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1613)) rcur_1612))))))
                    (if sp_1609
                        (let ((sv_1610 (parse-ctx-res-val ctx)))
                          (let ((sp_1615 (peg-ds:lit1 ctx sp_1609 #\. "." "'.'")))
                              (if sp_1615
                                  (let ((sv_1616 (parse-ctx-res-val ctx)))
                                    (let ((sp_1617 (let ((rp1_1623 (peg-ds:char-class ctx sp_1615 *c99ds-cc-2* "[0-9a-fA-F]")))
                                              (if rp1_1623
                                                  (let ((rv1_1624 (parse-ctx-res-val ctx)))
                                                    (if (<= rp1_1623 sp_1615)
                                                        (begin (parse-ctx-res-val-set! ctx (list rv1_1624)) rp1_1623)
                                                        (let rloop_1619 ((rcur_1620 rp1_1623) (racc_1621 (list rv1_1624)))
                                                          (let ((rnext_1622 (peg-ds:char-class ctx rcur_1620 *c99ds-cc-2* "[0-9a-fA-F]")))
                                                            (if (and rnext_1622 (> rnext_1622 rcur_1620))
                                                                (rloop_1619 rnext_1622 (cons (parse-ctx-res-val ctx) racc_1621))
                                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1621)) rcur_1620))))))
                                                  #f))))
                                        (if sp_1617
                                            (let ((sv_1618 (parse-ctx-res-val ctx)))
                                              (let ((sp_1625 (c99ds-binary_exponent ctx env sp_1617)))
                                                  (if sp_1625
                                                      (let ((sv_1626 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1627 (let ((opt_1629 (c99ds-float_suffix ctx env sp_1625)))
                                                                  (if opt_1629
                                                                      opt_1629
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1625)))))
                                                            (if sp_1627
                                                                (let ((sv_1628 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1630 (let ((serr_1632 (parse-ctx-suppress-err? ctx)))
                                                                            (parse-ctx-suppress-err?-set! ctx #t)
                                                                            (let ((pred_1633 (c99ds-ident_cont ctx env sp_1627)))
                                                                              (parse-ctx-suppress-err?-set! ctx serr_1632)
                                                                              (if pred_1633
                                                                                  #f
                                                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1627))))))
                                                                      (if sp_1630
                                                                          (let ((sv_1631 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1608 sv_1610 sv_1616 sv_1618 sv_1626 sv_1628 sv_1631))
                                                                                sp_1630))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1634 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1634
              (let ((sv_1635 (parse-ctx-res-val ctx)))
                (let ((sp_1636 (let ((rp1_1642 (peg-ds:char-class ctx sp_1634 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1642
                              (let ((rv1_1643 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1642 sp_1634)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1643)) rp1_1642)
                                    (let rloop_1638 ((rcur_1639 rp1_1642) (racc_1640 (list rv1_1643)))
                                      (let ((rnext_1641 (peg-ds:char-class ctx rcur_1639 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1641 (> rnext_1641 rcur_1639))
                                            (rloop_1638 rnext_1641 (cons (parse-ctx-res-val ctx) racc_1640))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1640)) rcur_1639))))))
                              #f))))
                    (if sp_1636
                        (let ((sv_1637 (parse-ctx-res-val ctx)))
                          (let ((sp_1644 (let ((opt_1646 (peg-ds:lit1 ctx sp_1636 #\. "." "'.'")))
                                    (if opt_1646
                                        opt_1646
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1636)))))
                              (if sp_1644
                                  (let ((sv_1645 (parse-ctx-res-val ctx)))
                                    (let ((sp_1647 (c99ds-binary_exponent ctx env sp_1644)))
                                        (if sp_1647
                                            (let ((sv_1648 (parse-ctx-res-val ctx)))
                                              (let ((sp_1649 (let ((opt_1651 (c99ds-float_suffix ctx env sp_1647)))
                                                        (if opt_1651
                                                            opt_1651
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1647)))))
                                                  (if sp_1649
                                                      (let ((sv_1650 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1652 (let ((serr_1654 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1655 (c99ds-ident_cont ctx env sp_1649)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1654)
                                                                    (if pred_1655
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1649))))))
                                                            (if sp_1652
                                                                (let ((sv_1653 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1635 sv_1637 sv_1645 sv_1648 sv_1650 sv_1653))
                                                                      sp_1652))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1656 (let rloop_1658 ((rcur_1659 pos) (racc_1660 '()))
                (let ((rnext_1661 (peg-ds:char-class ctx rcur_1659 *c99ds-cc-3* "[0-9]")))
                  (if (and rnext_1661 (> rnext_1661 rcur_1659))
                      (rloop_1658 rnext_1661 (cons (parse-ctx-res-val ctx) racc_1660))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1660)) rcur_1659))))))
          (if sp_1656
              (let ((sv_1657 (parse-ctx-res-val ctx)))
                (let ((sp_1662 (peg-ds:lit1 ctx sp_1656 #\. "." "'.'")))
                    (if sp_1662
                        (let ((sv_1663 (parse-ctx-res-val ctx)))
                          (let ((sp_1664 (let ((rp1_1670 (peg-ds:char-class ctx sp_1662 *c99ds-cc-3* "[0-9]")))
                                    (if rp1_1670
                                        (let ((rv1_1671 (parse-ctx-res-val ctx)))
                                          (if (<= rp1_1670 sp_1662)
                                              (begin (parse-ctx-res-val-set! ctx (list rv1_1671)) rp1_1670)
                                              (let rloop_1666 ((rcur_1667 rp1_1670) (racc_1668 (list rv1_1671)))
                                                (let ((rnext_1669 (peg-ds:char-class ctx rcur_1667 *c99ds-cc-3* "[0-9]")))
                                                  (if (and rnext_1669 (> rnext_1669 rcur_1667))
                                                      (rloop_1666 rnext_1669 (cons (parse-ctx-res-val ctx) racc_1668))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1668)) rcur_1667))))))
                                        #f))))
                              (if sp_1664
                                  (let ((sv_1665 (parse-ctx-res-val ctx)))
                                    (let ((sp_1672 (let ((opt_1674 (c99ds-decimal_exponent ctx env sp_1664)))
                                              (if opt_1674
                                                  opt_1674
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1664)))))
                                        (if sp_1672
                                            (let ((sv_1673 (parse-ctx-res-val ctx)))
                                              (let ((sp_1675 (let ((opt_1677 (c99ds-float_suffix ctx env sp_1672)))
                                                        (if opt_1677
                                                            opt_1677
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1672)))))
                                                  (if sp_1675
                                                      (let ((sv_1676 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1678 (let ((serr_1680 (parse-ctx-suppress-err? ctx)))
                                                                  (parse-ctx-suppress-err?-set! ctx #t)
                                                                  (let ((pred_1681 (c99ds-ident_cont ctx env sp_1675)))
                                                                    (parse-ctx-suppress-err?-set! ctx serr_1680)
                                                                    (if pred_1681
                                                                        #f
                                                                        (begin (parse-ctx-res-val-set! ctx #t) sp_1675))))))
                                                            (if sp_1678
                                                                (let ((sv_1679 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1657 sv_1663 sv_1665 sv_1673 sv_1676 sv_1679))
                                                                      sp_1678))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1682 (let ((rp1_1688 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1688
                    (let ((rv1_1689 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1688 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1689)) rp1_1688)
                          (let rloop_1684 ((rcur_1685 rp1_1688) (racc_1686 (list rv1_1689)))
                            (let ((rnext_1687 (peg-ds:char-class ctx rcur_1685 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1687 (> rnext_1687 rcur_1685))
                                  (rloop_1684 rnext_1687 (cons (parse-ctx-res-val ctx) racc_1686))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1686)) rcur_1685))))))
                    #f))))
          (if sp_1682
              (let ((sv_1683 (parse-ctx-res-val ctx)))
                (let ((sp_1690 (peg-ds:lit1 ctx sp_1682 #\. "." "'.'")))
                    (if sp_1690
                        (let ((sv_1691 (parse-ctx-res-val ctx)))
                          (let ((sp_1692 (let ((opt_1694 (c99ds-decimal_exponent ctx env sp_1690)))
                                    (if opt_1694
                                        opt_1694
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1690)))))
                              (if sp_1692
                                  (let ((sv_1693 (parse-ctx-res-val ctx)))
                                    (let ((sp_1695 (let ((opt_1697 (c99ds-float_suffix ctx env sp_1692)))
                                              (if opt_1697
                                                  opt_1697
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1692)))))
                                        (if sp_1695
                                            (let ((sv_1696 (parse-ctx-res-val ctx)))
                                              (let ((sp_1698 (let ((serr_1700 (parse-ctx-suppress-err? ctx)))
                                                        (parse-ctx-suppress-err?-set! ctx #t)
                                                        (let ((pred_1701 (c99ds-ident_cont ctx env sp_1695)))
                                                          (parse-ctx-suppress-err?-set! ctx serr_1700)
                                                          (if pred_1701
                                                              #f
                                                              (begin (parse-ctx-res-val-set! ctx #t) sp_1695))))))
                                                  (if sp_1698
                                                      (let ((sv_1699 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1683 sv_1691 sv_1693 sv_1696 sv_1699))
                                                            sp_1698))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1702 (let ((rp1_1708 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1708
                    (let ((rv1_1709 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1708 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1709)) rp1_1708)
                          (let rloop_1704 ((rcur_1705 rp1_1708) (racc_1706 (list rv1_1709)))
                            (let ((rnext_1707 (peg-ds:char-class ctx rcur_1705 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1707 (> rnext_1707 rcur_1705))
                                  (rloop_1704 rnext_1707 (cons (parse-ctx-res-val ctx) racc_1706))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1706)) rcur_1705))))))
                    #f))))
          (if sp_1702
              (let ((sv_1703 (parse-ctx-res-val ctx)))
                (let ((sp_1710 (c99ds-decimal_exponent ctx env sp_1702)))
                    (if sp_1710
                        (let ((sv_1711 (parse-ctx-res-val ctx)))
                          (let ((sp_1712 (let ((opt_1714 (c99ds-float_suffix ctx env sp_1710)))
                                    (if opt_1714
                                        opt_1714
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1710)))))
                              (if sp_1712
                                  (let ((sv_1713 (parse-ctx-res-val ctx)))
                                    (let ((sp_1715 (let ((serr_1717 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1718 (c99ds-ident_cont ctx env sp_1712)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1717)
                                                (if pred_1718
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1712))))))
                                        (if sp_1715
                                            (let ((sv_1716 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1703 sv_1711 sv_1713 sv_1716))
                                                  sp_1715))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: decimal_exponent [bare]
(define (c99ds-decimal_exponent ctx env pos)
  (let ((sp_1719 (or
            (peg-ds:lit1 ctx pos #\e "e" "'e'")
            (peg-ds:lit1 ctx pos #\E "E" "'E'"))))
      (if sp_1719
          (let ((sv_1720 (parse-ctx-res-val ctx)))
            (let ((sp_1721 (let ((opt_1723 (or
                            (peg-ds:lit1 ctx sp_1719 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1719 #\- "-" "'-'"))))
                      (if opt_1723
                          opt_1723
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1719)))))
                (if sp_1721
                    (let ((sv_1722 (parse-ctx-res-val ctx)))
                      (let ((sp_1724 (let ((rp1_1730 (peg-ds:char-class ctx sp_1721 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1730
                                    (let ((rv1_1731 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1730 sp_1721)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1731)) rp1_1730)
                                          (let rloop_1726 ((rcur_1727 rp1_1730) (racc_1728 (list rv1_1731)))
                                            (let ((rnext_1729 (peg-ds:char-class ctx rcur_1727 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1729 (> rnext_1729 rcur_1727))
                                                  (rloop_1726 rnext_1729 (cons (parse-ctx-res-val ctx) racc_1728))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1728)) rcur_1727))))))
                                    #f))))
                          (if sp_1724
                              (let ((sv_1725 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1720 sv_1722 sv_1725))
                                    sp_1724))
                              #f)))
                    #f)))
          #f)))

;;; Rule: binary_exponent [bare]
(define (c99ds-binary_exponent ctx env pos)
  (let ((sp_1732 (or
            (peg-ds:lit1 ctx pos #\p "p" "'p'")
            (peg-ds:lit1 ctx pos #\P "P" "'P'"))))
      (if sp_1732
          (let ((sv_1733 (parse-ctx-res-val ctx)))
            (let ((sp_1734 (let ((opt_1736 (or
                            (peg-ds:lit1 ctx sp_1732 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1732 #\- "-" "'-'"))))
                      (if opt_1736
                          opt_1736
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1732)))))
                (if sp_1734
                    (let ((sv_1735 (parse-ctx-res-val ctx)))
                      (let ((sp_1737 (let ((rp1_1743 (peg-ds:char-class ctx sp_1734 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1743
                                    (let ((rv1_1744 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1743 sp_1734)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1744)) rp1_1743)
                                          (let rloop_1739 ((rcur_1740 rp1_1743) (racc_1741 (list rv1_1744)))
                                            (let ((rnext_1742 (peg-ds:char-class ctx rcur_1740 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1742 (> rnext_1742 rcur_1740))
                                                  (rloop_1739 rnext_1742 (cons (parse-ctx-res-val ctx) racc_1741))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1741)) rcur_1740))))))
                                    #f))))
                          (if sp_1737
                              (let ((sv_1738 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1733 sv_1735 sv_1738))
                                    sp_1737))
                              #f)))
                    #f)))
          #f)))

;;; Rule: float_suffix [bare]
(define (c99ds-float_suffix ctx env pos)
  (or
      (let ((sp_1745 (or
                (peg-ds:lit1 ctx pos #\f "f" "'f'")
                (peg-ds:lit1 ctx pos #\F "F" "'F'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1745
              (let ((sv_1746 (parse-ctx-res-val ctx)))
                (let ((sp_1747 (let ((opt_1749 (or
                                (peg-ds:lit1 ctx sp_1745 #\i "i" "'i'")
                                (peg-ds:lit1 ctx sp_1745 #\I "I" "'I'")
                                (peg-ds:lit1 ctx sp_1745 #\j "j" "'j'")
                                (peg-ds:lit1 ctx sp_1745 #\J "J" "'J'"))))
                          (if opt_1749
                              opt_1749
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1745)))))
                    (if sp_1747
                        (let ((sv_1748 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1746 sv_1748))
                              sp_1747))
                        #f)))
              #f))
      (let ((sp_1750 (or
                (peg-ds:lit1 ctx pos #\i "i" "'i'")
                (peg-ds:lit1 ctx pos #\I "I" "'I'")
                (peg-ds:lit1 ctx pos #\j "j" "'j'")
                (peg-ds:lit1 ctx pos #\J "J" "'J'"))))
          (if sp_1750
              (let ((sv_1751 (parse-ctx-res-val ctx)))
                (let ((sp_1752 (let ((opt_1754 (or
                                (peg-ds:lit1 ctx sp_1750 #\f "f" "'f'")
                                (peg-ds:lit1 ctx sp_1750 #\F "F" "'F'")
                                (peg-ds:lit1 ctx sp_1750 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1750 #\L "L" "'L'"))))
                          (if opt_1754
                              opt_1754
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1750)))))
                    (if sp_1752
                        (let ((sv_1753 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1751 sv_1753))
                              sp_1752))
                        #f)))
              #f))))

;;; Rule: integer_constant [bare]
(define (c99ds-integer_constant ctx env pos)
  (or
      (let ((sp_1755 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1755
              (let ((sv_1756 (parse-ctx-res-val ctx)))
                (let ((sp_1757 (let ((rp1_1763 (peg-ds:char-class ctx sp_1755 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1763
                              (let ((rv1_1764 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1763 sp_1755)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1764)) rp1_1763)
                                    (let rloop_1759 ((rcur_1760 rp1_1763) (racc_1761 (list rv1_1764)))
                                      (let ((rnext_1762 (peg-ds:char-class ctx rcur_1760 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1762 (> rnext_1762 rcur_1760))
                                            (rloop_1759 rnext_1762 (cons (parse-ctx-res-val ctx) racc_1761))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1761)) rcur_1760))))))
                              #f))))
                    (if sp_1757
                        (let ((sv_1758 (parse-ctx-res-val ctx)))
                          (let ((sp_1765 (let ((opt_1767 (c99ds-integer_suffix ctx env sp_1757)))
                                    (if opt_1767
                                        opt_1767
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1757)))))
                              (if sp_1765
                                  (let ((sv_1766 (parse-ctx-res-val ctx)))
                                    (let ((sp_1768 (let ((serr_1770 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1771 (c99ds-ident_cont ctx env sp_1765)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1770)
                                                (if pred_1771
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1765))))))
                                        (if sp_1768
                                            (let ((sv_1769 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1756 sv_1758 sv_1766 sv_1769))
                                                  sp_1768))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1772 (peg-ds:lit1 ctx pos #\0 "0" "'0'")))
          (if sp_1772
              (let ((sv_1773 (parse-ctx-res-val ctx)))
                (let ((sp_1774 (let rloop_1776 ((rcur_1777 sp_1772) (racc_1778 '()))
                          (let ((rnext_1779 (peg-ds:char-class ctx rcur_1777 *c99ds-cc-4* "[0-7]")))
                            (if (and rnext_1779 (> rnext_1779 rcur_1777))
                                (rloop_1776 rnext_1779 (cons (parse-ctx-res-val ctx) racc_1778))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1778)) rcur_1777))))))
                    (if sp_1774
                        (let ((sv_1775 (parse-ctx-res-val ctx)))
                          (let ((sp_1780 (let ((opt_1782 (c99ds-integer_suffix ctx env sp_1774)))
                                    (if opt_1782
                                        opt_1782
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1774)))))
                              (if sp_1780
                                  (let ((sv_1781 (parse-ctx-res-val ctx)))
                                    (let ((sp_1783 (let ((serr_1785 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1786 (c99ds-ident_cont ctx env sp_1780)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1785)
                                                (if pred_1786
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1780))))))
                                        (if sp_1783
                                            (let ((sv_1784 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1773 sv_1775 sv_1781 sv_1784))
                                                  sp_1783))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1787 (peg-ds:char-class ctx pos *c99ds-cc-5* "[1-9]")))
          (if sp_1787
              (let ((sv_1788 (parse-ctx-res-val ctx)))
                (let ((sp_1789 (let rloop_1791 ((rcur_1792 sp_1787) (racc_1793 '()))
                          (let ((rnext_1794 (peg-ds:char-class ctx rcur_1792 *c99ds-cc-3* "[0-9]")))
                            (if (and rnext_1794 (> rnext_1794 rcur_1792))
                                (rloop_1791 rnext_1794 (cons (parse-ctx-res-val ctx) racc_1793))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1793)) rcur_1792))))))
                    (if sp_1789
                        (let ((sv_1790 (parse-ctx-res-val ctx)))
                          (let ((sp_1795 (let ((opt_1797 (c99ds-integer_suffix ctx env sp_1789)))
                                    (if opt_1797
                                        opt_1797
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1789)))))
                              (if sp_1795
                                  (let ((sv_1796 (parse-ctx-res-val ctx)))
                                    (let ((sp_1798 (let ((serr_1800 (parse-ctx-suppress-err? ctx)))
                                              (parse-ctx-suppress-err?-set! ctx #t)
                                              (let ((pred_1801 (c99ds-ident_cont ctx env sp_1795)))
                                                (parse-ctx-suppress-err?-set! ctx serr_1800)
                                                (if pred_1801
                                                    #f
                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1795))))))
                                        (if sp_1798
                                            (let ((sv_1799 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1788 sv_1790 sv_1796 sv_1799))
                                                  sp_1798))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: integer_suffix [bare]
(define (c99ds-integer_suffix ctx env pos)
  (or
      (let ((sp_1802 (or
                (peg-ds:lit1 ctx pos #\u "u" "'u'")
                (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
          (if sp_1802
              (let ((sv_1803 (parse-ctx-res-val ctx)))
                (let ((sp_1804 (let ((opt_1806 (or
                                (peg-ds:lit ctx sp_1802 "ll" 2 #\l "'ll'")
                                (peg-ds:lit ctx sp_1802 "LL" 2 #\L "'LL'")
                                (peg-ds:lit1 ctx sp_1802 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1802 #\L "L" "'L'"))))
                          (if opt_1806
                              opt_1806
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1802)))))
                    (if sp_1804
                        (let ((sv_1805 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1803 sv_1805))
                              sp_1804))
                        #f)))
              #f))
      (let ((sp_1807 (or
                (peg-ds:lit ctx pos "ll" 2 #\l "'ll'")
                (peg-ds:lit ctx pos "LL" 2 #\L "'LL'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1807
              (let ((sv_1808 (parse-ctx-res-val ctx)))
                (let ((sp_1809 (let ((opt_1811 (or
                                (peg-ds:lit1 ctx sp_1807 #\u "u" "'u'")
                                (peg-ds:lit1 ctx sp_1807 #\U "U" "'U'"))))
                          (if opt_1811
                              opt_1811
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1807)))))
                    (if sp_1809
                        (let ((sv_1810 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1808 sv_1810))
                              sp_1809))
                        #f)))
              #f))))

;;; Rule: char_constant [bare]
(define (c99ds-char_constant ctx env pos)
  (let ((sp_1812 (let ((opt_1814 (peg-ds:lit1 ctx pos #\L "L" "'L'")))
            (if opt_1814
                opt_1814
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1812
          (let ((sv_1813 (parse-ctx-res-val ctx)))
            (let ((sp_1815 (peg-ds:lit1 ctx sp_1812 #\' "'" "'''")))
                (if sp_1815
                    (let ((sv_1816 (parse-ctx-res-val ctx)))
                      (let ((sp_1817 (let ((rp1_1823 (or
                                      (c99ds-escape_seq ctx env sp_1815)
                                      (peg-ds:char-class ctx sp_1815 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                (if rp1_1823
                                    (let ((rv1_1824 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1823 sp_1815)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1824)) rp1_1823)
                                          (let rloop_1819 ((rcur_1820 rp1_1823) (racc_1821 (list rv1_1824)))
                                            (let ((rnext_1822 (or
                                              (c99ds-escape_seq ctx env rcur_1820)
                                              (peg-ds:char-class ctx rcur_1820 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                              (if (and rnext_1822 (> rnext_1822 rcur_1820))
                                                  (rloop_1819 rnext_1822 (cons (parse-ctx-res-val ctx) racc_1821))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1821)) rcur_1820))))))
                                    #f))))
                          (if sp_1817
                              (let ((sv_1818 (parse-ctx-res-val ctx)))
                                (let ((sp_1825 (peg-ds:lit1 ctx sp_1817 #\' "'" "'''")))
                                    (if sp_1825
                                        (let ((sv_1826 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_1813 sv_1816 sv_1818 sv_1826))
                                              sp_1825))
                                        #f)))
                              #f)))
                    #f)))
          #f)))

;;; Rule: string_literal [bare]
(define (c99ds-string_literal ctx env pos)
  (c99ds-leaf-string-literal ctx env pos))

;;; Rule: escape_seq [bare]
(define (c99ds-escape_seq ctx env pos)
  (let ((sp_1827 (peg-ds:lit1 ctx pos #\\ "\\" "'\\'")))
      (if sp_1827
          (let ((sv_1828 (parse-ctx-res-val ctx)))
            (let ((sp_1829 (peg-ds:any-char ctx sp_1827)))
                (if sp_1829
                    (let ((sv_1830 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1828 sv_1830))
                          sp_1829))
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
      (let ((np_1831 (c99ds-char_constant ctx env pos)))
          (if np_1831
              (begin
                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                np_1831)
              #f))
      (let ((np_1832 (c99ds-string_literal ctx env pos)))
          (if np_1832
              (begin
                (parse-ctx-res-val-set! ctx (cons 'str (parse-ctx-res-val ctx)))
                np_1832)
              #f))
      (let ((np_1833 (c99ds-c99_keyword ctx env pos)))
          (if np_1833
              (begin
                (parse-ctx-res-val-set! ctx (cons 'kw (parse-ctx-res-val ctx)))
                np_1833)
              #f))
      (let ((np_1834 (c99ds-identifier ctx env pos)))
          (if np_1834
              (begin
                (parse-ctx-res-val-set! ctx (cons 'id (parse-ctx-res-val ctx)))
                np_1834)
              #f))
      (let ((np_1835 (c99ds-float_constant ctx env pos)))
          (if np_1835
              (begin
                (parse-ctx-res-val-set! ctx (cons 'flt (parse-ctx-res-val ctx)))
                np_1835)
              #f))
      (let ((np_1836 (c99ds-integer_constant ctx env pos)))
          (if np_1836
              (begin
                (parse-ctx-res-val-set! ctx (cons 'int (parse-ctx-res-val ctx)))
                np_1836)
              #f))
      (let ((np_1837 (c99ds-c99_punctuator ctx env pos)))
          (if np_1837
              (begin
                (parse-ctx-res-val-set! ctx (cons 'punct (parse-ctx-res-val ctx)))
                np_1837)
              #f))))

;;; Rule: ws [bare]
(define (c99ds-ws ctx env pos)
  (c99ds-leaf-ws ctx env pos))

;;; Rule: line_comment [bare]
(define (c99ds-line_comment ctx env pos)
  (let ((sp_1838 (peg-ds:lit ctx pos "//" 2 #\/ "'//'")))
      (if sp_1838
          (let ((sv_1839 (parse-ctx-res-val ctx)))
            (let ((sp_1840 (let rloop_1842 ((rcur_1843 sp_1838) (racc_1844 '()))
                      (let ((rnext_1845 (peg-ds:char-class ctx rcur_1843 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1845 (> rnext_1845 rcur_1843))
                            (rloop_1842 rnext_1845 (cons (parse-ctx-res-val ctx) racc_1844))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1844)) rcur_1843))))))
                (if sp_1840
                    (let ((sv_1841 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1839 sv_1841))
                          sp_1840))
                    #f)))
          #f)))

;;; Rule: block_comment [bare]
(define (c99ds-block_comment ctx env pos)
  (let ((sp_1846 (peg-ds:lit ctx pos "/*" 2 #\/ "'/*'")))
      (if sp_1846
          (let ((sv_1847 (parse-ctx-res-val ctx)))
            (let ((sp_1848 (let rloop_1850 ((rcur_1851 sp_1846) (racc_1852 '()))
                      (let ((rnext_1853 (let ((sp_1854 (let ((serr_1856 (parse-ctx-suppress-err? ctx)))
                                  (parse-ctx-suppress-err?-set! ctx #t)
                                  (let ((pred_1857 (peg-ds:lit ctx rcur_1851 "*/" 2 #\* "'*/'")))
                                    (parse-ctx-suppress-err?-set! ctx serr_1856)
                                    (if pred_1857
                                        #f
                                        (begin (parse-ctx-res-val-set! ctx #t) rcur_1851))))))
                            (if sp_1854
                                (let ((sv_1855 (parse-ctx-res-val ctx)))
                                  (let ((sp_1858 (peg-ds:any-char ctx sp_1854)))
                                      (if sp_1858
                                          (let ((sv_1859 (parse-ctx-res-val ctx)))
                                            (begin
                                                (parse-ctx-res-val-set! ctx (list sv_1855 sv_1859))
                                                sp_1858))
                                          #f)))
                                #f))))
                        (if (and rnext_1853 (> rnext_1853 rcur_1851))
                            (rloop_1850 rnext_1853 (cons (parse-ctx-res-val ctx) racc_1852))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1852)) rcur_1851))))))
                (if sp_1848
                    (let ((sv_1849 (parse-ctx-res-val ctx)))
                      (let ((sp_1860 (peg-ds:lit ctx sp_1848 "*/" 2 #\* "'*/'")))
                          (if sp_1860
                              (let ((sv_1861 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1847 sv_1849 sv_1861))
                                    sp_1860))
                              #f)))
                    #f)))
          #f)))

;;; Rule: pp_line [bare]
(define (c99ds-pp_line ctx env pos)
  (let ((sp_1862 (peg-ds:lit1 ctx pos #\# "#" "'#'")))
      (if sp_1862
          (let ((sv_1863 (parse-ctx-res-val ctx)))
            (let ((sp_1864 (let rloop_1866 ((rcur_1867 sp_1862) (racc_1868 '()))
                      (let ((rnext_1869 (peg-ds:char-class ctx rcur_1867 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1869 (> rnext_1869 rcur_1867))
                            (rloop_1866 rnext_1869 (cons (parse-ctx-res-val ctx) racc_1868))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1868)) rcur_1867))))))
                (if sp_1864
                    (let ((sv_1865 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1863 sv_1865))
                          sp_1864))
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
