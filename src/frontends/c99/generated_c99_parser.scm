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
      (let ((rdec_26 (let ((sp_5 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_5
          (let ((sv_6 (parse-ctx-res-val ctx)))
            (let ((sp_7 (let ((pred_9 (c99ds-ident_cont ctx env sp_5)))
                      (if pred_9
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_5)))))
                (if sp_7
                    (let ((sv_8 (parse-ctx-res-val ctx)))
                      (let ((sp_10 (c99ds-ws ctx env sp_7)))
                          (if sp_10
                              (let ((sv_11 (parse-ctx-res-val ctx)))
                                (let ((sp_12 (peg-ds:lit1 ctx sp_10 #\( "(" "'('")))
                                    (if sp_12
                                        (let ((sv_13 (parse-ctx-res-val ctx)))
                                          (let ((sp_14 (c99ds-ws ctx env sp_12)))
                                              (if sp_14
                                                  (let ((sv_15 (parse-ctx-res-val ctx)))
                                                    (let ((sp_16 (c99ds-asm_template ctx env sp_14)))
                                                        (if sp_16
                                                            (let ((sv_17 (parse-ctx-res-val ctx)))
                                                              (let ((sp_18 (peg-ds:lit1 ctx sp_16 #\) ")" "')'")))
                                                                  (if sp_18
                                                                      (let ((sv_19 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_20 (c99ds-ws ctx env sp_18)))
                                                                            (if sp_20
                                                                                (let ((sv_21 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_22 (peg-ds:lit1 ctx sp_20 #\; ";" "';'")))
                                                                                      (if sp_22
                                                                                          (let ((sv_23 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_24 (c99ds-ws ctx env sp_22)))
                                                                                                (if sp_24
                                                                                                    (let ((sv_25 (parse-ctx-res-val ctx)))
                                                                                                      (begin
                                                                                                          (parse-ctx-res-val-set! ctx (list sv_6 sv_8 sv_11 sv_13 sv_15 sv_17 sv_19 sv_21 sv_23 sv_25))
                                                                                                          sp_24))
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
      (if rdec_26
          (c99ds-decorate-rule 'top_asm_decl ctx env pos rdec_26 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: function_definition [bare]
(define (c99ds-function_definition ctx env pos)
  (c99ds-override-function-definition ctx env pos))

;;; Rule: declaration_list [memo]
(define (c99ds-declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'declaration_list pos
    (lambda ()
      (let ((rp1_31 (c99ds-declaration ctx env pos)))
      (if rp1_31
          (let ((rv1_32 (parse-ctx-res-val ctx)))
            (if (<= rp1_31 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_32)) rp1_31)
                (let rloop_27 ((rcur_28 rp1_31) (racc_29 (list rv1_32)))
                  (let ((rnext_30 (c99ds-declaration ctx env rcur_28)))
                    (if (and rnext_30 (> rnext_30 rcur_28))
                        (rloop_27 rnext_30 (cons (parse-ctx-res-val ctx) racc_29))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_29)) rcur_28))))))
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
      (let ((rdec_42 (let ((sp_33 (c99ds-explicit_declaration_specifiers ctx env pos)))
      (if sp_33
          (let ((sv_34 (parse-ctx-res-val ctx)))
            (let ((sp_35 (let ((opt_37 (c99ds-init_declarator_list ctx env sp_33)))
                      (if opt_37
                          opt_37
                          (begin (parse-ctx-res-val-set! ctx #f) sp_33)))))
                (if sp_35
                    (let ((sv_36 (parse-ctx-res-val ctx)))
                      (let ((sp_38 (peg-ds:lit1 ctx sp_35 #\; ";" "';'")))
                          (if sp_38
                              (let ((sv_39 (parse-ctx-res-val ctx)))
                                (let ((sp_40 (c99ds-ws ctx env sp_38)))
                                    (if sp_40
                                        (let ((sv_41 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_34 sv_36 sv_39 sv_41))
                                              sp_40))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_42
          (c99ds-decorate-rule 'explicit_declaration ctx env pos rdec_42 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration [memo]
(define (c99ds-typedef_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration pos
    (lambda ()
      (let ((rdec_51 (let ((sp_43 (c99ds-typedef_declaration_specifiers ctx env pos)))
      (if sp_43
          (let ((sv_44 (parse-ctx-res-val ctx)))
            (let ((sp_45 (c99ds-typedef_init_declarator_list ctx env sp_43)))
                (if sp_45
                    (let ((sv_46 (parse-ctx-res-val ctx)))
                      (let ((sp_47 (peg-ds:lit1 ctx sp_45 #\; ";" "';'")))
                          (if sp_47
                              (let ((sv_48 (parse-ctx-res-val ctx)))
                                (let ((sp_49 (c99ds-ws ctx env sp_47)))
                                    (if sp_49
                                        (let ((sv_50 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_44 sv_46 sv_48 sv_50))
                                              sp_49))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_51
          (c99ds-decorate-rule 'typedef_declaration ctx env pos rdec_51 (parse-ctx-res-val ctx))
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
      (let ((rdec_90 (let ((sp_52 (let rloop_54 ((rcur_55 pos) (racc_56 '()))
            (let ((rnext_57 (let ((sp_58 (c99ds-decl_prefix ctx env rcur_55)))
                  (if sp_58
                      (let ((sv_59 (parse-ctx-res-val ctx)))
                        (let ((sp_60 (c99ds-ws ctx env sp_58)))
                            (if sp_60
                                (let ((sv_61 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_59 sv_61))
                                      sp_60))
                                #f)))
                      #f))))
              (if (and rnext_57 (> rnext_57 rcur_55))
                  (rloop_54 rnext_57 (cons (parse-ctx-res-val ctx) racc_56))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_56)) rcur_55))))))
      (if sp_52
          (let ((sv_53 (parse-ctx-res-val ctx)))
            (let ((sp_62 (or
                      (let ((sp_64 (c99ds-builtin_type_specifier ctx env sp_52)))
                          (if sp_64
                              (let ((sv_65 (parse-ctx-res-val ctx)))
                                (let ((sp_66 (let rloop_68 ((rcur_69 sp_64) (racc_70 '()))
                                          (let ((rnext_71 (let ((sp_72 (c99ds-ws ctx env rcur_69)))
                                                (if sp_72
                                                    (let ((sv_73 (parse-ctx-res-val ctx)))
                                                      (let ((sp_74 (or
                                                                (c99ds-decl_prefix ctx env sp_72)
                                                                (c99ds-builtin_type_specifier ctx env sp_72))))
                                                          (if sp_74
                                                              (let ((sv_75 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_73 sv_75))
                                                                    sp_74))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_71 (> rnext_71 rcur_69))
                                                (rloop_68 rnext_71 (cons (parse-ctx-res-val ctx) racc_70))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_70)) rcur_69))))))
                                    (if sp_66
                                        (let ((sv_67 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_65 sv_67))
                                              sp_66))
                                        #f)))
                              #f))
                      (let ((sp_76 (or
                                (c99ds-aggregate_or_enum_specifier ctx env sp_52)
                                (c99ds-typeof_specifier ctx env sp_52)
                                (c99ds-atomic_type_specifier ctx env sp_52))))
                          (if sp_76
                              (let ((sv_77 (parse-ctx-res-val ctx)))
                                (let ((sp_78 (let rloop_80 ((rcur_81 sp_76) (racc_82 '()))
                                          (let ((rnext_83 (let ((sp_84 (c99ds-ws ctx env rcur_81)))
                                                (if sp_84
                                                    (let ((sv_85 (parse-ctx-res-val ctx)))
                                                      (let ((sp_86 (c99ds-decl_prefix ctx env sp_84)))
                                                          (if sp_86
                                                              (let ((sv_87 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_85 sv_87))
                                                                    sp_86))
                                                              #f)))
                                                    #f))))
                                            (if (and rnext_83 (> rnext_83 rcur_81))
                                                (rloop_80 rnext_83 (cons (parse-ctx-res-val ctx) racc_82))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_82)) rcur_81))))))
                                    (if sp_78
                                        (let ((sv_79 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_77 sv_79))
                                              sp_78))
                                        #f)))
                              #f)))))
                (if sp_62
                    (let ((sv_63 (parse-ctx-res-val ctx)))
                      (let ((sp_88 (c99ds-ws ctx env sp_62)))
                          (if sp_88
                              (let ((sv_89 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_53 sv_63 sv_89))
                                    sp_88))
                              #f)))
                    #f)))
          #f))))
      (if rdec_90
          (c99ds-decorate-rule 'explicit_declaration_specifiers ctx env pos rdec_90 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_declaration_specifiers [memo]
(define (c99ds-typedef_declaration_specifiers ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_declaration_specifiers pos
    (lambda ()
      (let ((rdec_115 (let ((sp_91 (let rloop_93 ((rcur_94 pos) (racc_95 '()))
            (let ((rnext_96 (let ((sp_97 (c99ds-decl_prefix ctx env rcur_94)))
                  (if sp_97
                      (let ((sv_98 (parse-ctx-res-val ctx)))
                        (let ((sp_99 (c99ds-ws ctx env sp_97)))
                            (if sp_99
                                (let ((sv_100 (parse-ctx-res-val ctx)))
                                  (begin
                                      (parse-ctx-res-val-set! ctx (list sv_98 sv_100))
                                      sp_99))
                                #f)))
                      #f))))
              (if (and rnext_96 (> rnext_96 rcur_94))
                  (rloop_93 rnext_96 (cons (parse-ctx-res-val ctx) racc_95))
                  (begin (parse-ctx-res-val-set! ctx (reverse racc_95)) rcur_94))))))
      (if sp_91
          (let ((sv_92 (parse-ctx-res-val ctx)))
            (let ((sp_101 (c99ds-typedef_name ctx env sp_91)))
                (if sp_101
                    (let ((sv_102 (parse-ctx-res-val ctx)))
                      (let ((sp_103 (let rloop_105 ((rcur_106 sp_101) (racc_107 '()))
                                (let ((rnext_108 (let ((sp_109 (c99ds-ws ctx env rcur_106)))
                                      (if sp_109
                                          (let ((sv_110 (parse-ctx-res-val ctx)))
                                            (let ((sp_111 (c99ds-decl_prefix ctx env sp_109)))
                                                (if sp_111
                                                    (let ((sv_112 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_110 sv_112))
                                                          sp_111))
                                                    #f)))
                                          #f))))
                                  (if (and rnext_108 (> rnext_108 rcur_106))
                                      (rloop_105 rnext_108 (cons (parse-ctx-res-val ctx) racc_107))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_107)) rcur_106))))))
                          (if sp_103
                              (let ((sv_104 (parse-ctx-res-val ctx)))
                                (let ((sp_113 (c99ds-ws ctx env sp_103)))
                                    (if sp_113
                                        (let ((sv_114 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_92 sv_102 sv_104 sv_114))
                                              sp_113))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_115
          (c99ds-decorate-rule 'typedef_declaration_specifiers ctx env pos rdec_115 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: decl_prefix [memo]
(define (c99ds-decl_prefix ctx env pos)
  (peg-ds:rule-memo ctx 'decl_prefix pos
    (lambda ()
      (or
      (c99ds-storage_class_specifier ctx env pos)
      (c99ds-type_qualifier ctx env pos)
      (c99ds-function_specifier ctx env pos)
      (let ((sp_116 (peg-ds:lit ctx pos "__extension__" 13 #\_ "'__extension__'")))
          (if sp_116
              (let ((sv_117 (parse-ctx-res-val ctx)))
                (let ((sp_118 (let ((pred_120 (c99ds-ident_cont ctx env sp_116)))
                          (if pred_120
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_116)))))
                    (if sp_118
                        (let ((sv_119 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_117 sv_119))
                              sp_118))
                        #f)))
              #f))
      (c99ds-gnu_attribute ctx env pos)))))

;;; Rule: typeof_specifier [memo]
(define (c99ds-typeof_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'typeof_specifier pos
    (lambda ()
      (let ((rdec_138 (let ((sp_121 (or
            (peg-ds:lit ctx pos "__typeof__" 10 #\_ "'__typeof__'")
            (peg-ds:lit ctx pos "__typeof" 8 #\_ "'__typeof'")
            (peg-ds:lit ctx pos "typeof" 6 #\t "'typeof'"))))
      (if sp_121
          (let ((sv_122 (parse-ctx-res-val ctx)))
            (let ((sp_123 (let ((pred_125 (c99ds-ident_cont ctx env sp_121)))
                      (if pred_125
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_121)))))
                (if sp_123
                    (let ((sv_124 (parse-ctx-res-val ctx)))
                      (let ((sp_126 (c99ds-ws ctx env sp_123)))
                          (if sp_126
                              (let ((sv_127 (parse-ctx-res-val ctx)))
                                (let ((sp_128 (peg-ds:lit1 ctx sp_126 #\( "(" "'('")))
                                    (if sp_128
                                        (let ((sv_129 (parse-ctx-res-val ctx)))
                                          (let ((sp_130 (c99ds-ws ctx env sp_128)))
                                              (if sp_130
                                                  (let ((sv_131 (parse-ctx-res-val ctx)))
                                                    (let ((sp_132 (or
                                                              (c99ds-type_name ctx env sp_130)
                                                              (c99ds-expr ctx env sp_130))))
                                                        (if sp_132
                                                            (let ((sv_133 (parse-ctx-res-val ctx)))
                                                              (let ((sp_134 (peg-ds:lit1 ctx sp_132 #\) ")" "')'")))
                                                                  (if sp_134
                                                                      (let ((sv_135 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_136 (c99ds-ws ctx env sp_134)))
                                                                            (if sp_136
                                                                                (let ((sv_137 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_122 sv_124 sv_127 sv_129 sv_131 sv_133 sv_135 sv_137))
                                                                                      sp_136))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_138
          (c99ds-decorate-rule 'typeof_specifier ctx env pos rdec_138 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: atomic_type_specifier [memo]
(define (c99ds-atomic_type_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'atomic_type_specifier pos
    (lambda ()
      (let ((rdec_156 (let ((sp_139 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
      (if sp_139
          (let ((sv_140 (parse-ctx-res-val ctx)))
            (let ((sp_141 (let ((pred_143 (c99ds-ident_cont ctx env sp_139)))
                      (if pred_143
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_139)))))
                (if sp_141
                    (let ((sv_142 (parse-ctx-res-val ctx)))
                      (let ((sp_144 (c99ds-ws ctx env sp_141)))
                          (if sp_144
                              (let ((sv_145 (parse-ctx-res-val ctx)))
                                (let ((sp_146 (peg-ds:lit1 ctx sp_144 #\( "(" "'('")))
                                    (if sp_146
                                        (let ((sv_147 (parse-ctx-res-val ctx)))
                                          (let ((sp_148 (c99ds-ws ctx env sp_146)))
                                              (if sp_148
                                                  (let ((sv_149 (parse-ctx-res-val ctx)))
                                                    (let ((sp_150 (c99ds-type_name ctx env sp_148)))
                                                        (if sp_150
                                                            (let ((sv_151 (parse-ctx-res-val ctx)))
                                                              (let ((sp_152 (peg-ds:lit1 ctx sp_150 #\) ")" "')'")))
                                                                  (if sp_152
                                                                      (let ((sv_153 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_154 (c99ds-ws ctx env sp_152)))
                                                                            (if sp_154
                                                                                (let ((sv_155 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_140 sv_142 sv_145 sv_147 sv_149 sv_151 sv_153 sv_155))
                                                                                      sp_154))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_156
          (c99ds-decorate-rule 'atomic_type_specifier ctx env pos rdec_156 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: gnu_attribute [memo]
(define (c99ds-gnu_attribute ctx env pos)
  (peg-ds:rule-memo ctx 'gnu_attribute pos
    (lambda ()
      (let ((rdec_183 (let ((sp_157 (or
            (peg-ds:lit ctx pos "__attribute__" 13 #\_ "'__attribute__'")
            (peg-ds:lit ctx pos "__attribute" 11 #\_ "'__attribute'"))))
      (if sp_157
          (let ((sv_158 (parse-ctx-res-val ctx)))
            (let ((sp_159 (let ((pred_161 (c99ds-ident_cont ctx env sp_157)))
                      (if pred_161
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_157)))))
                (if sp_159
                    (let ((sv_160 (parse-ctx-res-val ctx)))
                      (let ((sp_162 (c99ds-ws ctx env sp_159)))
                          (if sp_162
                              (let ((sv_163 (parse-ctx-res-val ctx)))
                                (let ((sp_164 (peg-ds:lit1 ctx sp_162 #\( "(" "'('")))
                                    (if sp_164
                                        (let ((sv_165 (parse-ctx-res-val ctx)))
                                          (let ((sp_166 (c99ds-ws ctx env sp_164)))
                                              (if sp_166
                                                  (let ((sv_167 (parse-ctx-res-val ctx)))
                                                    (let ((sp_168 (peg-ds:lit1 ctx sp_166 #\( "(" "'('")))
                                                        (if sp_168
                                                            (let ((sv_169 (parse-ctx-res-val ctx)))
                                                              (let ((sp_170 (c99ds-ws ctx env sp_168)))
                                                                  (if sp_170
                                                                      (let ((sv_171 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_172 (let ((opt_174 (c99ds-attr_arg_list ctx env sp_170)))
                                                                                  (if opt_174
                                                                                      opt_174
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_170)))))
                                                                            (if sp_172
                                                                                (let ((sv_173 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_175 (peg-ds:lit1 ctx sp_172 #\) ")" "')'")))
                                                                                      (if sp_175
                                                                                          (let ((sv_176 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_177 (c99ds-ws ctx env sp_175)))
                                                                                                (if sp_177
                                                                                                    (let ((sv_178 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_179 (peg-ds:lit1 ctx sp_177 #\) ")" "')'")))
                                                                                                          (if sp_179
                                                                                                              (let ((sv_180 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_181 (c99ds-ws ctx env sp_179)))
                                                                                                                    (if sp_181
                                                                                                                        (let ((sv_182 (parse-ctx-res-val ctx)))
                                                                                                                          (begin
                                                                                                                              (parse-ctx-res-val-set! ctx (list sv_158 sv_160 sv_163 sv_165 sv_167 sv_169 sv_171 sv_173 sv_176 sv_178 sv_180 sv_182))
                                                                                                                              sp_181))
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
      (if rdec_183
          (c99ds-decorate-rule 'gnu_attribute ctx env pos rdec_183 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg_list [memo]
(define (c99ds-attr_arg_list ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg_list pos
    (lambda ()
      (let ((rdec_200 (let ((sp_184 (let ((np_186 (c99ds-attr_arg ctx env pos)))
            (if np_186
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_186)
                #f))))
      (if sp_184
          (let ((sv_185 (parse-ctx-res-val ctx)))
            (let ((sp_187 (let ((np_189 (let rloop_190 ((rcur_191 sp_184) (racc_192 '()))
                            (let ((rnext_193 (let ((sp_194 (peg-ds:lit1 ctx rcur_191 #\, "," "','")))
                                  (if sp_194
                                      (let ((sv_195 (parse-ctx-res-val ctx)))
                                        (let ((sp_196 (c99ds-ws ctx env sp_194)))
                                            (if sp_196
                                                (let ((sv_197 (parse-ctx-res-val ctx)))
                                                  (let ((sp_198 (c99ds-attr_arg ctx env sp_196)))
                                                      (if sp_198
                                                          (let ((sv_199 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_195 sv_197 sv_199))
                                                                sp_198))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_193 (> rnext_193 rcur_191))
                                  (rloop_190 rnext_193 (cons (parse-ctx-res-val ctx) racc_192))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_192)) rcur_191))))))
                      (if np_189
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_189)
                          #f))))
                (if sp_187
                    (let ((sv_188 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_185 sv_188))
                          sp_187))
                    #f)))
          #f))))
      (if rdec_200
          (c99ds-decorate-rule 'attr_arg_list ctx env pos rdec_200 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_arg [memo]
(define (c99ds-attr_arg ctx env pos)
  (peg-ds:rule-memo ctx 'attr_arg pos
    (lambda ()
      (let ((rdec_207 (let ((rp1_205 (c99ds-attr_token ctx env pos)))
      (if rp1_205
          (let ((rv1_206 (parse-ctx-res-val ctx)))
            (if (<= rp1_205 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_206)) rp1_205)
                (let rloop_201 ((rcur_202 rp1_205) (racc_203 (list rv1_206)))
                  (let ((rnext_204 (c99ds-attr_token ctx env rcur_202)))
                    (if (and rnext_204 (> rnext_204 rcur_202))
                        (rloop_201 rnext_204 (cons (parse-ctx-res-val ctx) racc_203))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_203)) rcur_202))))))
          #f))))
      (if rdec_207
          (c99ds-decorate-rule 'attr_arg ctx env pos rdec_207 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: attr_token [memo]
(define (c99ds-attr_token ctx env pos)
  (peg-ds:rule-memo ctx 'attr_token pos
    (lambda ()
      (or
      (let ((sp_208 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_208
              (let ((sv_209 (parse-ctx-res-val ctx)))
                (let ((sp_210 (c99ds-ws ctx env sp_208)))
                    (if sp_210
                        (let ((sv_211 (parse-ctx-res-val ctx)))
                          (let ((sp_212 (let rloop_214 ((rcur_215 sp_210) (racc_216 '()))
                                    (let ((rnext_217 (c99ds-attr_balanced ctx env rcur_215)))
                                      (if (and rnext_217 (> rnext_217 rcur_215))
                                          (rloop_214 rnext_217 (cons (parse-ctx-res-val ctx) racc_216))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_216)) rcur_215))))))
                              (if sp_212
                                  (let ((sv_213 (parse-ctx-res-val ctx)))
                                    (let ((sp_218 (peg-ds:lit1 ctx sp_212 #\) ")" "')'")))
                                        (if sp_218
                                            (let ((sv_219 (parse-ctx-res-val ctx)))
                                              (let ((sp_220 (c99ds-ws ctx env sp_218)))
                                                  (if sp_220
                                                      (let ((sv_221 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_209 sv_211 sv_213 sv_219 sv_221))
                                                            sp_220))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_222 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_222
              (let ((sv_223 (parse-ctx-res-val ctx)))
                (let ((sp_224 (c99ds-ws ctx env sp_222)))
                    (if sp_224
                        (let ((sv_225 (parse-ctx-res-val ctx)))
                          (let ((sp_226 (let rloop_228 ((rcur_229 sp_224) (racc_230 '()))
                                    (let ((rnext_231 (c99ds-attr_balanced ctx env rcur_229)))
                                      (if (and rnext_231 (> rnext_231 rcur_229))
                                          (rloop_228 rnext_231 (cons (parse-ctx-res-val ctx) racc_230))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_230)) rcur_229))))))
                              (if sp_226
                                  (let ((sv_227 (parse-ctx-res-val ctx)))
                                    (let ((sp_232 (peg-ds:lit1 ctx sp_226 #\] "]" "']'")))
                                        (if sp_232
                                            (let ((sv_233 (parse-ctx-res-val ctx)))
                                              (let ((sp_234 (c99ds-ws ctx env sp_232)))
                                                  (if sp_234
                                                      (let ((sv_235 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_223 sv_225 sv_227 sv_233 sv_235))
                                                            sp_234))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_236 (c99ds-string_literal ctx env pos)))
          (if sp_236
              (let ((sv_237 (parse-ctx-res-val ctx)))
                (let ((sp_238 (c99ds-ws ctx env sp_236)))
                    (if sp_238
                        (let ((sv_239 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_237 sv_239))
                              sp_238))
                        #f)))
              #f))
      (let ((sp_240 (c99ds-constant ctx env pos)))
          (if sp_240
              (let ((sv_241 (parse-ctx-res-val ctx)))
                (let ((sp_242 (c99ds-ws ctx env sp_240)))
                    (if sp_242
                        (let ((sv_243 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_241 sv_243))
                              sp_242))
                        #f)))
              #f))
      (let ((sp_244 (c99ds-c99_keyword ctx env pos)))
          (if sp_244
              (let ((sv_245 (parse-ctx-res-val ctx)))
                (let ((sp_246 (c99ds-ws ctx env sp_244)))
                    (if sp_246
                        (let ((sv_247 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_245 sv_247))
                              sp_246))
                        #f)))
              #f))
      (let ((sp_248 (c99ds-identifier ctx env pos)))
          (if sp_248
              (let ((sv_249 (parse-ctx-res-val ctx)))
                (let ((sp_250 (c99ds-ws ctx env sp_248)))
                    (if sp_250
                        (let ((sv_251 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_249 sv_251))
                              sp_250))
                        #f)))
              #f))
      (let ((sp_252 (let ((pred_254 (or
                      (peg-ds:lit1 ctx pos #\( "(" "'('")
                      (peg-ds:lit1 ctx pos #\) ")" "')'")
                      (peg-ds:lit1 ctx pos #\[ "[" "'['")
                      (peg-ds:lit1 ctx pos #\] "]" "']'")
                      (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                      (peg-ds:lit1 ctx pos #\} "}" "'}'")
                      (peg-ds:lit1 ctx pos #\, "," "','"))))
                (if pred_254
                    #f
                    (begin (parse-ctx-res-val-set! ctx #t) pos)))))
          (if sp_252
              (let ((sv_253 (parse-ctx-res-val ctx)))
                (let ((sp_255 (c99ds-c99_punctuator ctx env sp_252)))
                    (if sp_255
                        (let ((sv_256 (parse-ctx-res-val ctx)))
                          (let ((sp_257 (c99ds-ws ctx env sp_255)))
                              (if sp_257
                                  (let ((sv_258 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_253 sv_256 sv_258))
                                        sp_257))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: attr_balanced [memo]
(define (c99ds-attr_balanced ctx env pos)
  (peg-ds:rule-memo ctx 'attr_balanced pos
    (lambda ()
      (or
      (let ((sp_259 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_259
              (let ((sv_260 (parse-ctx-res-val ctx)))
                (let ((sp_261 (c99ds-ws ctx env sp_259)))
                    (if sp_261
                        (let ((sv_262 (parse-ctx-res-val ctx)))
                          (let ((sp_263 (let rloop_265 ((rcur_266 sp_261) (racc_267 '()))
                                    (let ((rnext_268 (c99ds-attr_balanced ctx env rcur_266)))
                                      (if (and rnext_268 (> rnext_268 rcur_266))
                                          (rloop_265 rnext_268 (cons (parse-ctx-res-val ctx) racc_267))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_267)) rcur_266))))))
                              (if sp_263
                                  (let ((sv_264 (parse-ctx-res-val ctx)))
                                    (let ((sp_269 (peg-ds:lit1 ctx sp_263 #\) ")" "')'")))
                                        (if sp_269
                                            (let ((sv_270 (parse-ctx-res-val ctx)))
                                              (let ((sp_271 (c99ds-ws ctx env sp_269)))
                                                  (if sp_271
                                                      (let ((sv_272 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_260 sv_262 sv_264 sv_270 sv_272))
                                                            sp_271))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_273 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_273
              (let ((sv_274 (parse-ctx-res-val ctx)))
                (let ((sp_275 (c99ds-ws ctx env sp_273)))
                    (if sp_275
                        (let ((sv_276 (parse-ctx-res-val ctx)))
                          (let ((sp_277 (let rloop_279 ((rcur_280 sp_275) (racc_281 '()))
                                    (let ((rnext_282 (c99ds-attr_balanced ctx env rcur_280)))
                                      (if (and rnext_282 (> rnext_282 rcur_280))
                                          (rloop_279 rnext_282 (cons (parse-ctx-res-val ctx) racc_281))
                                          (begin (parse-ctx-res-val-set! ctx (reverse racc_281)) rcur_280))))))
                              (if sp_277
                                  (let ((sv_278 (parse-ctx-res-val ctx)))
                                    (let ((sp_283 (peg-ds:lit1 ctx sp_277 #\] "]" "']'")))
                                        (if sp_283
                                            (let ((sv_284 (parse-ctx-res-val ctx)))
                                              (let ((sp_285 (c99ds-ws ctx env sp_283)))
                                                  (if sp_285
                                                      (let ((sv_286 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_274 sv_276 sv_278 sv_284 sv_286))
                                                            sp_285))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_287 (c99ds-string_literal ctx env pos)))
          (if sp_287
              (let ((sv_288 (parse-ctx-res-val ctx)))
                (let ((sp_289 (c99ds-ws ctx env sp_287)))
                    (if sp_289
                        (let ((sv_290 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_288 sv_290))
                              sp_289))
                        #f)))
              #f))
      (let ((sp_291 (c99ds-constant ctx env pos)))
          (if sp_291
              (let ((sv_292 (parse-ctx-res-val ctx)))
                (let ((sp_293 (c99ds-ws ctx env sp_291)))
                    (if sp_293
                        (let ((sv_294 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_292 sv_294))
                              sp_293))
                        #f)))
              #f))
      (let ((sp_295 (c99ds-c99_keyword ctx env pos)))
          (if sp_295
              (let ((sv_296 (parse-ctx-res-val ctx)))
                (let ((sp_297 (c99ds-ws ctx env sp_295)))
                    (if sp_297
                        (let ((sv_298 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_296 sv_298))
                              sp_297))
                        #f)))
              #f))
      (let ((sp_299 (c99ds-identifier ctx env pos)))
          (if sp_299
              (let ((sv_300 (parse-ctx-res-val ctx)))
                (let ((sp_301 (c99ds-ws ctx env sp_299)))
                    (if sp_301
                        (let ((sv_302 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_300 sv_302))
                              sp_301))
                        #f)))
              #f))
      (let ((sp_303 (peg-ds:lit1 ctx pos #\, "," "','")))
          (if sp_303
              (let ((sv_304 (parse-ctx-res-val ctx)))
                (let ((sp_305 (c99ds-ws ctx env sp_303)))
                    (if sp_305
                        (let ((sv_306 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_304 sv_306))
                              sp_305))
                        #f)))
              #f))
      (let ((sp_307 (let ((pred_309 (or
                      (peg-ds:lit1 ctx pos #\( "(" "'('")
                      (peg-ds:lit1 ctx pos #\) ")" "')'")
                      (peg-ds:lit1 ctx pos #\[ "[" "'['")
                      (peg-ds:lit1 ctx pos #\] "]" "']'")
                      (peg-ds:lit1 ctx pos #\{ "{" "'{'")
                      (peg-ds:lit1 ctx pos #\} "}" "'}'")
                      (peg-ds:lit1 ctx pos #\, "," "','"))))
                (if pred_309
                    #f
                    (begin (parse-ctx-res-val-set! ctx #t) pos)))))
          (if sp_307
              (let ((sv_308 (parse-ctx-res-val ctx)))
                (let ((sp_310 (c99ds-c99_punctuator ctx env sp_307)))
                    (if sp_310
                        (let ((sv_311 (parse-ctx-res-val ctx)))
                          (let ((sp_312 (c99ds-ws ctx env sp_310)))
                              (if sp_312
                                  (let ((sv_313 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_308 sv_311 sv_313))
                                        sp_312))
                                  #f)))
                        #f)))
              #f))))))

;;; Rule: decl_asm_label [bare]
(define (c99ds-decl_asm_label ctx env pos)
  (let ((rdec_331 (let ((sp_314 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_314
          (let ((sv_315 (parse-ctx-res-val ctx)))
            (let ((sp_316 (let ((pred_318 (c99ds-ident_cont ctx env sp_314)))
                      (if pred_318
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_314)))))
                (if sp_316
                    (let ((sv_317 (parse-ctx-res-val ctx)))
                      (let ((sp_319 (c99ds-ws ctx env sp_316)))
                          (if sp_319
                              (let ((sv_320 (parse-ctx-res-val ctx)))
                                (let ((sp_321 (peg-ds:lit1 ctx sp_319 #\( "(" "'('")))
                                    (if sp_321
                                        (let ((sv_322 (parse-ctx-res-val ctx)))
                                          (let ((sp_323 (c99ds-ws ctx env sp_321)))
                                              (if sp_323
                                                  (let ((sv_324 (parse-ctx-res-val ctx)))
                                                    (let ((sp_325 (c99ds-asm_template ctx env sp_323)))
                                                        (if sp_325
                                                            (let ((sv_326 (parse-ctx-res-val ctx)))
                                                              (let ((sp_327 (peg-ds:lit1 ctx sp_325 #\) ")" "')'")))
                                                                  (if sp_327
                                                                      (let ((sv_328 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_329 (c99ds-ws ctx env sp_327)))
                                                                            (if sp_329
                                                                                (let ((sv_330 (parse-ctx-res-val ctx)))
                                                                                  (begin
                                                                                      (parse-ctx-res-val-set! ctx (list sv_315 sv_317 sv_320 sv_322 sv_324 sv_326 sv_328 sv_330))
                                                                                      sp_329))
                                                                                #f)))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_331
          (c99ds-decorate-rule 'decl_asm_label ctx env pos rdec_331 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: init_declarator_list [memo]
(define (c99ds-init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator_list pos
    (lambda ()
      (let ((rdec_348 (let ((sp_332 (let ((np_334 (c99ds-init_declarator ctx env pos)))
            (if np_334
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_334)
                #f))))
      (if sp_332
          (let ((sv_333 (parse-ctx-res-val ctx)))
            (let ((sp_335 (let ((np_337 (let rloop_338 ((rcur_339 sp_332) (racc_340 '()))
                            (let ((rnext_341 (let ((sp_342 (peg-ds:lit1 ctx rcur_339 #\, "," "','")))
                                  (if sp_342
                                      (let ((sv_343 (parse-ctx-res-val ctx)))
                                        (let ((sp_344 (c99ds-ws ctx env sp_342)))
                                            (if sp_344
                                                (let ((sv_345 (parse-ctx-res-val ctx)))
                                                  (let ((sp_346 (c99ds-init_declarator ctx env sp_344)))
                                                      (if sp_346
                                                          (let ((sv_347 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_343 sv_345 sv_347))
                                                                sp_346))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_341 (> rnext_341 rcur_339))
                                  (rloop_338 rnext_341 (cons (parse-ctx-res-val ctx) racc_340))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_340)) rcur_339))))))
                      (if np_337
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_337)
                          #f))))
                (if sp_335
                    (let ((sv_336 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_333 sv_336))
                          sp_335))
                    #f)))
          #f))))
      (if rdec_348
          (c99ds-decorate-rule 'init_declarator_list ctx env pos rdec_348 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator_list [memo]
(define (c99ds-typedef_init_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'typedef_init_declarator_list pos
    (lambda ()
      (let ((rdec_365 (let ((sp_349 (let ((np_351 (c99ds-typedef_init_declarator ctx env pos)))
            (if np_351
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_351)
                #f))))
      (if sp_349
          (let ((sv_350 (parse-ctx-res-val ctx)))
            (let ((sp_352 (let ((np_354 (let rloop_355 ((rcur_356 sp_349) (racc_357 '()))
                            (let ((rnext_358 (let ((sp_359 (peg-ds:lit1 ctx rcur_356 #\, "," "','")))
                                  (if sp_359
                                      (let ((sv_360 (parse-ctx-res-val ctx)))
                                        (let ((sp_361 (c99ds-ws ctx env sp_359)))
                                            (if sp_361
                                                (let ((sv_362 (parse-ctx-res-val ctx)))
                                                  (let ((sp_363 (c99ds-init_declarator ctx env sp_361)))
                                                      (if sp_363
                                                          (let ((sv_364 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_360 sv_362 sv_364))
                                                                sp_363))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_358 (> rnext_358 rcur_356))
                                  (rloop_355 rnext_358 (cons (parse-ctx-res-val ctx) racc_357))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_357)) rcur_356))))))
                      (if np_354
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_354)
                          #f))))
                (if sp_352
                    (let ((sv_353 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_350 sv_353))
                          sp_352))
                    #f)))
          #f))))
      (if rdec_365
          (c99ds-decorate-rule 'typedef_init_declarator_list ctx env pos rdec_365 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: init_declarator [memo]
(define (c99ds-init_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'init_declarator pos
    (lambda ()
      (let ((rdec_386 (let ((sp_366 (c99ds-declarator ctx env pos)))
      (if sp_366
          (let ((sv_367 (parse-ctx-res-val ctx)))
            (let ((sp_368 (let ((opt_370 (c99ds-decl_asm_label ctx env sp_366)))
                      (if opt_370
                          opt_370
                          (begin (parse-ctx-res-val-set! ctx #f) sp_366)))))
                (if sp_368
                    (let ((sv_369 (parse-ctx-res-val ctx)))
                      (let ((sp_371 (let rloop_373 ((rcur_374 sp_368) (racc_375 '()))
                                (let ((rnext_376 (c99ds-gnu_attribute ctx env rcur_374)))
                                  (if (and rnext_376 (> rnext_376 rcur_374))
                                      (rloop_373 rnext_376 (cons (parse-ctx-res-val ctx) racc_375))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_375)) rcur_374))))))
                          (if sp_371
                              (let ((sv_372 (parse-ctx-res-val ctx)))
                                (let ((sp_377 (let ((opt_379 (let ((sp_380 (peg-ds:lit1 ctx sp_371 #\= "=" "'='")))
                                                (if sp_380
                                                    (let ((sv_381 (parse-ctx-res-val ctx)))
                                                      (let ((sp_382 (c99ds-ws ctx env sp_380)))
                                                          (if sp_382
                                                              (let ((sv_383 (parse-ctx-res-val ctx)))
                                                                (let ((sp_384 (c99ds-initializer ctx env sp_382)))
                                                                    (if sp_384
                                                                        (let ((sv_385 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_381 sv_383 sv_385))
                                                                              sp_384))
                                                                        #f)))
                                                              #f)))
                                                    #f))))
                                          (if opt_379
                                              opt_379
                                              (begin (parse-ctx-res-val-set! ctx #f) sp_371)))))
                                    (if sp_377
                                        (let ((sv_378 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_367 sv_369 sv_372 sv_378))
                                              sp_377))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_386
          (c99ds-decorate-rule 'init_declarator ctx env pos rdec_386 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: typedef_init_declarator [bare]
(define (c99ds-typedef_init_declarator ctx env pos)
  (c99ds-override-typedef-init-declarator ctx env pos))

;;; Rule: storage_class_specifier [bare]
(define (c99ds-storage_class_specifier ctx env pos)
  (let ((rdec_392 (let ((sp_387 (or
            (peg-ds:lit ctx pos "typedef" 7 #\t "'typedef'")
            (peg-ds:lit ctx pos "extern" 6 #\e "'extern'")
            (peg-ds:lit ctx pos "static" 6 #\s "'static'")
            (peg-ds:lit ctx pos "auto" 4 #\a "'auto'")
            (peg-ds:lit ctx pos "register" 8 #\r "'register'"))))
      (if sp_387
          (let ((sv_388 (parse-ctx-res-val ctx)))
            (let ((sp_389 (let ((pred_391 (c99ds-ident_cont ctx env sp_387)))
                      (if pred_391
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_387)))))
                (if sp_389
                    (let ((sv_390 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_388 sv_390))
                          sp_389))
                    #f)))
          #f))))
      (if rdec_392
          (c99ds-decorate-rule 'storage_class_specifier ctx env pos rdec_392 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: builtin_type_specifier [bare]
(define (c99ds-builtin_type_specifier ctx env pos)
  (let ((rdec_398 (let ((sp_393 (or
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
      (if sp_393
          (let ((sv_394 (parse-ctx-res-val ctx)))
            (let ((sp_395 (let ((pred_397 (c99ds-ident_cont ctx env sp_393)))
                      (if pred_397
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_393)))))
                (if sp_395
                    (let ((sv_396 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_394 sv_396))
                          sp_395))
                    #f)))
          #f))))
      (if rdec_398
          (c99ds-decorate-rule 'builtin_type_specifier ctx env pos rdec_398 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: type_qualifier [bare]
(define (c99ds-type_qualifier ctx env pos)
  (let ((rdec_416 (or
      (let ((sp_399 (or
                (peg-ds:lit ctx pos "__const__" 9 #\_ "'__const__'")
                (peg-ds:lit ctx pos "__const" 7 #\_ "'__const'")
                (peg-ds:lit ctx pos "const" 5 #\c "'const'")
                (peg-ds:lit ctx pos "__restrict__" 12 #\_ "'__restrict__'")
                (peg-ds:lit ctx pos "__restrict" 10 #\_ "'__restrict'")
                (peg-ds:lit ctx pos "restrict" 8 #\r "'restrict'")
                (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
                (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
                (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'"))))
          (if sp_399
              (let ((sv_400 (parse-ctx-res-val ctx)))
                (let ((sp_401 (let ((pred_403 (c99ds-ident_cont ctx env sp_399)))
                          (if pred_403
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_399)))))
                    (if sp_401
                        (let ((sv_402 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_400 sv_402))
                              sp_401))
                        #f)))
              #f))
      (let ((sp_404 (peg-ds:lit ctx pos "_Atomic" 7 #\_ "'_Atomic'")))
          (if sp_404
              (let ((sv_405 (parse-ctx-res-val ctx)))
                (let ((sp_406 (let ((pred_408 (c99ds-ident_cont ctx env sp_404)))
                          (if pred_408
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_404)))))
                    (if sp_406
                        (let ((sv_407 (parse-ctx-res-val ctx)))
                          (let ((sp_409 (let ((pred_411 (let ((sp_412 (c99ds-ws ctx env sp_406)))
                                          (if sp_412
                                              (let ((sv_413 (parse-ctx-res-val ctx)))
                                                (let ((sp_414 (peg-ds:lit1 ctx sp_412 #\( "(" "'('")))
                                                    (if sp_414
                                                        (let ((sv_415 (parse-ctx-res-val ctx)))
                                                          (begin
                                                              (parse-ctx-res-val-set! ctx (list sv_413 sv_415))
                                                              sp_414))
                                                        #f)))
                                              #f))))
                                    (if pred_411
                                        #f
                                        (begin (parse-ctx-res-val-set! ctx #t) sp_406)))))
                              (if sp_409
                                  (let ((sv_410 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_405 sv_407 sv_410))
                                        sp_409))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_416
          (c99ds-decorate-rule 'type_qualifier ctx env pos rdec_416 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: function_specifier [bare]
(define (c99ds-function_specifier ctx env pos)
  (let ((rdec_422 (let ((sp_417 (or
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'"))))
      (if sp_417
          (let ((sv_418 (parse-ctx-res-val ctx)))
            (let ((sp_419 (let ((pred_421 (c99ds-ident_cont ctx env sp_417)))
                      (if pred_421
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_417)))))
                (if sp_419
                    (let ((sv_420 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_418 sv_420))
                          sp_419))
                    #f)))
          #f))))
      (if rdec_422
          (c99ds-decorate-rule 'function_specifier ctx env pos rdec_422 (parse-ctx-res-val ctx))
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
      (let ((rdec_453 (or
      (let ((sp_423 (c99ds-struct_or_union ctx env pos)))
          (if sp_423
              (let ((sv_424 (parse-ctx-res-val ctx)))
                (let ((sp_425 (c99ds-ws ctx env sp_423)))
                    (if sp_425
                        (let ((sv_426 (parse-ctx-res-val ctx)))
                          (let ((sp_427 (let ((opt_429 (c99ds-identifier ctx env sp_425)))
                                    (if opt_429
                                        opt_429
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_425)))))
                              (if sp_427
                                  (let ((sv_428 (parse-ctx-res-val ctx)))
                                    (let ((sp_430 (c99ds-ws ctx env sp_427)))
                                        (if sp_430
                                            (let ((sv_431 (parse-ctx-res-val ctx)))
                                              (let ((sp_432 (peg-ds:lit1 ctx sp_430 #\{ "{" "'{'")))
                                                  (if sp_432
                                                      (let ((sv_433 (parse-ctx-res-val ctx)))
                                                        (let ((sp_434 (c99ds-ws ctx env sp_432)))
                                                            (if sp_434
                                                                (let ((sv_435 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_436 (let ((opt_438 (c99ds-struct_declaration_list ctx env sp_434)))
                                                                            (if opt_438
                                                                                opt_438
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_434)))))
                                                                      (if sp_436
                                                                          (let ((sv_437 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_439 (c99ds-ws ctx env sp_436)))
                                                                                (if sp_439
                                                                                    (let ((sv_440 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_441 (peg-ds:lit1 ctx sp_439 #\} "}" "'}'")))
                                                                                          (if sp_441
                                                                                              (let ((sv_442 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_443 (c99ds-ws ctx env sp_441)))
                                                                                                    (if sp_443
                                                                                                        (let ((sv_444 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_424 sv_426 sv_428 sv_431 sv_433 sv_435 sv_437 sv_440 sv_442 sv_444))
                                                                                                              sp_443))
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
      (let ((sp_445 (c99ds-struct_or_union ctx env pos)))
          (if sp_445
              (let ((sv_446 (parse-ctx-res-val ctx)))
                (let ((sp_447 (c99ds-ws ctx env sp_445)))
                    (if sp_447
                        (let ((sv_448 (parse-ctx-res-val ctx)))
                          (let ((sp_449 (c99ds-identifier ctx env sp_447)))
                              (if sp_449
                                  (let ((sv_450 (parse-ctx-res-val ctx)))
                                    (let ((sp_451 (c99ds-ws ctx env sp_449)))
                                        (if sp_451
                                            (let ((sv_452 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_446 sv_448 sv_450 sv_452))
                                                  sp_451))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_453
          (c99ds-decorate-rule 'struct_or_union_specifier ctx env pos rdec_453 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_or_union [bare]
(define (c99ds-struct_or_union ctx env pos)
  (let ((rdec_459 (let ((sp_454 (or
            (peg-ds:lit ctx pos "struct" 6 #\s "'struct'")
            (peg-ds:lit ctx pos "union" 5 #\u "'union'"))))
      (if sp_454
          (let ((sv_455 (parse-ctx-res-val ctx)))
            (let ((sp_456 (let ((pred_458 (c99ds-ident_cont ctx env sp_454)))
                      (if pred_458
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_454)))))
                (if sp_456
                    (let ((sv_457 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_455 sv_457))
                          sp_456))
                    #f)))
          #f))))
      (if rdec_459
          (c99ds-decorate-rule 'struct_or_union ctx env pos rdec_459 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: struct_declaration_list [memo]
(define (c99ds-struct_declaration_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration_list pos
    (lambda ()
      (let ((rp1_464 (c99ds-struct_declaration ctx env pos)))
      (if rp1_464
          (let ((rv1_465 (parse-ctx-res-val ctx)))
            (if (<= rp1_464 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_465)) rp1_464)
                (let rloop_460 ((rcur_461 rp1_464) (racc_462 (list rv1_465)))
                  (let ((rnext_463 (c99ds-struct_declaration ctx env rcur_461)))
                    (if (and rnext_463 (> rnext_463 rcur_461))
                        (rloop_460 rnext_463 (cons (parse-ctx-res-val ctx) racc_462))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_462)) rcur_461))))))
          #f)))))

;;; Rule: struct_declaration [memo]
(define (c99ds-struct_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declaration pos
    (lambda ()
      (let ((rdec_475 (let ((sp_466 (c99ds-specifier_qualifier_list ctx env pos)))
      (if sp_466
          (let ((sv_467 (parse-ctx-res-val ctx)))
            (let ((sp_468 (let ((opt_470 (c99ds-struct_declarator_list ctx env sp_466)))
                      (if opt_470
                          opt_470
                          (begin (parse-ctx-res-val-set! ctx #f) sp_466)))))
                (if sp_468
                    (let ((sv_469 (parse-ctx-res-val ctx)))
                      (let ((sp_471 (peg-ds:lit1 ctx sp_468 #\; ";" "';'")))
                          (if sp_471
                              (let ((sv_472 (parse-ctx-res-val ctx)))
                                (let ((sp_473 (c99ds-ws ctx env sp_471)))
                                    (if sp_473
                                        (let ((sv_474 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_467 sv_469 sv_472 sv_474))
                                              sp_473))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_475
          (c99ds-decorate-rule 'struct_declaration ctx env pos rdec_475 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: specifier_qualifier_list [memo]
(define (c99ds-specifier_qualifier_list ctx env pos)
  (peg-ds:rule-memo ctx 'specifier_qualifier_list pos
    (lambda ()
      (let ((rdec_540 (or
      (let ((sp_476 (let rloop_478 ((rcur_479 pos) (racc_480 '()))
                (let ((rnext_481 (or
                      (let ((sp_482 (c99ds-type_qualifier ctx env rcur_479)))
                          (if sp_482
                              (let ((sv_483 (parse-ctx-res-val ctx)))
                                (let ((sp_484 (c99ds-ws ctx env sp_482)))
                                    (if sp_484
                                        (let ((sv_485 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_483 sv_485))
                                              sp_484))
                                        #f)))
                              #f))
                      (c99ds-gnu_attribute ctx env rcur_479))))
                  (if (and rnext_481 (> rnext_481 rcur_479))
                      (rloop_478 rnext_481 (cons (parse-ctx-res-val ctx) racc_480))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_480)) rcur_479))))))
          (if sp_476
              (let ((sv_477 (parse-ctx-res-val ctx)))
                (let ((sp_486 (or
                          (let ((sp_488 (c99ds-builtin_type_specifier ctx env sp_476)))
                              (if sp_488
                                  (let ((sv_489 (parse-ctx-res-val ctx)))
                                    (let ((sp_490 (let rloop_492 ((rcur_493 sp_488) (racc_494 '()))
                                              (let ((rnext_495 (let ((sp_496 (c99ds-ws ctx env rcur_493)))
                                                    (if sp_496
                                                        (let ((sv_497 (parse-ctx-res-val ctx)))
                                                          (let ((sp_498 (or
                                                                    (c99ds-type_qualifier ctx env sp_496)
                                                                    (c99ds-builtin_type_specifier ctx env sp_496)
                                                                    (c99ds-gnu_attribute ctx env sp_496))))
                                                              (if sp_498
                                                                  (let ((sv_499 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_497 sv_499))
                                                                        sp_498))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_495 (> rnext_495 rcur_493))
                                                    (rloop_492 rnext_495 (cons (parse-ctx-res-val ctx) racc_494))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_494)) rcur_493))))))
                                        (if sp_490
                                            (let ((sv_491 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_489 sv_491))
                                                  sp_490))
                                            #f)))
                                  #f))
                          (let ((sp_500 (or
                                    (c99ds-aggregate_or_enum_specifier ctx env sp_476)
                                    (c99ds-typeof_specifier ctx env sp_476)
                                    (c99ds-atomic_type_specifier ctx env sp_476))))
                              (if sp_500
                                  (let ((sv_501 (parse-ctx-res-val ctx)))
                                    (let ((sp_502 (let rloop_504 ((rcur_505 sp_500) (racc_506 '()))
                                              (let ((rnext_507 (let ((sp_508 (c99ds-ws ctx env rcur_505)))
                                                    (if sp_508
                                                        (let ((sv_509 (parse-ctx-res-val ctx)))
                                                          (let ((sp_510 (or
                                                                    (c99ds-type_qualifier ctx env sp_508)
                                                                    (c99ds-gnu_attribute ctx env sp_508))))
                                                              (if sp_510
                                                                  (let ((sv_511 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_509 sv_511))
                                                                        sp_510))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_507 (> rnext_507 rcur_505))
                                                    (rloop_504 rnext_507 (cons (parse-ctx-res-val ctx) racc_506))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_506)) rcur_505))))))
                                        (if sp_502
                                            (let ((sv_503 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_501 sv_503))
                                                  sp_502))
                                            #f)))
                                  #f))
                          (let ((sp_512 (c99ds-typedef_name ctx env sp_476)))
                              (if sp_512
                                  (let ((sv_513 (parse-ctx-res-val ctx)))
                                    (let ((sp_514 (let rloop_516 ((rcur_517 sp_512) (racc_518 '()))
                                              (let ((rnext_519 (let ((sp_520 (c99ds-ws ctx env rcur_517)))
                                                    (if sp_520
                                                        (let ((sv_521 (parse-ctx-res-val ctx)))
                                                          (let ((sp_522 (or
                                                                    (c99ds-type_qualifier ctx env sp_520)
                                                                    (c99ds-gnu_attribute ctx env sp_520))))
                                                              (if sp_522
                                                                  (let ((sv_523 (parse-ctx-res-val ctx)))
                                                                    (begin
                                                                        (parse-ctx-res-val-set! ctx (list sv_521 sv_523))
                                                                        sp_522))
                                                                  #f)))
                                                        #f))))
                                                (if (and rnext_519 (> rnext_519 rcur_517))
                                                    (rloop_516 rnext_519 (cons (parse-ctx-res-val ctx) racc_518))
                                                    (begin (parse-ctx-res-val-set! ctx (reverse racc_518)) rcur_517))))))
                                        (if sp_514
                                            (let ((sv_515 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_513 sv_515))
                                                  sp_514))
                                            #f)))
                                  #f)))))
                    (if sp_486
                        (let ((sv_487 (parse-ctx-res-val ctx)))
                          (let ((sp_524 (c99ds-ws ctx env sp_486)))
                              (if sp_524
                                  (let ((sv_525 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_477 sv_487 sv_525))
                                        sp_524))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_526 (or
                (c99ds-type_qualifier ctx env pos)
                (c99ds-gnu_attribute ctx env pos))))
          (if sp_526
              (let ((sv_527 (parse-ctx-res-val ctx)))
                (let ((sp_528 (let rloop_530 ((rcur_531 sp_526) (racc_532 '()))
                          (let ((rnext_533 (let ((sp_534 (c99ds-ws ctx env rcur_531)))
                                (if sp_534
                                    (let ((sv_535 (parse-ctx-res-val ctx)))
                                      (let ((sp_536 (or
                                                (c99ds-type_qualifier ctx env sp_534)
                                                (c99ds-gnu_attribute ctx env sp_534))))
                                          (if sp_536
                                              (let ((sv_537 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_535 sv_537))
                                                    sp_536))
                                              #f)))
                                    #f))))
                            (if (and rnext_533 (> rnext_533 rcur_531))
                                (rloop_530 rnext_533 (cons (parse-ctx-res-val ctx) racc_532))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_532)) rcur_531))))))
                    (if sp_528
                        (let ((sv_529 (parse-ctx-res-val ctx)))
                          (let ((sp_538 (c99ds-ws ctx env sp_528)))
                              (if sp_538
                                  (let ((sv_539 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_527 sv_529 sv_539))
                                        sp_538))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_540
          (c99ds-decorate-rule 'specifier_qualifier_list ctx env pos rdec_540 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator_list [memo]
(define (c99ds-struct_declarator_list ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator_list pos
    (lambda ()
      (let ((rdec_557 (let ((sp_541 (let ((np_543 (c99ds-struct_declarator ctx env pos)))
            (if np_543
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_543)
                #f))))
      (if sp_541
          (let ((sv_542 (parse-ctx-res-val ctx)))
            (let ((sp_544 (let ((np_546 (let rloop_547 ((rcur_548 sp_541) (racc_549 '()))
                            (let ((rnext_550 (let ((sp_551 (peg-ds:lit1 ctx rcur_548 #\, "," "','")))
                                  (if sp_551
                                      (let ((sv_552 (parse-ctx-res-val ctx)))
                                        (let ((sp_553 (c99ds-ws ctx env sp_551)))
                                            (if sp_553
                                                (let ((sv_554 (parse-ctx-res-val ctx)))
                                                  (let ((sp_555 (c99ds-struct_declarator ctx env sp_553)))
                                                      (if sp_555
                                                          (let ((sv_556 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_552 sv_554 sv_556))
                                                                sp_555))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_550 (> rnext_550 rcur_548))
                                  (rloop_547 rnext_550 (cons (parse-ctx-res-val ctx) racc_549))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_549)) rcur_548))))))
                      (if np_546
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_546)
                          #f))))
                (if sp_544
                    (let ((sv_545 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_542 sv_545))
                          sp_544))
                    #f)))
          #f))))
      (if rdec_557
          (c99ds-decorate-rule 'struct_declarator_list ctx env pos rdec_557 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: struct_declarator [memo]
(define (c99ds-struct_declarator ctx env pos)
  (peg-ds:rule-memo ctx 'struct_declarator pos
    (lambda ()
      (let ((rdec_581 (or
      (let ((sp_558 (let ((opt_560 (c99ds-declarator ctx env pos)))
                (if opt_560
                    opt_560
                    (begin (parse-ctx-res-val-set! ctx #f) pos)))))
          (if sp_558
              (let ((sv_559 (parse-ctx-res-val ctx)))
                (let ((sp_561 (peg-ds:lit1 ctx sp_558 #\: ":" "':'")))
                    (if sp_561
                        (let ((sv_562 (parse-ctx-res-val ctx)))
                          (let ((sp_563 (c99ds-ws ctx env sp_561)))
                              (if sp_563
                                  (let ((sv_564 (parse-ctx-res-val ctx)))
                                    (let ((sp_565 (c99ds-constant_expr ctx env sp_563)))
                                        (if sp_565
                                            (let ((sv_566 (parse-ctx-res-val ctx)))
                                              (let ((sp_567 (let rloop_569 ((rcur_570 sp_565) (racc_571 '()))
                                                        (let ((rnext_572 (c99ds-gnu_attribute ctx env rcur_570)))
                                                          (if (and rnext_572 (> rnext_572 rcur_570))
                                                              (rloop_569 rnext_572 (cons (parse-ctx-res-val ctx) racc_571))
                                                              (begin (parse-ctx-res-val-set! ctx (reverse racc_571)) rcur_570))))))
                                                  (if sp_567
                                                      (let ((sv_568 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_559 sv_562 sv_564 sv_566 sv_568))
                                                            sp_567))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_573 (c99ds-declarator ctx env pos)))
          (if sp_573
              (let ((sv_574 (parse-ctx-res-val ctx)))
                (let ((sp_575 (let rloop_577 ((rcur_578 sp_573) (racc_579 '()))
                          (let ((rnext_580 (c99ds-gnu_attribute ctx env rcur_578)))
                            (if (and rnext_580 (> rnext_580 rcur_578))
                                (rloop_577 rnext_580 (cons (parse-ctx-res-val ctx) racc_579))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_579)) rcur_578))))))
                    (if sp_575
                        (let ((sv_576 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_574 sv_576))
                              sp_575))
                        #f)))
              #f)))))
      (if rdec_581
          (c99ds-decorate-rule 'struct_declarator ctx env pos rdec_581 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enum_specifier [memo]
(define (c99ds-enum_specifier ctx env pos)
  (peg-ds:rule-memo ctx 'enum_specifier pos
    (lambda ()
      (let ((rdec_622 (or
      (let ((sp_582 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_582
              (let ((sv_583 (parse-ctx-res-val ctx)))
                (let ((sp_584 (let ((pred_586 (c99ds-ident_cont ctx env sp_582)))
                          (if pred_586
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_582)))))
                    (if sp_584
                        (let ((sv_585 (parse-ctx-res-val ctx)))
                          (let ((sp_587 (c99ds-ws ctx env sp_584)))
                              (if sp_587
                                  (let ((sv_588 (parse-ctx-res-val ctx)))
                                    (let ((sp_589 (let ((opt_591 (c99ds-identifier ctx env sp_587)))
                                              (if opt_591
                                                  opt_591
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_587)))))
                                        (if sp_589
                                            (let ((sv_590 (parse-ctx-res-val ctx)))
                                              (let ((sp_592 (c99ds-ws ctx env sp_589)))
                                                  (if sp_592
                                                      (let ((sv_593 (parse-ctx-res-val ctx)))
                                                        (let ((sp_594 (peg-ds:lit1 ctx sp_592 #\{ "{" "'{'")))
                                                            (if sp_594
                                                                (let ((sv_595 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_596 (c99ds-ws ctx env sp_594)))
                                                                      (if sp_596
                                                                          (let ((sv_597 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_598 (c99ds-enumerator_list ctx env sp_596)))
                                                                                (if sp_598
                                                                                    (let ((sv_599 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_600 (let ((opt_602 (let ((sp_603 (peg-ds:lit1 ctx sp_598 #\, "," "','")))
                                                                                                      (if sp_603
                                                                                                          (let ((sv_604 (parse-ctx-res-val ctx)))
                                                                                                            (let ((sp_605 (c99ds-ws ctx env sp_603)))
                                                                                                                (if sp_605
                                                                                                                    (let ((sv_606 (parse-ctx-res-val ctx)))
                                                                                                                      (begin
                                                                                                                          (parse-ctx-res-val-set! ctx (list sv_604 sv_606))
                                                                                                                          sp_605))
                                                                                                                    #f)))
                                                                                                          #f))))
                                                                                                (if opt_602
                                                                                                    opt_602
                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_598)))))
                                                                                          (if sp_600
                                                                                              (let ((sv_601 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_607 (peg-ds:lit1 ctx sp_600 #\} "}" "'}'")))
                                                                                                    (if sp_607
                                                                                                        (let ((sv_608 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_609 (c99ds-ws ctx env sp_607)))
                                                                                                              (if sp_609
                                                                                                                  (let ((sv_610 (parse-ctx-res-val ctx)))
                                                                                                                    (begin
                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_583 sv_585 sv_588 sv_590 sv_593 sv_595 sv_597 sv_599 sv_601 sv_608 sv_610))
                                                                                                                        sp_609))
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
      (let ((sp_611 (peg-ds:lit ctx pos "enum" 4 #\e "'enum'")))
          (if sp_611
              (let ((sv_612 (parse-ctx-res-val ctx)))
                (let ((sp_613 (let ((pred_615 (c99ds-ident_cont ctx env sp_611)))
                          (if pred_615
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_611)))))
                    (if sp_613
                        (let ((sv_614 (parse-ctx-res-val ctx)))
                          (let ((sp_616 (c99ds-ws ctx env sp_613)))
                              (if sp_616
                                  (let ((sv_617 (parse-ctx-res-val ctx)))
                                    (let ((sp_618 (c99ds-identifier ctx env sp_616)))
                                        (if sp_618
                                            (let ((sv_619 (parse-ctx-res-val ctx)))
                                              (let ((sp_620 (c99ds-ws ctx env sp_618)))
                                                  (if sp_620
                                                      (let ((sv_621 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_612 sv_614 sv_617 sv_619 sv_621))
                                                            sp_620))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_622
          (c99ds-decorate-rule 'enum_specifier ctx env pos rdec_622 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator_list [memo]
(define (c99ds-enumerator_list ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator_list pos
    (lambda ()
      (let ((rdec_642 (let ((sp_623 (let ((np_625 (c99ds-enumerator ctx env pos)))
            (if np_625
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_625)
                #f))))
      (if sp_623
          (let ((sv_624 (parse-ctx-res-val ctx)))
            (let ((sp_626 (let ((np_628 (let rloop_629 ((rcur_630 sp_623) (racc_631 '()))
                            (let ((rnext_632 (let ((sp_633 (peg-ds:lit1 ctx rcur_630 #\, "," "','")))
                                  (if sp_633
                                      (let ((sv_634 (parse-ctx-res-val ctx)))
                                        (let ((sp_635 (c99ds-ws ctx env sp_633)))
                                            (if sp_635
                                                (let ((sv_636 (parse-ctx-res-val ctx)))
                                                  (let ((sp_637 (let ((pred_639 (peg-ds:lit1 ctx sp_635 #\} "}" "'}'")))
                                                            (if pred_639
                                                                #f
                                                                (begin (parse-ctx-res-val-set! ctx #t) sp_635)))))
                                                      (if sp_637
                                                          (let ((sv_638 (parse-ctx-res-val ctx)))
                                                            (let ((sp_640 (c99ds-enumerator ctx env sp_637)))
                                                                (if sp_640
                                                                    (let ((sv_641 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_634 sv_636 sv_638 sv_641))
                                                                          sp_640))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_632 (> rnext_632 rcur_630))
                                  (rloop_629 rnext_632 (cons (parse-ctx-res-val ctx) racc_631))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_631)) rcur_630))))))
                      (if np_628
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_628)
                          #f))))
                (if sp_626
                    (let ((sv_627 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_624 sv_627))
                          sp_626))
                    #f)))
          #f))))
      (if rdec_642
          (c99ds-decorate-rule 'enumerator_list ctx env pos rdec_642 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumerator [memo]
(define (c99ds-enumerator ctx env pos)
  (peg-ds:rule-memo ctx 'enumerator pos
    (lambda ()
      (let ((rdec_654 (let ((sp_643 (c99ds-enumeration_constant ctx env pos)))
      (if sp_643
          (let ((sv_644 (parse-ctx-res-val ctx)))
            (let ((sp_645 (let ((opt_647 (let ((sp_648 (peg-ds:lit1 ctx sp_643 #\= "=" "'='")))
                            (if sp_648
                                (let ((sv_649 (parse-ctx-res-val ctx)))
                                  (let ((sp_650 (c99ds-ws ctx env sp_648)))
                                      (if sp_650
                                          (let ((sv_651 (parse-ctx-res-val ctx)))
                                            (let ((sp_652 (c99ds-constant_expr ctx env sp_650)))
                                                (if sp_652
                                                    (let ((sv_653 (parse-ctx-res-val ctx)))
                                                      (begin
                                                          (parse-ctx-res-val-set! ctx (list sv_649 sv_651 sv_653))
                                                          sp_652))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_647
                          opt_647
                          (begin (parse-ctx-res-val-set! ctx #f) sp_643)))))
                (if sp_645
                    (let ((sv_646 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_644 sv_646))
                          sp_645))
                    #f)))
          #f))))
      (if rdec_654
          (c99ds-decorate-rule 'enumerator ctx env pos rdec_654 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: enumeration_constant [bare]
(define (c99ds-enumeration_constant ctx env pos)
  (let ((sp_655 (c99ds-identifier ctx env pos)))
      (if sp_655
          (let ((sv_656 (parse-ctx-res-val ctx)))
            (let ((sp_657 (c99ds-ws ctx env sp_655)))
                (if sp_657
                    (let ((sv_658 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_656 sv_658))
                          sp_657))
                    #f)))
          #f)))

;;; Rule: typedef_name [bare]
(define (c99ds-typedef_name ctx env pos)
  (let ((rdec_659 (c99ds-identifier ctx env pos)))
      (if rdec_659
          (c99ds-decorate-rule 'typedef_name ctx env pos rdec_659 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: declarator [memo]
(define (c99ds-declarator ctx env pos)
  (peg-ds:rule-memo ctx 'declarator pos
    (lambda ()
      (let ((rdec_665 (let ((sp_660 (let ((opt_662 (c99ds-pointer ctx env pos)))
            (if opt_662
                opt_662
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_660
          (let ((sv_661 (parse-ctx-res-val ctx)))
            (let ((sp_663 (c99ds-direct_declarator ctx env sp_660)))
                (if sp_663
                    (let ((sv_664 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_661 sv_664))
                          sp_663))
                    #f)))
          #f))))
      (if rdec_665
          (c99ds-decorate-rule 'declarator ctx env pos rdec_665 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: direct_declarator [lr]
(define (c99ds-direct_declarator ctx env pos)
  (peg-ds:rule-lr ctx 'direct_declarator pos
    (lambda ()
      (let ((rdec_781 (or
      (let ((sp_666 (c99ds-direct_declarator ctx env pos)))
          (if sp_666
              (let ((sv_667 (parse-ctx-res-val ctx)))
                (let ((sp_668 (peg-ds:lit1 ctx sp_666 #\[ "[" "'['")))
                    (if sp_668
                        (let ((sv_669 (parse-ctx-res-val ctx)))
                          (let ((sp_670 (c99ds-ws ctx env sp_668)))
                              (if sp_670
                                  (let ((sv_671 (parse-ctx-res-val ctx)))
                                    (let ((sp_672 (peg-ds:lit ctx sp_670 "static" 6 #\s "'static'")))
                                        (if sp_672
                                            (let ((sv_673 (parse-ctx-res-val ctx)))
                                              (let ((sp_674 (let ((pred_676 (c99ds-ident_cont ctx env sp_672)))
                                                        (if pred_676
                                                            #f
                                                            (begin (parse-ctx-res-val-set! ctx #t) sp_672)))))
                                                  (if sp_674
                                                      (let ((sv_675 (parse-ctx-res-val ctx)))
                                                        (let ((sp_677 (c99ds-ws ctx env sp_674)))
                                                            (if sp_677
                                                                (let ((sv_678 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_679 (let ((opt_681 (c99ds-type_qualifier_list ctx env sp_677)))
                                                                            (if opt_681
                                                                                opt_681
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_677)))))
                                                                      (if sp_679
                                                                          (let ((sv_680 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_682 (c99ds-assignment_expr ctx env sp_679)))
                                                                                (if sp_682
                                                                                    (let ((sv_683 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_684 (peg-ds:lit1 ctx sp_682 #\] "]" "']'")))
                                                                                          (if sp_684
                                                                                              (let ((sv_685 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_686 (c99ds-ws ctx env sp_684)))
                                                                                                    (if sp_686
                                                                                                        (let ((sv_687 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_667 sv_669 sv_671 sv_673 sv_675 sv_678 sv_680 sv_683 sv_685 sv_687))
                                                                                                              sp_686))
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
      (let ((sp_688 (c99ds-direct_declarator ctx env pos)))
          (if sp_688
              (let ((sv_689 (parse-ctx-res-val ctx)))
                (let ((sp_690 (peg-ds:lit1 ctx sp_688 #\[ "[" "'['")))
                    (if sp_690
                        (let ((sv_691 (parse-ctx-res-val ctx)))
                          (let ((sp_692 (c99ds-ws ctx env sp_690)))
                              (if sp_692
                                  (let ((sv_693 (parse-ctx-res-val ctx)))
                                    (let ((sp_694 (c99ds-type_qualifier_list ctx env sp_692)))
                                        (if sp_694
                                            (let ((sv_695 (parse-ctx-res-val ctx)))
                                              (let ((sp_696 (peg-ds:lit ctx sp_694 "static" 6 #\s "'static'")))
                                                  (if sp_696
                                                      (let ((sv_697 (parse-ctx-res-val ctx)))
                                                        (let ((sp_698 (let ((pred_700 (c99ds-ident_cont ctx env sp_696)))
                                                                  (if pred_700
                                                                      #f
                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_696)))))
                                                            (if sp_698
                                                                (let ((sv_699 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_701 (c99ds-ws ctx env sp_698)))
                                                                      (if sp_701
                                                                          (let ((sv_702 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_703 (c99ds-assignment_expr ctx env sp_701)))
                                                                                (if sp_703
                                                                                    (let ((sv_704 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_705 (peg-ds:lit1 ctx sp_703 #\] "]" "']'")))
                                                                                          (if sp_705
                                                                                              (let ((sv_706 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_707 (c99ds-ws ctx env sp_705)))
                                                                                                    (if sp_707
                                                                                                        (let ((sv_708 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_689 sv_691 sv_693 sv_695 sv_697 sv_699 sv_702 sv_704 sv_706 sv_708))
                                                                                                              sp_707))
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
      (let ((sp_709 (c99ds-direct_declarator ctx env pos)))
          (if sp_709
              (let ((sv_710 (parse-ctx-res-val ctx)))
                (let ((sp_711 (peg-ds:lit1 ctx sp_709 #\[ "[" "'['")))
                    (if sp_711
                        (let ((sv_712 (parse-ctx-res-val ctx)))
                          (let ((sp_713 (c99ds-ws ctx env sp_711)))
                              (if sp_713
                                  (let ((sv_714 (parse-ctx-res-val ctx)))
                                    (let ((sp_715 (let ((opt_717 (c99ds-type_qualifier_list ctx env sp_713)))
                                              (if opt_717
                                                  opt_717
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_713)))))
                                        (if sp_715
                                            (let ((sv_716 (parse-ctx-res-val ctx)))
                                              (let ((sp_718 (peg-ds:lit1 ctx sp_715 #\* "*" "'*'")))
                                                  (if sp_718
                                                      (let ((sv_719 (parse-ctx-res-val ctx)))
                                                        (let ((sp_720 (c99ds-ws ctx env sp_718)))
                                                            (if sp_720
                                                                (let ((sv_721 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_722 (peg-ds:lit1 ctx sp_720 #\] "]" "']'")))
                                                                      (if sp_722
                                                                          (let ((sv_723 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_724 (c99ds-ws ctx env sp_722)))
                                                                                (if sp_724
                                                                                    (let ((sv_725 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_710 sv_712 sv_714 sv_716 sv_719 sv_721 sv_723 sv_725))
                                                                                          sp_724))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_726 (c99ds-direct_declarator ctx env pos)))
          (if sp_726
              (let ((sv_727 (parse-ctx-res-val ctx)))
                (let ((sp_728 (peg-ds:lit1 ctx sp_726 #\[ "[" "'['")))
                    (if sp_728
                        (let ((sv_729 (parse-ctx-res-val ctx)))
                          (let ((sp_730 (c99ds-ws ctx env sp_728)))
                              (if sp_730
                                  (let ((sv_731 (parse-ctx-res-val ctx)))
                                    (let ((sp_732 (let ((opt_734 (c99ds-type_qualifier_list ctx env sp_730)))
                                              (if opt_734
                                                  opt_734
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_730)))))
                                        (if sp_732
                                            (let ((sv_733 (parse-ctx-res-val ctx)))
                                              (let ((sp_735 (let ((opt_737 (c99ds-assignment_expr ctx env sp_732)))
                                                        (if opt_737
                                                            opt_737
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_732)))))
                                                  (if sp_735
                                                      (let ((sv_736 (parse-ctx-res-val ctx)))
                                                        (let ((sp_738 (peg-ds:lit1 ctx sp_735 #\] "]" "']'")))
                                                            (if sp_738
                                                                (let ((sv_739 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_740 (c99ds-ws ctx env sp_738)))
                                                                      (if sp_740
                                                                          (let ((sv_741 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_727 sv_729 sv_731 sv_733 sv_736 sv_739 sv_741))
                                                                                sp_740))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_742 (c99ds-direct_declarator ctx env pos)))
          (if sp_742
              (let ((sv_743 (parse-ctx-res-val ctx)))
                (let ((sp_744 (peg-ds:lit1 ctx sp_742 #\( "(" "'('")))
                    (if sp_744
                        (let ((sv_745 (parse-ctx-res-val ctx)))
                          (let ((sp_746 (c99ds-ws ctx env sp_744)))
                              (if sp_746
                                  (let ((sv_747 (parse-ctx-res-val ctx)))
                                    (let ((sp_748 (c99ds-parameter_type_list ctx env sp_746)))
                                        (if sp_748
                                            (let ((sv_749 (parse-ctx-res-val ctx)))
                                              (let ((sp_750 (peg-ds:lit1 ctx sp_748 #\) ")" "')'")))
                                                  (if sp_750
                                                      (let ((sv_751 (parse-ctx-res-val ctx)))
                                                        (let ((sp_752 (c99ds-ws ctx env sp_750)))
                                                            (if sp_752
                                                                (let ((sv_753 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_743 sv_745 sv_747 sv_749 sv_751 sv_753))
                                                                      sp_752))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_754 (c99ds-direct_declarator ctx env pos)))
          (if sp_754
              (let ((sv_755 (parse-ctx-res-val ctx)))
                (let ((sp_756 (peg-ds:lit1 ctx sp_754 #\( "(" "'('")))
                    (if sp_756
                        (let ((sv_757 (parse-ctx-res-val ctx)))
                          (let ((sp_758 (c99ds-ws ctx env sp_756)))
                              (if sp_758
                                  (let ((sv_759 (parse-ctx-res-val ctx)))
                                    (let ((sp_760 (let ((opt_762 (c99ds-identifier_list ctx env sp_758)))
                                              (if opt_762
                                                  opt_762
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_758)))))
                                        (if sp_760
                                            (let ((sv_761 (parse-ctx-res-val ctx)))
                                              (let ((sp_763 (peg-ds:lit1 ctx sp_760 #\) ")" "')'")))
                                                  (if sp_763
                                                      (let ((sv_764 (parse-ctx-res-val ctx)))
                                                        (let ((sp_765 (c99ds-ws ctx env sp_763)))
                                                            (if sp_765
                                                                (let ((sv_766 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_755 sv_757 sv_759 sv_761 sv_764 sv_766))
                                                                      sp_765))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_767 (c99ds-identifier ctx env pos)))
          (if sp_767
              (let ((sv_768 (parse-ctx-res-val ctx)))
                (let ((sp_769 (c99ds-ws ctx env sp_767)))
                    (if sp_769
                        (let ((sv_770 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_768 sv_770))
                              sp_769))
                        #f)))
              #f))
      (let ((sp_771 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_771
              (let ((sv_772 (parse-ctx-res-val ctx)))
                (let ((sp_773 (c99ds-ws ctx env sp_771)))
                    (if sp_773
                        (let ((sv_774 (parse-ctx-res-val ctx)))
                          (let ((sp_775 (c99ds-declarator ctx env sp_773)))
                              (if sp_775
                                  (let ((sv_776 (parse-ctx-res-val ctx)))
                                    (let ((sp_777 (peg-ds:lit1 ctx sp_775 #\) ")" "')'")))
                                        (if sp_777
                                            (let ((sv_778 (parse-ctx-res-val ctx)))
                                              (let ((sp_779 (c99ds-ws ctx env sp_777)))
                                                  (if sp_779
                                                      (let ((sv_780 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_772 sv_774 sv_776 sv_778 sv_780))
                                                            sp_779))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_781
          (c99ds-decorate-rule 'direct_declarator ctx env pos rdec_781 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: pointer [memo]
(define (c99ds-pointer ctx env pos)
  (peg-ds:rule-memo ctx 'pointer pos
    (lambda ()
      (let ((rdec_802 (let ((rp1_786 (let ((sp_788 (peg-ds:lit1 ctx pos #\* "*" "'*'")))
            (if sp_788
                (let ((sv_789 (parse-ctx-res-val ctx)))
                  (let ((sp_790 (c99ds-ws ctx env sp_788)))
                      (if sp_790
                          (let ((sv_791 (parse-ctx-res-val ctx)))
                            (let ((sp_792 (let ((opt_794 (c99ds-type_qualifier_list ctx env sp_790)))
                                      (if opt_794
                                          opt_794
                                          (begin (parse-ctx-res-val-set! ctx #f) sp_790)))))
                                (if sp_792
                                    (let ((sv_793 (parse-ctx-res-val ctx)))
                                      (begin
                                          (parse-ctx-res-val-set! ctx (list sv_789 sv_791 sv_793))
                                          sp_792))
                                    #f)))
                          #f)))
                #f))))
      (if rp1_786
          (let ((rv1_787 (parse-ctx-res-val ctx)))
            (if (<= rp1_786 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_787)) rp1_786)
                (let rloop_782 ((rcur_783 rp1_786) (racc_784 (list rv1_787)))
                  (let ((rnext_785 (let ((sp_795 (peg-ds:lit1 ctx rcur_783 #\* "*" "'*'")))
                    (if sp_795
                        (let ((sv_796 (parse-ctx-res-val ctx)))
                          (let ((sp_797 (c99ds-ws ctx env sp_795)))
                              (if sp_797
                                  (let ((sv_798 (parse-ctx-res-val ctx)))
                                    (let ((sp_799 (let ((opt_801 (c99ds-type_qualifier_list ctx env sp_797)))
                                              (if opt_801
                                                  opt_801
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_797)))))
                                        (if sp_799
                                            (let ((sv_800 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_796 sv_798 sv_800))
                                                  sp_799))
                                            #f)))
                                  #f)))
                        #f))))
                    (if (and rnext_785 (> rnext_785 rcur_783))
                        (rloop_782 rnext_785 (cons (parse-ctx-res-val ctx) racc_784))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_784)) rcur_783))))))
          #f))))
      (if rdec_802
          (c99ds-decorate-rule 'pointer ctx env pos rdec_802 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: type_qualifier_list [bare]
(define (c99ds-type_qualifier_list ctx env pos)
  (let ((rp1_807 (let ((sp_809 (c99ds-type_qualifier ctx env pos)))
            (if sp_809
                (let ((sv_810 (parse-ctx-res-val ctx)))
                  (let ((sp_811 (c99ds-ws ctx env sp_809)))
                      (if sp_811
                          (let ((sv_812 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_810 sv_812))
                                sp_811))
                          #f)))
                #f))))
      (if rp1_807
          (let ((rv1_808 (parse-ctx-res-val ctx)))
            (if (<= rp1_807 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_808)) rp1_807)
                (let rloop_803 ((rcur_804 rp1_807) (racc_805 (list rv1_808)))
                  (let ((rnext_806 (let ((sp_813 (c99ds-type_qualifier ctx env rcur_804)))
                    (if sp_813
                        (let ((sv_814 (parse-ctx-res-val ctx)))
                          (let ((sp_815 (c99ds-ws ctx env sp_813)))
                              (if sp_815
                                  (let ((sv_816 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_814 sv_816))
                                        sp_815))
                                  #f)))
                        #f))))
                    (if (and rnext_806 (> rnext_806 rcur_804))
                        (rloop_803 rnext_806 (cons (parse-ctx-res-val ctx) racc_805))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_805)) rcur_804))))))
          #f)))

;;; Rule: parameter_type_list [memo]
(define (c99ds-parameter_type_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_type_list pos
    (lambda ()
      (let ((rdec_830 (let ((sp_817 (c99ds-parameter_list ctx env pos)))
      (if sp_817
          (let ((sv_818 (parse-ctx-res-val ctx)))
            (let ((sp_819 (let ((opt_821 (let ((sp_822 (peg-ds:lit1 ctx sp_817 #\, "," "','")))
                            (if sp_822
                                (let ((sv_823 (parse-ctx-res-val ctx)))
                                  (let ((sp_824 (c99ds-ws ctx env sp_822)))
                                      (if sp_824
                                          (let ((sv_825 (parse-ctx-res-val ctx)))
                                            (let ((sp_826 (peg-ds:lit ctx sp_824 "..." 3 #\. "'...'")))
                                                (if sp_826
                                                    (let ((sv_827 (parse-ctx-res-val ctx)))
                                                      (let ((sp_828 (c99ds-ws ctx env sp_826)))
                                                          (if sp_828
                                                              (let ((sv_829 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_823 sv_825 sv_827 sv_829))
                                                                    sp_828))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f))))
                      (if opt_821
                          opt_821
                          (begin (parse-ctx-res-val-set! ctx #f) sp_817)))))
                (if sp_819
                    (let ((sv_820 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_818 sv_820))
                          sp_819))
                    #f)))
          #f))))
      (if rdec_830
          (c99ds-decorate-rule 'parameter_type_list ctx env pos rdec_830 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_list [memo]
(define (c99ds-parameter_list ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_list pos
    (lambda ()
      (let ((rdec_850 (let ((sp_831 (let ((np_833 (c99ds-parameter_declaration ctx env pos)))
            (if np_833
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_833)
                #f))))
      (if sp_831
          (let ((sv_832 (parse-ctx-res-val ctx)))
            (let ((sp_834 (let ((np_836 (let rloop_837 ((rcur_838 sp_831) (racc_839 '()))
                            (let ((rnext_840 (let ((sp_841 (peg-ds:lit1 ctx rcur_838 #\, "," "','")))
                                  (if sp_841
                                      (let ((sv_842 (parse-ctx-res-val ctx)))
                                        (let ((sp_843 (c99ds-ws ctx env sp_841)))
                                            (if sp_843
                                                (let ((sv_844 (parse-ctx-res-val ctx)))
                                                  (let ((sp_845 (let ((pred_847 (peg-ds:lit ctx sp_843 "..." 3 #\. "'...'")))
                                                            (if pred_847
                                                                #f
                                                                (begin (parse-ctx-res-val-set! ctx #t) sp_843)))))
                                                      (if sp_845
                                                          (let ((sv_846 (parse-ctx-res-val ctx)))
                                                            (let ((sp_848 (c99ds-parameter_declaration ctx env sp_845)))
                                                                (if sp_848
                                                                    (let ((sv_849 (parse-ctx-res-val ctx)))
                                                                      (begin
                                                                          (parse-ctx-res-val-set! ctx (list sv_842 sv_844 sv_846 sv_849))
                                                                          sp_848))
                                                                    #f)))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_840 (> rnext_840 rcur_838))
                                  (rloop_837 rnext_840 (cons (parse-ctx-res-val ctx) racc_839))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_839)) rcur_838))))))
                      (if np_836
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_836)
                          #f))))
                (if sp_834
                    (let ((sv_835 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_832 sv_835))
                          sp_834))
                    #f)))
          #f))))
      (if rdec_850
          (c99ds-decorate-rule 'parameter_list ctx env pos rdec_850 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: parameter_declaration [memo]
(define (c99ds-parameter_declaration ctx env pos)
  (peg-ds:rule-memo ctx 'parameter_declaration pos
    (lambda ()
      (let ((rdec_872 (let ((sp_851 (c99ds-declaration_specifiers ctx env pos)))
      (if sp_851
          (let ((sv_852 (parse-ctx-res-val ctx)))
            (let ((sp_853 (let ((opt_855 (or
                            (let ((sp_856 (c99ds-declarator ctx env sp_851)))
                                (if sp_856
                                    (let ((sv_857 (parse-ctx-res-val ctx)))
                                      (let ((sp_858 (let rloop_860 ((rcur_861 sp_856) (racc_862 '()))
                                                (let ((rnext_863 (c99ds-gnu_attribute ctx env rcur_861)))
                                                  (if (and rnext_863 (> rnext_863 rcur_861))
                                                      (rloop_860 rnext_863 (cons (parse-ctx-res-val ctx) racc_862))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_862)) rcur_861))))))
                                          (if sp_858
                                              (let ((sv_859 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_857 sv_859))
                                                    sp_858))
                                              #f)))
                                    #f))
                            (let ((sp_864 (c99ds-abstract_declarator ctx env sp_851)))
                                (if sp_864
                                    (let ((sv_865 (parse-ctx-res-val ctx)))
                                      (let ((sp_866 (let rloop_868 ((rcur_869 sp_864) (racc_870 '()))
                                                (let ((rnext_871 (c99ds-gnu_attribute ctx env rcur_869)))
                                                  (if (and rnext_871 (> rnext_871 rcur_869))
                                                      (rloop_868 rnext_871 (cons (parse-ctx-res-val ctx) racc_870))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_870)) rcur_869))))))
                                          (if sp_866
                                              (let ((sv_867 (parse-ctx-res-val ctx)))
                                                (begin
                                                    (parse-ctx-res-val-set! ctx (list sv_865 sv_867))
                                                    sp_866))
                                              #f)))
                                    #f)))))
                      (if opt_855
                          opt_855
                          (begin (parse-ctx-res-val-set! ctx #f) sp_851)))))
                (if sp_853
                    (let ((sv_854 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_852 sv_854))
                          sp_853))
                    #f)))
          #f))))
      (if rdec_872
          (c99ds-decorate-rule 'parameter_declaration ctx env pos rdec_872 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: identifier_list [bare]
(define (c99ds-identifier_list ctx env pos)
  (let ((sp_873 (let ((np_875 (c99ds-identifier ctx env pos)))
            (if np_875
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_875)
                #f))))
      (if sp_873
          (let ((sv_874 (parse-ctx-res-val ctx)))
            (let ((sp_876 (c99ds-ws ctx env sp_873)))
                (if sp_876
                    (let ((sv_877 (parse-ctx-res-val ctx)))
                      (let ((sp_878 (let ((np_880 (let rloop_881 ((rcur_882 sp_876) (racc_883 '()))
                                      (let ((rnext_884 (let ((sp_885 (peg-ds:lit1 ctx rcur_882 #\, "," "','")))
                                            (if sp_885
                                                (let ((sv_886 (parse-ctx-res-val ctx)))
                                                  (let ((sp_887 (c99ds-ws ctx env sp_885)))
                                                      (if sp_887
                                                          (let ((sv_888 (parse-ctx-res-val ctx)))
                                                            (let ((sp_889 (c99ds-identifier ctx env sp_887)))
                                                                (if sp_889
                                                                    (let ((sv_890 (parse-ctx-res-val ctx)))
                                                                      (let ((sp_891 (c99ds-ws ctx env sp_889)))
                                                                          (if sp_891
                                                                              (let ((sv_892 (parse-ctx-res-val ctx)))
                                                                                (begin
                                                                                    (parse-ctx-res-val-set! ctx (list sv_886 sv_888 sv_890 sv_892))
                                                                                    sp_891))
                                                                              #f)))
                                                                    #f)))
                                                          #f)))
                                                #f))))
                                        (if (and rnext_884 (> rnext_884 rcur_882))
                                            (rloop_881 rnext_884 (cons (parse-ctx-res-val ctx) racc_883))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_883)) rcur_882))))))
                                (if np_880
                                    (begin
                                      (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                                      np_880)
                                    #f))))
                          (if sp_878
                              (let ((sv_879 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_874 sv_877 sv_879))
                                    sp_878))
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
      (let ((rdec_1071 (or
      (let ((sp_893 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_893
              (let ((sv_894 (parse-ctx-res-val ctx)))
                (let ((sp_895 (peg-ds:lit1 ctx sp_893 #\[ "[" "'['")))
                    (if sp_895
                        (let ((sv_896 (parse-ctx-res-val ctx)))
                          (let ((sp_897 (c99ds-ws ctx env sp_895)))
                              (if sp_897
                                  (let ((sv_898 (parse-ctx-res-val ctx)))
                                    (let ((sp_899 (peg-ds:lit ctx sp_897 "static" 6 #\s "'static'")))
                                        (if sp_899
                                            (let ((sv_900 (parse-ctx-res-val ctx)))
                                              (let ((sp_901 (let ((pred_903 (c99ds-ident_cont ctx env sp_899)))
                                                        (if pred_903
                                                            #f
                                                            (begin (parse-ctx-res-val-set! ctx #t) sp_899)))))
                                                  (if sp_901
                                                      (let ((sv_902 (parse-ctx-res-val ctx)))
                                                        (let ((sp_904 (c99ds-ws ctx env sp_901)))
                                                            (if sp_904
                                                                (let ((sv_905 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_906 (let ((opt_908 (c99ds-type_qualifier_list ctx env sp_904)))
                                                                            (if opt_908
                                                                                opt_908
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_904)))))
                                                                      (if sp_906
                                                                          (let ((sv_907 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_909 (c99ds-assignment_expr ctx env sp_906)))
                                                                                (if sp_909
                                                                                    (let ((sv_910 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_911 (peg-ds:lit1 ctx sp_909 #\] "]" "']'")))
                                                                                          (if sp_911
                                                                                              (let ((sv_912 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_913 (c99ds-ws ctx env sp_911)))
                                                                                                    (if sp_913
                                                                                                        (let ((sv_914 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_894 sv_896 sv_898 sv_900 sv_902 sv_905 sv_907 sv_910 sv_912 sv_914))
                                                                                                              sp_913))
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
      (let ((sp_915 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_915
              (let ((sv_916 (parse-ctx-res-val ctx)))
                (let ((sp_917 (peg-ds:lit1 ctx sp_915 #\[ "[" "'['")))
                    (if sp_917
                        (let ((sv_918 (parse-ctx-res-val ctx)))
                          (let ((sp_919 (c99ds-ws ctx env sp_917)))
                              (if sp_919
                                  (let ((sv_920 (parse-ctx-res-val ctx)))
                                    (let ((sp_921 (c99ds-type_qualifier_list ctx env sp_919)))
                                        (if sp_921
                                            (let ((sv_922 (parse-ctx-res-val ctx)))
                                              (let ((sp_923 (peg-ds:lit ctx sp_921 "static" 6 #\s "'static'")))
                                                  (if sp_923
                                                      (let ((sv_924 (parse-ctx-res-val ctx)))
                                                        (let ((sp_925 (let ((pred_927 (c99ds-ident_cont ctx env sp_923)))
                                                                  (if pred_927
                                                                      #f
                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_923)))))
                                                            (if sp_925
                                                                (let ((sv_926 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_928 (c99ds-ws ctx env sp_925)))
                                                                      (if sp_928
                                                                          (let ((sv_929 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_930 (c99ds-assignment_expr ctx env sp_928)))
                                                                                (if sp_930
                                                                                    (let ((sv_931 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_932 (peg-ds:lit1 ctx sp_930 #\] "]" "']'")))
                                                                                          (if sp_932
                                                                                              (let ((sv_933 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_934 (c99ds-ws ctx env sp_932)))
                                                                                                    (if sp_934
                                                                                                        (let ((sv_935 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_916 sv_918 sv_920 sv_922 sv_924 sv_926 sv_929 sv_931 sv_933 sv_935))
                                                                                                              sp_934))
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
      (let ((sp_936 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_936
              (let ((sv_937 (parse-ctx-res-val ctx)))
                (let ((sp_938 (peg-ds:lit1 ctx sp_936 #\[ "[" "'['")))
                    (if sp_938
                        (let ((sv_939 (parse-ctx-res-val ctx)))
                          (let ((sp_940 (c99ds-ws ctx env sp_938)))
                              (if sp_940
                                  (let ((sv_941 (parse-ctx-res-val ctx)))
                                    (let ((sp_942 (let ((opt_944 (c99ds-type_qualifier_list ctx env sp_940)))
                                              (if opt_944
                                                  opt_944
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_940)))))
                                        (if sp_942
                                            (let ((sv_943 (parse-ctx-res-val ctx)))
                                              (let ((sp_945 (peg-ds:lit1 ctx sp_942 #\* "*" "'*'")))
                                                  (if sp_945
                                                      (let ((sv_946 (parse-ctx-res-val ctx)))
                                                        (let ((sp_947 (c99ds-ws ctx env sp_945)))
                                                            (if sp_947
                                                                (let ((sv_948 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_949 (peg-ds:lit1 ctx sp_947 #\] "]" "']'")))
                                                                      (if sp_949
                                                                          (let ((sv_950 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_951 (c99ds-ws ctx env sp_949)))
                                                                                (if sp_951
                                                                                    (let ((sv_952 (parse-ctx-res-val ctx)))
                                                                                      (begin
                                                                                          (parse-ctx-res-val-set! ctx (list sv_937 sv_939 sv_941 sv_943 sv_946 sv_948 sv_950 sv_952))
                                                                                          sp_951))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_953 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_953
              (let ((sv_954 (parse-ctx-res-val ctx)))
                (let ((sp_955 (peg-ds:lit1 ctx sp_953 #\[ "[" "'['")))
                    (if sp_955
                        (let ((sv_956 (parse-ctx-res-val ctx)))
                          (let ((sp_957 (c99ds-ws ctx env sp_955)))
                              (if sp_957
                                  (let ((sv_958 (parse-ctx-res-val ctx)))
                                    (let ((sp_959 (let ((opt_961 (c99ds-type_qualifier_list ctx env sp_957)))
                                              (if opt_961
                                                  opt_961
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_957)))))
                                        (if sp_959
                                            (let ((sv_960 (parse-ctx-res-val ctx)))
                                              (let ((sp_962 (let ((opt_964 (c99ds-assignment_expr ctx env sp_959)))
                                                        (if opt_964
                                                            opt_964
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_959)))))
                                                  (if sp_962
                                                      (let ((sv_963 (parse-ctx-res-val ctx)))
                                                        (let ((sp_965 (peg-ds:lit1 ctx sp_962 #\] "]" "']'")))
                                                            (if sp_965
                                                                (let ((sv_966 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_967 (c99ds-ws ctx env sp_965)))
                                                                      (if sp_967
                                                                          (let ((sv_968 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_954 sv_956 sv_958 sv_960 sv_963 sv_966 sv_968))
                                                                                sp_967))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_969 (c99ds-direct_abstract_declarator ctx env pos)))
          (if sp_969
              (let ((sv_970 (parse-ctx-res-val ctx)))
                (let ((sp_971 (peg-ds:lit1 ctx sp_969 #\( "(" "'('")))
                    (if sp_971
                        (let ((sv_972 (parse-ctx-res-val ctx)))
                          (let ((sp_973 (c99ds-ws ctx env sp_971)))
                              (if sp_973
                                  (let ((sv_974 (parse-ctx-res-val ctx)))
                                    (let ((sp_975 (let ((opt_977 (c99ds-parameter_type_list ctx env sp_973)))
                                              (if opt_977
                                                  opt_977
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_973)))))
                                        (if sp_975
                                            (let ((sv_976 (parse-ctx-res-val ctx)))
                                              (let ((sp_978 (peg-ds:lit1 ctx sp_975 #\) ")" "')'")))
                                                  (if sp_978
                                                      (let ((sv_979 (parse-ctx-res-val ctx)))
                                                        (let ((sp_980 (c99ds-ws ctx env sp_978)))
                                                            (if sp_980
                                                                (let ((sv_981 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_970 sv_972 sv_974 sv_976 sv_979 sv_981))
                                                                      sp_980))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_982 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_982
              (let ((sv_983 (parse-ctx-res-val ctx)))
                (let ((sp_984 (c99ds-ws ctx env sp_982)))
                    (if sp_984
                        (let ((sv_985 (parse-ctx-res-val ctx)))
                          (let ((sp_986 (c99ds-abstract_declarator ctx env sp_984)))
                              (if sp_986
                                  (let ((sv_987 (parse-ctx-res-val ctx)))
                                    (let ((sp_988 (peg-ds:lit1 ctx sp_986 #\) ")" "')'")))
                                        (if sp_988
                                            (let ((sv_989 (parse-ctx-res-val ctx)))
                                              (let ((sp_990 (c99ds-ws ctx env sp_988)))
                                                  (if sp_990
                                                      (let ((sv_991 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_983 sv_985 sv_987 sv_989 sv_991))
                                                            sp_990))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_992 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_992
              (let ((sv_993 (parse-ctx-res-val ctx)))
                (let ((sp_994 (c99ds-ws ctx env sp_992)))
                    (if sp_994
                        (let ((sv_995 (parse-ctx-res-val ctx)))
                          (let ((sp_996 (peg-ds:lit ctx sp_994 "static" 6 #\s "'static'")))
                              (if sp_996
                                  (let ((sv_997 (parse-ctx-res-val ctx)))
                                    (let ((sp_998 (let ((pred_1000 (c99ds-ident_cont ctx env sp_996)))
                                              (if pred_1000
                                                  #f
                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_996)))))
                                        (if sp_998
                                            (let ((sv_999 (parse-ctx-res-val ctx)))
                                              (let ((sp_1001 (c99ds-ws ctx env sp_998)))
                                                  (if sp_1001
                                                      (let ((sv_1002 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1003 (let ((opt_1005 (c99ds-type_qualifier_list ctx env sp_1001)))
                                                                  (if opt_1005
                                                                      opt_1005
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1001)))))
                                                            (if sp_1003
                                                                (let ((sv_1004 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1006 (c99ds-assignment_expr ctx env sp_1003)))
                                                                      (if sp_1006
                                                                          (let ((sv_1007 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1008 (peg-ds:lit1 ctx sp_1006 #\] "]" "']'")))
                                                                                (if sp_1008
                                                                                    (let ((sv_1009 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1010 (c99ds-ws ctx env sp_1008)))
                                                                                          (if sp_1010
                                                                                              (let ((sv_1011 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_993 sv_995 sv_997 sv_999 sv_1002 sv_1004 sv_1007 sv_1009 sv_1011))
                                                                                                    sp_1010))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1012 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1012
              (let ((sv_1013 (parse-ctx-res-val ctx)))
                (let ((sp_1014 (c99ds-ws ctx env sp_1012)))
                    (if sp_1014
                        (let ((sv_1015 (parse-ctx-res-val ctx)))
                          (let ((sp_1016 (c99ds-type_qualifier_list ctx env sp_1014)))
                              (if sp_1016
                                  (let ((sv_1017 (parse-ctx-res-val ctx)))
                                    (let ((sp_1018 (peg-ds:lit ctx sp_1016 "static" 6 #\s "'static'")))
                                        (if sp_1018
                                            (let ((sv_1019 (parse-ctx-res-val ctx)))
                                              (let ((sp_1020 (let ((pred_1022 (c99ds-ident_cont ctx env sp_1018)))
                                                        (if pred_1022
                                                            #f
                                                            (begin (parse-ctx-res-val-set! ctx #t) sp_1018)))))
                                                  (if sp_1020
                                                      (let ((sv_1021 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1023 (c99ds-ws ctx env sp_1020)))
                                                            (if sp_1023
                                                                (let ((sv_1024 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1025 (c99ds-assignment_expr ctx env sp_1023)))
                                                                      (if sp_1025
                                                                          (let ((sv_1026 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1027 (peg-ds:lit1 ctx sp_1025 #\] "]" "']'")))
                                                                                (if sp_1027
                                                                                    (let ((sv_1028 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1029 (c99ds-ws ctx env sp_1027)))
                                                                                          (if sp_1029
                                                                                              (let ((sv_1030 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1013 sv_1015 sv_1017 sv_1019 sv_1021 sv_1024 sv_1026 sv_1028 sv_1030))
                                                                                                    sp_1029))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1031 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1031
              (let ((sv_1032 (parse-ctx-res-val ctx)))
                (let ((sp_1033 (c99ds-ws ctx env sp_1031)))
                    (if sp_1033
                        (let ((sv_1034 (parse-ctx-res-val ctx)))
                          (let ((sp_1035 (let ((opt_1037 (c99ds-type_qualifier_list ctx env sp_1033)))
                                    (if opt_1037
                                        opt_1037
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1033)))))
                              (if sp_1035
                                  (let ((sv_1036 (parse-ctx-res-val ctx)))
                                    (let ((sp_1038 (peg-ds:lit1 ctx sp_1035 #\* "*" "'*'")))
                                        (if sp_1038
                                            (let ((sv_1039 (parse-ctx-res-val ctx)))
                                              (let ((sp_1040 (c99ds-ws ctx env sp_1038)))
                                                  (if sp_1040
                                                      (let ((sv_1041 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1042 (peg-ds:lit1 ctx sp_1040 #\] "]" "']'")))
                                                            (if sp_1042
                                                                (let ((sv_1043 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1044 (c99ds-ws ctx env sp_1042)))
                                                                      (if sp_1044
                                                                          (let ((sv_1045 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1032 sv_1034 sv_1036 sv_1039 sv_1041 sv_1043 sv_1045))
                                                                                sp_1044))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1046 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1046
              (let ((sv_1047 (parse-ctx-res-val ctx)))
                (let ((sp_1048 (c99ds-ws ctx env sp_1046)))
                    (if sp_1048
                        (let ((sv_1049 (parse-ctx-res-val ctx)))
                          (let ((sp_1050 (let ((opt_1052 (c99ds-type_qualifier_list ctx env sp_1048)))
                                    (if opt_1052
                                        opt_1052
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1048)))))
                              (if sp_1050
                                  (let ((sv_1051 (parse-ctx-res-val ctx)))
                                    (let ((sp_1053 (let ((opt_1055 (c99ds-assignment_expr ctx env sp_1050)))
                                              (if opt_1055
                                                  opt_1055
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1050)))))
                                        (if sp_1053
                                            (let ((sv_1054 (parse-ctx-res-val ctx)))
                                              (let ((sp_1056 (peg-ds:lit1 ctx sp_1053 #\] "]" "']'")))
                                                  (if sp_1056
                                                      (let ((sv_1057 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1058 (c99ds-ws ctx env sp_1056)))
                                                            (if sp_1058
                                                                (let ((sv_1059 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1047 sv_1049 sv_1051 sv_1054 sv_1057 sv_1059))
                                                                      sp_1058))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1060 (peg-ds:lit1 ctx pos #\( "(" "'('")))
          (if sp_1060
              (let ((sv_1061 (parse-ctx-res-val ctx)))
                (let ((sp_1062 (c99ds-ws ctx env sp_1060)))
                    (if sp_1062
                        (let ((sv_1063 (parse-ctx-res-val ctx)))
                          (let ((sp_1064 (let ((opt_1066 (c99ds-parameter_type_list ctx env sp_1062)))
                                    (if opt_1066
                                        opt_1066
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1062)))))
                              (if sp_1064
                                  (let ((sv_1065 (parse-ctx-res-val ctx)))
                                    (let ((sp_1067 (peg-ds:lit1 ctx sp_1064 #\) ")" "')'")))
                                        (if sp_1067
                                            (let ((sv_1068 (parse-ctx-res-val ctx)))
                                              (let ((sp_1069 (c99ds-ws ctx env sp_1067)))
                                                  (if sp_1069
                                                      (let ((sv_1070 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1061 sv_1063 sv_1065 sv_1068 sv_1070))
                                                            sp_1069))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1071
          (c99ds-decorate-rule 'direct_abstract_declarator ctx env pos rdec_1071 (parse-ctx-res-val ctx))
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
      (let ((rdec_1084 (let ((sp_1072 (let ((rp1_1078 (c99ds-designator ctx env pos)))
            (if rp1_1078
                (let ((rv1_1079 (parse-ctx-res-val ctx)))
                  (if (<= rp1_1078 pos)
                      (begin (parse-ctx-res-val-set! ctx (list rv1_1079)) rp1_1078)
                      (let rloop_1074 ((rcur_1075 rp1_1078) (racc_1076 (list rv1_1079)))
                        (let ((rnext_1077 (c99ds-designator ctx env rcur_1075)))
                          (if (and rnext_1077 (> rnext_1077 rcur_1075))
                              (rloop_1074 rnext_1077 (cons (parse-ctx-res-val ctx) racc_1076))
                              (begin (parse-ctx-res-val-set! ctx (reverse racc_1076)) rcur_1075))))))
                #f))))
      (if sp_1072
          (let ((sv_1073 (parse-ctx-res-val ctx)))
            (let ((sp_1080 (peg-ds:lit1 ctx sp_1072 #\= "=" "'='")))
                (if sp_1080
                    (let ((sv_1081 (parse-ctx-res-val ctx)))
                      (let ((sp_1082 (c99ds-ws ctx env sp_1080)))
                          (if sp_1082
                              (let ((sv_1083 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1073 sv_1081 sv_1083))
                                    sp_1082))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1084
          (c99ds-decorate-rule 'designation ctx env pos rdec_1084 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: designator [memo]
(define (c99ds-designator ctx env pos)
  (peg-ds:rule-memo ctx 'designator pos
    (lambda ()
      (let ((rdec_1103 (or
      (let ((sp_1085 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1085
              (let ((sv_1086 (parse-ctx-res-val ctx)))
                (let ((sp_1087 (c99ds-ws ctx env sp_1085)))
                    (if sp_1087
                        (let ((sv_1088 (parse-ctx-res-val ctx)))
                          (let ((sp_1089 (c99ds-constant_expr ctx env sp_1087)))
                              (if sp_1089
                                  (let ((sv_1090 (parse-ctx-res-val ctx)))
                                    (let ((sp_1091 (peg-ds:lit1 ctx sp_1089 #\] "]" "']'")))
                                        (if sp_1091
                                            (let ((sv_1092 (parse-ctx-res-val ctx)))
                                              (let ((sp_1093 (c99ds-ws ctx env sp_1091)))
                                                  (if sp_1093
                                                      (let ((sv_1094 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1086 sv_1088 sv_1090 sv_1092 sv_1094))
                                                            sp_1093))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1095 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1095
              (let ((sv_1096 (parse-ctx-res-val ctx)))
                (let ((sp_1097 (c99ds-ws ctx env sp_1095)))
                    (if sp_1097
                        (let ((sv_1098 (parse-ctx-res-val ctx)))
                          (let ((sp_1099 (c99ds-identifier ctx env sp_1097)))
                              (if sp_1099
                                  (let ((sv_1100 (parse-ctx-res-val ctx)))
                                    (let ((sp_1101 (c99ds-ws ctx env sp_1099)))
                                        (if sp_1101
                                            (let ((sv_1102 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1096 sv_1098 sv_1100 sv_1102))
                                                  sp_1101))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1103
          (c99ds-decorate-rule 'designator ctx env pos rdec_1103 (parse-ctx-res-val ctx))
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
  (let ((sp_1104 (or
            (peg-ds:lit ctx pos "__volatile__" 12 #\_ "'__volatile__'")
            (peg-ds:lit ctx pos "__volatile" 10 #\_ "'__volatile'")
            (peg-ds:lit ctx pos "volatile" 8 #\v "'volatile'")
            (peg-ds:lit ctx pos "__inline__" 10 #\_ "'__inline__'")
            (peg-ds:lit ctx pos "__inline" 8 #\_ "'__inline'")
            (peg-ds:lit ctx pos "inline" 6 #\i "'inline'")
            (peg-ds:lit ctx pos "goto" 4 #\g "'goto'"))))
      (if sp_1104
          (let ((sv_1105 (parse-ctx-res-val ctx)))
            (let ((sp_1106 (let ((pred_1108 (c99ds-ident_cont ctx env sp_1104)))
                      (if pred_1108
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_1104)))))
                (if sp_1106
                    (let ((sv_1107 (parse-ctx-res-val ctx)))
                      (let ((sp_1109 (c99ds-ws ctx env sp_1106)))
                          (if sp_1109
                              (let ((sv_1110 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1105 sv_1107 sv_1110))
                                    sp_1109))
                              #f)))
                    #f)))
          #f)))

;;; Rule: asm_goto_labels [memo]
(define (c99ds-asm_goto_labels ctx env pos)
  (peg-ds:rule-memo ctx 'asm_goto_labels pos
    (lambda ()
      (let ((sp_1111 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1111
          (let ((sv_1112 (parse-ctx-res-val ctx)))
            (let ((sp_1113 (c99ds-ws ctx env sp_1111)))
                (if sp_1113
                    (let ((sv_1114 (parse-ctx-res-val ctx)))
                      (let ((sp_1115 (let ((opt_1117 (let ((sp_1118 (c99ds-identifier ctx env sp_1113)))
                                      (if sp_1118
                                          (let ((sv_1119 (parse-ctx-res-val ctx)))
                                            (let ((sp_1120 (c99ds-ws ctx env sp_1118)))
                                                (if sp_1120
                                                    (let ((sv_1121 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1122 (let rloop_1124 ((rcur_1125 sp_1120) (racc_1126 '()))
                                                                (let ((rnext_1127 (let ((sp_1128 (peg-ds:lit1 ctx rcur_1125 #\, "," "','")))
                                                                      (if sp_1128
                                                                          (let ((sv_1129 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1130 (c99ds-ws ctx env sp_1128)))
                                                                                (if sp_1130
                                                                                    (let ((sv_1131 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1132 (c99ds-identifier ctx env sp_1130)))
                                                                                          (if sp_1132
                                                                                              (let ((sv_1133 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1134 (c99ds-ws ctx env sp_1132)))
                                                                                                    (if sp_1134
                                                                                                        (let ((sv_1135 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1129 sv_1131 sv_1133 sv_1135))
                                                                                                              sp_1134))
                                                                                                        #f)))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f))))
                                                                  (if (and rnext_1127 (> rnext_1127 rcur_1125))
                                                                      (rloop_1124 rnext_1127 (cons (parse-ctx-res-val ctx) racc_1126))
                                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1126)) rcur_1125))))))
                                                          (if sp_1122
                                                              (let ((sv_1123 (parse-ctx-res-val ctx)))
                                                                (begin
                                                                    (parse-ctx-res-val-set! ctx (list sv_1119 sv_1121 sv_1123))
                                                                    sp_1122))
                                                              #f)))
                                                    #f)))
                                          #f))))
                                (if opt_1117
                                    opt_1117
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1113)))))
                          (if sp_1115
                              (let ((sv_1116 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1112 sv_1114 sv_1116))
                                    sp_1115))
                              #f)))
                    #f)))
          #f)))))

;;; Rule: asm_stmt [memo]
(define (c99ds-asm_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'asm_stmt pos
    (lambda ()
      (let ((rdec_1175 (let ((sp_1136 (or
            (peg-ds:lit ctx pos "__asm__" 7 #\_ "'__asm__'")
            (peg-ds:lit ctx pos "__asm" 5 #\_ "'__asm'")
            (peg-ds:lit ctx pos "asm" 3 #\a "'asm'"))))
      (if sp_1136
          (let ((sv_1137 (parse-ctx-res-val ctx)))
            (let ((sp_1138 (let ((pred_1140 (c99ds-ident_cont ctx env sp_1136)))
                      (if pred_1140
                          #f
                          (begin (parse-ctx-res-val-set! ctx #t) sp_1136)))))
                (if sp_1138
                    (let ((sv_1139 (parse-ctx-res-val ctx)))
                      (let ((sp_1141 (c99ds-ws ctx env sp_1138)))
                          (if sp_1141
                              (let ((sv_1142 (parse-ctx-res-val ctx)))
                                (let ((sp_1143 (let rloop_1145 ((rcur_1146 sp_1141) (racc_1147 '()))
                                          (let ((rnext_1148 (c99ds-asm_qual ctx env rcur_1146)))
                                            (if (and rnext_1148 (> rnext_1148 rcur_1146))
                                                (rloop_1145 rnext_1148 (cons (parse-ctx-res-val ctx) racc_1147))
                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1147)) rcur_1146))))))
                                    (if sp_1143
                                        (let ((sv_1144 (parse-ctx-res-val ctx)))
                                          (let ((sp_1149 (peg-ds:lit1 ctx sp_1143 #\( "(" "'('")))
                                              (if sp_1149
                                                  (let ((sv_1150 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1151 (c99ds-ws ctx env sp_1149)))
                                                        (if sp_1151
                                                            (let ((sv_1152 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1153 (c99ds-asm_template ctx env sp_1151)))
                                                                  (if sp_1153
                                                                      (let ((sv_1154 (parse-ctx-res-val ctx)))
                                                                        (let ((sp_1155 (let ((opt_1157 (c99ds-asm_outputs ctx env sp_1153)))
                                                                                  (if opt_1157
                                                                                      opt_1157
                                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1153)))))
                                                                            (if sp_1155
                                                                                (let ((sv_1156 (parse-ctx-res-val ctx)))
                                                                                  (let ((sp_1158 (let ((opt_1160 (c99ds-asm_inputs ctx env sp_1155)))
                                                                                            (if opt_1160
                                                                                                opt_1160
                                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1155)))))
                                                                                      (if sp_1158
                                                                                          (let ((sv_1159 (parse-ctx-res-val ctx)))
                                                                                            (let ((sp_1161 (let ((opt_1163 (c99ds-asm_clobbers ctx env sp_1158)))
                                                                                                      (if opt_1163
                                                                                                          opt_1163
                                                                                                          (begin (parse-ctx-res-val-set! ctx #f) sp_1158)))))
                                                                                                (if sp_1161
                                                                                                    (let ((sv_1162 (parse-ctx-res-val ctx)))
                                                                                                      (let ((sp_1164 (let ((opt_1166 (c99ds-asm_goto_labels ctx env sp_1161)))
                                                                                                                (if opt_1166
                                                                                                                    opt_1166
                                                                                                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1161)))))
                                                                                                          (if sp_1164
                                                                                                              (let ((sv_1165 (parse-ctx-res-val ctx)))
                                                                                                                (let ((sp_1167 (peg-ds:lit1 ctx sp_1164 #\) ")" "')'")))
                                                                                                                    (if sp_1167
                                                                                                                        (let ((sv_1168 (parse-ctx-res-val ctx)))
                                                                                                                          (let ((sp_1169 (c99ds-ws ctx env sp_1167)))
                                                                                                                              (if sp_1169
                                                                                                                                  (let ((sv_1170 (parse-ctx-res-val ctx)))
                                                                                                                                    (let ((sp_1171 (peg-ds:lit1 ctx sp_1169 #\; ";" "';'")))
                                                                                                                                        (if sp_1171
                                                                                                                                            (let ((sv_1172 (parse-ctx-res-val ctx)))
                                                                                                                                              (let ((sp_1173 (c99ds-ws ctx env sp_1171)))
                                                                                                                                                  (if sp_1173
                                                                                                                                                      (let ((sv_1174 (parse-ctx-res-val ctx)))
                                                                                                                                                        (begin
                                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1137 sv_1139 sv_1142 sv_1144 sv_1150 sv_1152 sv_1154 sv_1156 sv_1159 sv_1162 sv_1165 sv_1168 sv_1170 sv_1172 sv_1174))
                                                                                                                                                            sp_1173))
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
      (if rdec_1175
          (c99ds-decorate-rule 'asm_stmt ctx env pos rdec_1175 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_template [memo]
(define (c99ds-asm_template ctx env pos)
  (peg-ds:rule-memo ctx 'asm_template pos
    (lambda ()
      (let ((rdec_1190 (let ((rp1_1180 (let ((sp_1182 (c99ds-string_literal ctx env pos)))
            (if sp_1182
                (let ((sv_1183 (parse-ctx-res-val ctx)))
                  (let ((sp_1184 (c99ds-ws ctx env sp_1182)))
                      (if sp_1184
                          (let ((sv_1185 (parse-ctx-res-val ctx)))
                            (begin
                                (parse-ctx-res-val-set! ctx (list sv_1183 sv_1185))
                                sp_1184))
                          #f)))
                #f))))
      (if rp1_1180
          (let ((rv1_1181 (parse-ctx-res-val ctx)))
            (if (<= rp1_1180 pos)
                (begin (parse-ctx-res-val-set! ctx (list rv1_1181)) rp1_1180)
                (let rloop_1176 ((rcur_1177 rp1_1180) (racc_1178 (list rv1_1181)))
                  (let ((rnext_1179 (let ((sp_1186 (c99ds-string_literal ctx env rcur_1177)))
                    (if sp_1186
                        (let ((sv_1187 (parse-ctx-res-val ctx)))
                          (let ((sp_1188 (c99ds-ws ctx env sp_1186)))
                              (if sp_1188
                                  (let ((sv_1189 (parse-ctx-res-val ctx)))
                                    (begin
                                        (parse-ctx-res-val-set! ctx (list sv_1187 sv_1189))
                                        sp_1188))
                                  #f)))
                        #f))))
                    (if (and rnext_1179 (> rnext_1179 rcur_1177))
                        (rloop_1176 rnext_1179 (cons (parse-ctx-res-val ctx) racc_1178))
                        (begin (parse-ctx-res-val-set! ctx (reverse racc_1178)) rcur_1177))))))
          #f))))
      (if rdec_1190
          (c99ds-decorate-rule 'asm_template ctx env pos rdec_1190 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_outputs [memo]
(define (c99ds-asm_outputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_outputs pos
    (lambda ()
      (let ((rdec_1198 (let ((sp_1191 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1191
          (let ((sv_1192 (parse-ctx-res-val ctx)))
            (let ((sp_1193 (c99ds-ws ctx env sp_1191)))
                (if sp_1193
                    (let ((sv_1194 (parse-ctx-res-val ctx)))
                      (let ((sp_1195 (let ((opt_1197 (c99ds-asm_operand_list ctx env sp_1193)))
                                (if opt_1197
                                    opt_1197
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1193)))))
                          (if sp_1195
                              (let ((sv_1196 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1192 sv_1194 sv_1196))
                                    sp_1195))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1198
          (c99ds-decorate-rule 'asm_outputs ctx env pos rdec_1198 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_inputs [memo]
(define (c99ds-asm_inputs ctx env pos)
  (peg-ds:rule-memo ctx 'asm_inputs pos
    (lambda ()
      (let ((rdec_1206 (let ((sp_1199 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1199
          (let ((sv_1200 (parse-ctx-res-val ctx)))
            (let ((sp_1201 (c99ds-ws ctx env sp_1199)))
                (if sp_1201
                    (let ((sv_1202 (parse-ctx-res-val ctx)))
                      (let ((sp_1203 (let ((opt_1205 (c99ds-asm_operand_list ctx env sp_1201)))
                                (if opt_1205
                                    opt_1205
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1201)))))
                          (if sp_1203
                              (let ((sv_1204 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1200 sv_1202 sv_1204))
                                    sp_1203))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1206
          (c99ds-decorate-rule 'asm_inputs ctx env pos rdec_1206 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobbers [memo]
(define (c99ds-asm_clobbers ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobbers pos
    (lambda ()
      (let ((rdec_1214 (let ((sp_1207 (peg-ds:lit1 ctx pos #\: ":" "':'")))
      (if sp_1207
          (let ((sv_1208 (parse-ctx-res-val ctx)))
            (let ((sp_1209 (c99ds-ws ctx env sp_1207)))
                (if sp_1209
                    (let ((sv_1210 (parse-ctx-res-val ctx)))
                      (let ((sp_1211 (let ((opt_1213 (c99ds-asm_clobber_list ctx env sp_1209)))
                                (if opt_1213
                                    opt_1213
                                    (begin (parse-ctx-res-val-set! ctx #f) sp_1209)))))
                          (if sp_1211
                              (let ((sv_1212 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1208 sv_1210 sv_1212))
                                    sp_1211))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1214
          (c99ds-decorate-rule 'asm_clobbers ctx env pos rdec_1214 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand_list [memo]
(define (c99ds-asm_operand_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand_list pos
    (lambda ()
      (let ((rdec_1231 (let ((sp_1215 (let ((np_1217 (c99ds-asm_operand ctx env pos)))
            (if np_1217
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1217)
                #f))))
      (if sp_1215
          (let ((sv_1216 (parse-ctx-res-val ctx)))
            (let ((sp_1218 (let ((np_1220 (let rloop_1221 ((rcur_1222 sp_1215) (racc_1223 '()))
                            (let ((rnext_1224 (let ((sp_1225 (peg-ds:lit1 ctx rcur_1222 #\, "," "','")))
                                  (if sp_1225
                                      (let ((sv_1226 (parse-ctx-res-val ctx)))
                                        (let ((sp_1227 (c99ds-ws ctx env sp_1225)))
                                            (if sp_1227
                                                (let ((sv_1228 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1229 (c99ds-asm_operand ctx env sp_1227)))
                                                      (if sp_1229
                                                          (let ((sv_1230 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1226 sv_1228 sv_1230))
                                                                sp_1229))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1224 (> rnext_1224 rcur_1222))
                                  (rloop_1221 rnext_1224 (cons (parse-ctx-res-val ctx) racc_1223))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1223)) rcur_1222))))))
                      (if np_1220
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1220)
                          #f))))
                (if sp_1218
                    (let ((sv_1219 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1216 sv_1219))
                          sp_1218))
                    #f)))
          #f))))
      (if rdec_1231
          (c99ds-decorate-rule 'asm_operand_list ctx env pos rdec_1231 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_operand [memo]
(define (c99ds-asm_operand ctx env pos)
  (peg-ds:rule-memo ctx 'asm_operand pos
    (lambda ()
      (let ((rdec_1259 (let ((sp_1232 (let ((opt_1234 (let ((sp_1235 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
                  (if sp_1235
                      (let ((sv_1236 (parse-ctx-res-val ctx)))
                        (let ((sp_1237 (c99ds-ws ctx env sp_1235)))
                            (if sp_1237
                                (let ((sv_1238 (parse-ctx-res-val ctx)))
                                  (let ((sp_1239 (c99ds-identifier ctx env sp_1237)))
                                      (if sp_1239
                                          (let ((sv_1240 (parse-ctx-res-val ctx)))
                                            (let ((sp_1241 (c99ds-ws ctx env sp_1239)))
                                                (if sp_1241
                                                    (let ((sv_1242 (parse-ctx-res-val ctx)))
                                                      (let ((sp_1243 (peg-ds:lit1 ctx sp_1241 #\] "]" "']'")))
                                                          (if sp_1243
                                                              (let ((sv_1244 (parse-ctx-res-val ctx)))
                                                                (let ((sp_1245 (c99ds-ws ctx env sp_1243)))
                                                                    (if sp_1245
                                                                        (let ((sv_1246 (parse-ctx-res-val ctx)))
                                                                          (begin
                                                                              (parse-ctx-res-val-set! ctx (list sv_1236 sv_1238 sv_1240 sv_1242 sv_1244 sv_1246))
                                                                              sp_1245))
                                                                        #f)))
                                                              #f)))
                                                    #f)))
                                          #f)))
                                #f)))
                      #f))))
            (if opt_1234
                opt_1234
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1232
          (let ((sv_1233 (parse-ctx-res-val ctx)))
            (let ((sp_1247 (c99ds-asm_template ctx env sp_1232)))
                (if sp_1247
                    (let ((sv_1248 (parse-ctx-res-val ctx)))
                      (let ((sp_1249 (peg-ds:lit1 ctx sp_1247 #\( "(" "'('")))
                          (if sp_1249
                              (let ((sv_1250 (parse-ctx-res-val ctx)))
                                (let ((sp_1251 (c99ds-ws ctx env sp_1249)))
                                    (if sp_1251
                                        (let ((sv_1252 (parse-ctx-res-val ctx)))
                                          (let ((sp_1253 (c99ds-expr ctx env sp_1251)))
                                              (if sp_1253
                                                  (let ((sv_1254 (parse-ctx-res-val ctx)))
                                                    (let ((sp_1255 (peg-ds:lit1 ctx sp_1253 #\) ")" "')'")))
                                                        (if sp_1255
                                                            (let ((sv_1256 (parse-ctx-res-val ctx)))
                                                              (let ((sp_1257 (c99ds-ws ctx env sp_1255)))
                                                                  (if sp_1257
                                                                      (let ((sv_1258 (parse-ctx-res-val ctx)))
                                                                        (begin
                                                                            (parse-ctx-res-val-set! ctx (list sv_1233 sv_1248 sv_1250 sv_1252 sv_1254 sv_1256 sv_1258))
                                                                            sp_1257))
                                                                      #f)))
                                                            #f)))
                                                  #f)))
                                        #f)))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1259
          (c99ds-decorate-rule 'asm_operand ctx env pos rdec_1259 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: asm_clobber_list [memo]
(define (c99ds-asm_clobber_list ctx env pos)
  (peg-ds:rule-memo ctx 'asm_clobber_list pos
    (lambda ()
      (let ((rdec_1276 (let ((sp_1260 (let ((np_1262 (c99ds-asm_template ctx env pos)))
            (if np_1262
                (begin
                  (parse-ctx-res-val-set! ctx (cons 'first (parse-ctx-res-val ctx)))
                  np_1262)
                #f))))
      (if sp_1260
          (let ((sv_1261 (parse-ctx-res-val ctx)))
            (let ((sp_1263 (let ((np_1265 (let rloop_1266 ((rcur_1267 sp_1260) (racc_1268 '()))
                            (let ((rnext_1269 (let ((sp_1270 (peg-ds:lit1 ctx rcur_1267 #\, "," "','")))
                                  (if sp_1270
                                      (let ((sv_1271 (parse-ctx-res-val ctx)))
                                        (let ((sp_1272 (c99ds-ws ctx env sp_1270)))
                                            (if sp_1272
                                                (let ((sv_1273 (parse-ctx-res-val ctx)))
                                                  (let ((sp_1274 (c99ds-asm_template ctx env sp_1272)))
                                                      (if sp_1274
                                                          (let ((sv_1275 (parse-ctx-res-val ctx)))
                                                            (begin
                                                                (parse-ctx-res-val-set! ctx (list sv_1271 sv_1273 sv_1275))
                                                                sp_1274))
                                                          #f)))
                                                #f)))
                                      #f))))
                              (if (and rnext_1269 (> rnext_1269 rcur_1267))
                                  (rloop_1266 rnext_1269 (cons (parse-ctx-res-val ctx) racc_1268))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1268)) rcur_1267))))))
                      (if np_1265
                          (begin
                            (parse-ctx-res-val-set! ctx (cons 'rest (parse-ctx-res-val ctx)))
                            np_1265)
                          #f))))
                (if sp_1263
                    (let ((sv_1264 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1261 sv_1264))
                          sp_1263))
                    #f)))
          #f))))
      (if rdec_1276
          (c99ds-decorate-rule 'asm_clobber_list ctx env pos rdec_1276 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: labeled_stmt [memo]
(define (c99ds-labeled_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'labeled_stmt pos
    (lambda ()
      (let ((rdec_1315 (or
      (let ((sp_1277 (peg-ds:lit ctx pos "case" 4 #\c "'case'")))
          (if sp_1277
              (let ((sv_1278 (parse-ctx-res-val ctx)))
                (let ((sp_1279 (let ((pred_1281 (c99ds-ident_cont ctx env sp_1277)))
                          (if pred_1281
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1277)))))
                    (if sp_1279
                        (let ((sv_1280 (parse-ctx-res-val ctx)))
                          (let ((sp_1282 (c99ds-ws ctx env sp_1279)))
                              (if sp_1282
                                  (let ((sv_1283 (parse-ctx-res-val ctx)))
                                    (let ((sp_1284 (c99ds-constant_expr ctx env sp_1282)))
                                        (if sp_1284
                                            (let ((sv_1285 (parse-ctx-res-val ctx)))
                                              (let ((sp_1286 (peg-ds:lit1 ctx sp_1284 #\: ":" "':'")))
                                                  (if sp_1286
                                                      (let ((sv_1287 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1288 (c99ds-ws ctx env sp_1286)))
                                                            (if sp_1288
                                                                (let ((sv_1289 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1290 (c99ds-stmt ctx env sp_1288)))
                                                                      (if sp_1290
                                                                          (let ((sv_1291 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1278 sv_1280 sv_1283 sv_1285 sv_1287 sv_1289 sv_1291))
                                                                                sp_1290))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1292 (peg-ds:lit ctx pos "default" 7 #\d "'default'")))
          (if sp_1292
              (let ((sv_1293 (parse-ctx-res-val ctx)))
                (let ((sp_1294 (let ((pred_1296 (c99ds-ident_cont ctx env sp_1292)))
                          (if pred_1296
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1292)))))
                    (if sp_1294
                        (let ((sv_1295 (parse-ctx-res-val ctx)))
                          (let ((sp_1297 (c99ds-ws ctx env sp_1294)))
                              (if sp_1297
                                  (let ((sv_1298 (parse-ctx-res-val ctx)))
                                    (let ((sp_1299 (peg-ds:lit1 ctx sp_1297 #\: ":" "':'")))
                                        (if sp_1299
                                            (let ((sv_1300 (parse-ctx-res-val ctx)))
                                              (let ((sp_1301 (c99ds-ws ctx env sp_1299)))
                                                  (if sp_1301
                                                      (let ((sv_1302 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1303 (c99ds-stmt ctx env sp_1301)))
                                                            (if sp_1303
                                                                (let ((sv_1304 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1293 sv_1295 sv_1298 sv_1300 sv_1302 sv_1304))
                                                                      sp_1303))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1305 (c99ds-identifier ctx env pos)))
          (if sp_1305
              (let ((sv_1306 (parse-ctx-res-val ctx)))
                (let ((sp_1307 (c99ds-ws ctx env sp_1305)))
                    (if sp_1307
                        (let ((sv_1308 (parse-ctx-res-val ctx)))
                          (let ((sp_1309 (peg-ds:lit1 ctx sp_1307 #\: ":" "':'")))
                              (if sp_1309
                                  (let ((sv_1310 (parse-ctx-res-val ctx)))
                                    (let ((sp_1311 (c99ds-ws ctx env sp_1309)))
                                        (if sp_1311
                                            (let ((sv_1312 (parse-ctx-res-val ctx)))
                                              (let ((sp_1313 (c99ds-stmt ctx env sp_1311)))
                                                  (if sp_1313
                                                      (let ((sv_1314 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1306 sv_1308 sv_1310 sv_1312 sv_1314))
                                                            sp_1313))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1315
          (c99ds-decorate-rule 'labeled_stmt ctx env pos rdec_1315 (parse-ctx-res-val ctx))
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
      (let ((rdec_1366 (or
      (let ((sp_1316 (peg-ds:lit ctx pos "if" 2 #\i "'if'")))
          (if sp_1316
              (let ((sv_1317 (parse-ctx-res-val ctx)))
                (let ((sp_1318 (let ((pred_1320 (c99ds-ident_cont ctx env sp_1316)))
                          (if pred_1320
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1316)))))
                    (if sp_1318
                        (let ((sv_1319 (parse-ctx-res-val ctx)))
                          (let ((sp_1321 (c99ds-ws ctx env sp_1318)))
                              (if sp_1321
                                  (let ((sv_1322 (parse-ctx-res-val ctx)))
                                    (let ((sp_1323 (peg-ds:lit1 ctx sp_1321 #\( "(" "'('")))
                                        (if sp_1323
                                            (let ((sv_1324 (parse-ctx-res-val ctx)))
                                              (let ((sp_1325 (c99ds-ws ctx env sp_1323)))
                                                  (if sp_1325
                                                      (let ((sv_1326 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1327 (c99ds-expr ctx env sp_1325)))
                                                            (if sp_1327
                                                                (let ((sv_1328 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1329 (peg-ds:lit1 ctx sp_1327 #\) ")" "')'")))
                                                                      (if sp_1329
                                                                          (let ((sv_1330 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1331 (c99ds-ws ctx env sp_1329)))
                                                                                (if sp_1331
                                                                                    (let ((sv_1332 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1333 (c99ds-stmt ctx env sp_1331)))
                                                                                          (if sp_1333
                                                                                              (let ((sv_1334 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1335 (let ((opt_1337 (let ((sp_1338 (peg-ds:lit ctx sp_1333 "else" 4 #\e "'else'")))
                                                                                                                (if sp_1338
                                                                                                                    (let ((sv_1339 (parse-ctx-res-val ctx)))
                                                                                                                      (let ((sp_1340 (let ((pred_1342 (c99ds-ident_cont ctx env sp_1338)))
                                                                                                                                (if pred_1342
                                                                                                                                    #f
                                                                                                                                    (begin (parse-ctx-res-val-set! ctx #t) sp_1338)))))
                                                                                                                          (if sp_1340
                                                                                                                              (let ((sv_1341 (parse-ctx-res-val ctx)))
                                                                                                                                (let ((sp_1343 (c99ds-ws ctx env sp_1340)))
                                                                                                                                    (if sp_1343
                                                                                                                                        (let ((sv_1344 (parse-ctx-res-val ctx)))
                                                                                                                                          (let ((sp_1345 (c99ds-stmt ctx env sp_1343)))
                                                                                                                                              (if sp_1345
                                                                                                                                                  (let ((sv_1346 (parse-ctx-res-val ctx)))
                                                                                                                                                    (begin
                                                                                                                                                        (parse-ctx-res-val-set! ctx (list sv_1339 sv_1341 sv_1344 sv_1346))
                                                                                                                                                        sp_1345))
                                                                                                                                                  #f)))
                                                                                                                                        #f)))
                                                                                                                              #f)))
                                                                                                                    #f))))
                                                                                                          (if opt_1337
                                                                                                              opt_1337
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1333)))))
                                                                                                    (if sp_1335
                                                                                                        (let ((sv_1336 (parse-ctx-res-val ctx)))
                                                                                                          (begin
                                                                                                              (parse-ctx-res-val-set! ctx (list sv_1317 sv_1319 sv_1322 sv_1324 sv_1326 sv_1328 sv_1330 sv_1332 sv_1334 sv_1336))
                                                                                                              sp_1335))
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
      (let ((sp_1347 (peg-ds:lit ctx pos "switch" 6 #\s "'switch'")))
          (if sp_1347
              (let ((sv_1348 (parse-ctx-res-val ctx)))
                (let ((sp_1349 (let ((pred_1351 (c99ds-ident_cont ctx env sp_1347)))
                          (if pred_1351
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1347)))))
                    (if sp_1349
                        (let ((sv_1350 (parse-ctx-res-val ctx)))
                          (let ((sp_1352 (c99ds-ws ctx env sp_1349)))
                              (if sp_1352
                                  (let ((sv_1353 (parse-ctx-res-val ctx)))
                                    (let ((sp_1354 (peg-ds:lit1 ctx sp_1352 #\( "(" "'('")))
                                        (if sp_1354
                                            (let ((sv_1355 (parse-ctx-res-val ctx)))
                                              (let ((sp_1356 (c99ds-ws ctx env sp_1354)))
                                                  (if sp_1356
                                                      (let ((sv_1357 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1358 (c99ds-expr ctx env sp_1356)))
                                                            (if sp_1358
                                                                (let ((sv_1359 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1360 (peg-ds:lit1 ctx sp_1358 #\) ")" "')'")))
                                                                      (if sp_1360
                                                                          (let ((sv_1361 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1362 (c99ds-ws ctx env sp_1360)))
                                                                                (if sp_1362
                                                                                    (let ((sv_1363 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1364 (c99ds-stmt ctx env sp_1362)))
                                                                                          (if sp_1364
                                                                                              (let ((sv_1365 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1348 sv_1350 sv_1353 sv_1355 sv_1357 sv_1359 sv_1361 sv_1363 sv_1365))
                                                                                                    sp_1364))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1366
          (c99ds-decorate-rule 'selection_stmt ctx env pos rdec_1366 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: iteration_stmt [memo]
(define (c99ds-iteration_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'iteration_stmt pos
    (lambda ()
      (let ((rdec_1452 (or
      (let ((sp_1367 (peg-ds:lit ctx pos "while" 5 #\w "'while'")))
          (if sp_1367
              (let ((sv_1368 (parse-ctx-res-val ctx)))
                (let ((sp_1369 (let ((pred_1371 (c99ds-ident_cont ctx env sp_1367)))
                          (if pred_1371
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1367)))))
                    (if sp_1369
                        (let ((sv_1370 (parse-ctx-res-val ctx)))
                          (let ((sp_1372 (c99ds-ws ctx env sp_1369)))
                              (if sp_1372
                                  (let ((sv_1373 (parse-ctx-res-val ctx)))
                                    (let ((sp_1374 (peg-ds:lit1 ctx sp_1372 #\( "(" "'('")))
                                        (if sp_1374
                                            (let ((sv_1375 (parse-ctx-res-val ctx)))
                                              (let ((sp_1376 (c99ds-ws ctx env sp_1374)))
                                                  (if sp_1376
                                                      (let ((sv_1377 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1378 (c99ds-expr ctx env sp_1376)))
                                                            (if sp_1378
                                                                (let ((sv_1379 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1380 (peg-ds:lit1 ctx sp_1378 #\) ")" "')'")))
                                                                      (if sp_1380
                                                                          (let ((sv_1381 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1382 (c99ds-ws ctx env sp_1380)))
                                                                                (if sp_1382
                                                                                    (let ((sv_1383 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1384 (c99ds-stmt ctx env sp_1382)))
                                                                                          (if sp_1384
                                                                                              (let ((sv_1385 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1368 sv_1370 sv_1373 sv_1375 sv_1377 sv_1379 sv_1381 sv_1383 sv_1385))
                                                                                                    sp_1384))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1386 (peg-ds:lit ctx pos "do" 2 #\d "'do'")))
          (if sp_1386
              (let ((sv_1387 (parse-ctx-res-val ctx)))
                (let ((sp_1388 (let ((pred_1390 (c99ds-ident_cont ctx env sp_1386)))
                          (if pred_1390
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1386)))))
                    (if sp_1388
                        (let ((sv_1389 (parse-ctx-res-val ctx)))
                          (let ((sp_1391 (c99ds-ws ctx env sp_1388)))
                              (if sp_1391
                                  (let ((sv_1392 (parse-ctx-res-val ctx)))
                                    (let ((sp_1393 (c99ds-stmt ctx env sp_1391)))
                                        (if sp_1393
                                            (let ((sv_1394 (parse-ctx-res-val ctx)))
                                              (let ((sp_1395 (peg-ds:lit ctx sp_1393 "while" 5 #\w "'while'")))
                                                  (if sp_1395
                                                      (let ((sv_1396 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1397 (let ((pred_1399 (c99ds-ident_cont ctx env sp_1395)))
                                                                  (if pred_1399
                                                                      #f
                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1395)))))
                                                            (if sp_1397
                                                                (let ((sv_1398 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1400 (c99ds-ws ctx env sp_1397)))
                                                                      (if sp_1400
                                                                          (let ((sv_1401 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1402 (peg-ds:lit1 ctx sp_1400 #\( "(" "'('")))
                                                                                (if sp_1402
                                                                                    (let ((sv_1403 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1404 (c99ds-ws ctx env sp_1402)))
                                                                                          (if sp_1404
                                                                                              (let ((sv_1405 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1406 (c99ds-expr ctx env sp_1404)))
                                                                                                    (if sp_1406
                                                                                                        (let ((sv_1407 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1408 (peg-ds:lit1 ctx sp_1406 #\) ")" "')'")))
                                                                                                              (if sp_1408
                                                                                                                  (let ((sv_1409 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1410 (c99ds-ws ctx env sp_1408)))
                                                                                                                        (if sp_1410
                                                                                                                            (let ((sv_1411 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1412 (peg-ds:lit1 ctx sp_1410 #\; ";" "';'")))
                                                                                                                                  (if sp_1412
                                                                                                                                      (let ((sv_1413 (parse-ctx-res-val ctx)))
                                                                                                                                        (let ((sp_1414 (c99ds-ws ctx env sp_1412)))
                                                                                                                                            (if sp_1414
                                                                                                                                                (let ((sv_1415 (parse-ctx-res-val ctx)))
                                                                                                                                                  (begin
                                                                                                                                                      (parse-ctx-res-val-set! ctx (list sv_1387 sv_1389 sv_1392 sv_1394 sv_1396 sv_1398 sv_1401 sv_1403 sv_1405 sv_1407 sv_1409 sv_1411 sv_1413 sv_1415))
                                                                                                                                                      sp_1414))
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
      (let ((sp_1416 (peg-ds:lit ctx pos "for" 3 #\f "'for'")))
          (if sp_1416
              (let ((sv_1417 (parse-ctx-res-val ctx)))
                (let ((sp_1418 (let ((pred_1420 (c99ds-ident_cont ctx env sp_1416)))
                          (if pred_1420
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1416)))))
                    (if sp_1418
                        (let ((sv_1419 (parse-ctx-res-val ctx)))
                          (let ((sp_1421 (c99ds-ws ctx env sp_1418)))
                              (if sp_1421
                                  (let ((sv_1422 (parse-ctx-res-val ctx)))
                                    (let ((sp_1423 (peg-ds:lit1 ctx sp_1421 #\( "(" "'('")))
                                        (if sp_1423
                                            (let ((sv_1424 (parse-ctx-res-val ctx)))
                                              (let ((sp_1425 (c99ds-ws ctx env sp_1423)))
                                                  (if sp_1425
                                                      (let ((sv_1426 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1427 (or
                                                                  (c99ds-declaration ctx env sp_1425)
                                                                  (let ((sp_1429 (let ((opt_1431 (c99ds-expr ctx env sp_1425)))
                                                                            (if opt_1431
                                                                                opt_1431
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1425)))))
                                                                      (if sp_1429
                                                                          (let ((sv_1430 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1432 (peg-ds:lit1 ctx sp_1429 #\; ";" "';'")))
                                                                                (if sp_1432
                                                                                    (let ((sv_1433 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1434 (c99ds-ws ctx env sp_1432)))
                                                                                          (if sp_1434
                                                                                              (let ((sv_1435 (parse-ctx-res-val ctx)))
                                                                                                (begin
                                                                                                    (parse-ctx-res-val-set! ctx (list sv_1430 sv_1433 sv_1435))
                                                                                                    sp_1434))
                                                                                              #f)))
                                                                                    #f)))
                                                                          #f)))))
                                                            (if sp_1427
                                                                (let ((sv_1428 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1436 (let ((opt_1438 (c99ds-expr ctx env sp_1427)))
                                                                            (if opt_1438
                                                                                opt_1438
                                                                                (begin (parse-ctx-res-val-set! ctx #f) sp_1427)))))
                                                                      (if sp_1436
                                                                          (let ((sv_1437 (parse-ctx-res-val ctx)))
                                                                            (let ((sp_1439 (peg-ds:lit1 ctx sp_1436 #\; ";" "';'")))
                                                                                (if sp_1439
                                                                                    (let ((sv_1440 (parse-ctx-res-val ctx)))
                                                                                      (let ((sp_1441 (c99ds-ws ctx env sp_1439)))
                                                                                          (if sp_1441
                                                                                              (let ((sv_1442 (parse-ctx-res-val ctx)))
                                                                                                (let ((sp_1443 (let ((opt_1445 (c99ds-expr ctx env sp_1441)))
                                                                                                          (if opt_1445
                                                                                                              opt_1445
                                                                                                              (begin (parse-ctx-res-val-set! ctx #f) sp_1441)))))
                                                                                                    (if sp_1443
                                                                                                        (let ((sv_1444 (parse-ctx-res-val ctx)))
                                                                                                          (let ((sp_1446 (peg-ds:lit1 ctx sp_1443 #\) ")" "')'")))
                                                                                                              (if sp_1446
                                                                                                                  (let ((sv_1447 (parse-ctx-res-val ctx)))
                                                                                                                    (let ((sp_1448 (c99ds-ws ctx env sp_1446)))
                                                                                                                        (if sp_1448
                                                                                                                            (let ((sv_1449 (parse-ctx-res-val ctx)))
                                                                                                                              (let ((sp_1450 (c99ds-stmt ctx env sp_1448)))
                                                                                                                                  (if sp_1450
                                                                                                                                      (let ((sv_1451 (parse-ctx-res-val ctx)))
                                                                                                                                        (begin
                                                                                                                                            (parse-ctx-res-val-set! ctx (list sv_1417 sv_1419 sv_1422 sv_1424 sv_1426 sv_1428 sv_1437 sv_1440 sv_1442 sv_1444 sv_1447 sv_1449 sv_1451))
                                                                                                                                            sp_1450))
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
      (if rdec_1452
          (c99ds-decorate-rule 'iteration_stmt ctx env pos rdec_1452 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: jump_stmt [memo]
(define (c99ds-jump_stmt ctx env pos)
  (peg-ds:rule-memo ctx 'jump_stmt pos
    (lambda ()
      (let ((rdec_1504 (or
      (let ((sp_1453 (peg-ds:lit ctx pos "goto" 4 #\g "'goto'")))
          (if sp_1453
              (let ((sv_1454 (parse-ctx-res-val ctx)))
                (let ((sp_1455 (let ((pred_1457 (c99ds-ident_cont ctx env sp_1453)))
                          (if pred_1457
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1453)))))
                    (if sp_1455
                        (let ((sv_1456 (parse-ctx-res-val ctx)))
                          (let ((sp_1458 (c99ds-ws ctx env sp_1455)))
                              (if sp_1458
                                  (let ((sv_1459 (parse-ctx-res-val ctx)))
                                    (let ((sp_1460 (c99ds-identifier ctx env sp_1458)))
                                        (if sp_1460
                                            (let ((sv_1461 (parse-ctx-res-val ctx)))
                                              (let ((sp_1462 (c99ds-ws ctx env sp_1460)))
                                                  (if sp_1462
                                                      (let ((sv_1463 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1464 (peg-ds:lit1 ctx sp_1462 #\; ";" "';'")))
                                                            (if sp_1464
                                                                (let ((sv_1465 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1466 (c99ds-ws ctx env sp_1464)))
                                                                      (if sp_1466
                                                                          (let ((sv_1467 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1454 sv_1456 sv_1459 sv_1461 sv_1463 sv_1465 sv_1467))
                                                                                sp_1466))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1468 (peg-ds:lit ctx pos "continue" 8 #\c "'continue'")))
          (if sp_1468
              (let ((sv_1469 (parse-ctx-res-val ctx)))
                (let ((sp_1470 (let ((pred_1472 (c99ds-ident_cont ctx env sp_1468)))
                          (if pred_1472
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1468)))))
                    (if sp_1470
                        (let ((sv_1471 (parse-ctx-res-val ctx)))
                          (let ((sp_1473 (c99ds-ws ctx env sp_1470)))
                              (if sp_1473
                                  (let ((sv_1474 (parse-ctx-res-val ctx)))
                                    (let ((sp_1475 (peg-ds:lit1 ctx sp_1473 #\; ";" "';'")))
                                        (if sp_1475
                                            (let ((sv_1476 (parse-ctx-res-val ctx)))
                                              (let ((sp_1477 (c99ds-ws ctx env sp_1475)))
                                                  (if sp_1477
                                                      (let ((sv_1478 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1469 sv_1471 sv_1474 sv_1476 sv_1478))
                                                            sp_1477))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1479 (peg-ds:lit ctx pos "break" 5 #\b "'break'")))
          (if sp_1479
              (let ((sv_1480 (parse-ctx-res-val ctx)))
                (let ((sp_1481 (let ((pred_1483 (c99ds-ident_cont ctx env sp_1479)))
                          (if pred_1483
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1479)))))
                    (if sp_1481
                        (let ((sv_1482 (parse-ctx-res-val ctx)))
                          (let ((sp_1484 (c99ds-ws ctx env sp_1481)))
                              (if sp_1484
                                  (let ((sv_1485 (parse-ctx-res-val ctx)))
                                    (let ((sp_1486 (peg-ds:lit1 ctx sp_1484 #\; ";" "';'")))
                                        (if sp_1486
                                            (let ((sv_1487 (parse-ctx-res-val ctx)))
                                              (let ((sp_1488 (c99ds-ws ctx env sp_1486)))
                                                  (if sp_1488
                                                      (let ((sv_1489 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1480 sv_1482 sv_1485 sv_1487 sv_1489))
                                                            sp_1488))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1490 (peg-ds:lit ctx pos "return" 6 #\r "'return'")))
          (if sp_1490
              (let ((sv_1491 (parse-ctx-res-val ctx)))
                (let ((sp_1492 (let ((pred_1494 (c99ds-ident_cont ctx env sp_1490)))
                          (if pred_1494
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1490)))))
                    (if sp_1492
                        (let ((sv_1493 (parse-ctx-res-val ctx)))
                          (let ((sp_1495 (c99ds-ws ctx env sp_1492)))
                              (if sp_1495
                                  (let ((sv_1496 (parse-ctx-res-val ctx)))
                                    (let ((sp_1497 (let ((opt_1499 (c99ds-expr ctx env sp_1495)))
                                              (if opt_1499
                                                  opt_1499
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1495)))))
                                        (if sp_1497
                                            (let ((sv_1498 (parse-ctx-res-val ctx)))
                                              (let ((sp_1500 (peg-ds:lit1 ctx sp_1497 #\; ";" "';'")))
                                                  (if sp_1500
                                                      (let ((sv_1501 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1502 (c99ds-ws ctx env sp_1500)))
                                                            (if sp_1502
                                                                (let ((sv_1503 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1491 sv_1493 sv_1496 sv_1498 sv_1501 sv_1503))
                                                                      sp_1502))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1504
          (c99ds-decorate-rule 'jump_stmt ctx env pos rdec_1504 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: expr [bare]
(define (c99ds-expr ctx env pos)
  (c99ds-override-expr ctx env pos))

;;; Rule: assignment_expr [bare]
(define (c99ds-assignment_expr ctx env pos)
  (c99ds-override-assignment-expr ctx env pos))

;;; Rule: assignment_operator [bare]
(define (c99ds-assignment_operator ctx env pos)
  (let ((rdec_1510 (or
      (let ((sp_1505 (peg-ds:lit1 ctx pos #\= "=" "'='")))
          (if sp_1505
              (let ((sv_1506 (parse-ctx-res-val ctx)))
                (let ((sp_1507 (let ((pred_1509 (peg-ds:lit1 ctx sp_1505 #\= "=" "'='")))
                          (if pred_1509
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1505)))))
                    (if sp_1507
                        (let ((sv_1508 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1506 sv_1508))
                              sp_1507))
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
      (if rdec_1510
          (c99ds-decorate-rule 'assignment_operator ctx env pos rdec_1510 (parse-ctx-res-val ctx))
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
      (let ((rdec_1521 (let ((sp_1511 (c99ds-identifier ctx env pos)))
      (if sp_1511
          (let ((sv_1512 (parse-ctx-res-val ctx)))
            (let ((sp_1513 (c99ds-ws ctx env sp_1511)))
                (if sp_1513
                    (let ((sv_1514 (parse-ctx-res-val ctx)))
                      (let ((sp_1515 (let rloop_1517 ((rcur_1518 sp_1513) (racc_1519 '()))
                                (let ((rnext_1520 (c99ds-offsetof_designator_suffix ctx env rcur_1518)))
                                  (if (and rnext_1520 (> rnext_1520 rcur_1518))
                                      (rloop_1517 rnext_1520 (cons (parse-ctx-res-val ctx) racc_1519))
                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1519)) rcur_1518))))))
                          (if sp_1515
                              (let ((sv_1516 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1512 sv_1514 sv_1516))
                                    sp_1515))
                              #f)))
                    #f)))
          #f))))
      (if rdec_1521
          (c99ds-decorate-rule 'offsetof_member_designator ctx env pos rdec_1521 (parse-ctx-res-val ctx))
          #f)))))

;;; Rule: offsetof_designator_suffix [bare]
(define (c99ds-offsetof_designator_suffix ctx env pos)
  (let ((rdec_1540 (or
      (let ((sp_1522 (peg-ds:lit1 ctx pos #\. "." "'.'")))
          (if sp_1522
              (let ((sv_1523 (parse-ctx-res-val ctx)))
                (let ((sp_1524 (c99ds-ws ctx env sp_1522)))
                    (if sp_1524
                        (let ((sv_1525 (parse-ctx-res-val ctx)))
                          (let ((sp_1526 (c99ds-identifier ctx env sp_1524)))
                              (if sp_1526
                                  (let ((sv_1527 (parse-ctx-res-val ctx)))
                                    (let ((sp_1528 (c99ds-ws ctx env sp_1526)))
                                        (if sp_1528
                                            (let ((sv_1529 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1523 sv_1525 sv_1527 sv_1529))
                                                  sp_1528))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1530 (peg-ds:lit1 ctx pos #\[ "[" "'['")))
          (if sp_1530
              (let ((sv_1531 (parse-ctx-res-val ctx)))
                (let ((sp_1532 (c99ds-ws ctx env sp_1530)))
                    (if sp_1532
                        (let ((sv_1533 (parse-ctx-res-val ctx)))
                          (let ((sp_1534 (c99ds-constant_expr ctx env sp_1532)))
                              (if sp_1534
                                  (let ((sv_1535 (parse-ctx-res-val ctx)))
                                    (let ((sp_1536 (peg-ds:lit1 ctx sp_1534 #\] "]" "']'")))
                                        (if sp_1536
                                            (let ((sv_1537 (parse-ctx-res-val ctx)))
                                              (let ((sp_1538 (c99ds-ws ctx env sp_1536)))
                                                  (if sp_1538
                                                      (let ((sv_1539 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1531 sv_1533 sv_1535 sv_1537 sv_1539))
                                                            sp_1538))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f)))))
      (if rdec_1540
          (c99ds-decorate-rule 'offsetof_designator_suffix ctx env pos rdec_1540 (parse-ctx-res-val ctx))
          #f)))

;;; Rule: unary_operator [bare]
(define (c99ds-unary_operator ctx env pos)
  (let ((rdec_1561 (or
      (let ((sp_1541 (peg-ds:lit1 ctx pos #\& "&" "'&'")))
          (if sp_1541
              (let ((sv_1542 (parse-ctx-res-val ctx)))
                (let ((sp_1543 (let ((pred_1545 (peg-ds:lit1 ctx sp_1541 #\& "&" "'&'")))
                          (if pred_1545
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1541)))))
                    (if sp_1543
                        (let ((sv_1544 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1542 sv_1544))
                              sp_1543))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\* "*" "'*'")
      (let ((sp_1546 (peg-ds:lit1 ctx pos #\+ "+" "'+'")))
          (if sp_1546
              (let ((sv_1547 (parse-ctx-res-val ctx)))
                (let ((sp_1548 (let ((pred_1550 (peg-ds:lit1 ctx sp_1546 #\+ "+" "'+'")))
                          (if pred_1550
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1546)))))
                    (if sp_1548
                        (let ((sv_1549 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1547 sv_1549))
                              sp_1548))
                        #f)))
              #f))
      (let ((sp_1551 (peg-ds:lit1 ctx pos #\- "-" "'-'")))
          (if sp_1551
              (let ((sv_1552 (parse-ctx-res-val ctx)))
                (let ((sp_1553 (let ((pred_1555 (peg-ds:lit1 ctx sp_1551 #\- "-" "'-'")))
                          (if pred_1555
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1551)))))
                    (if sp_1553
                        (let ((sv_1554 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1552 sv_1554))
                              sp_1553))
                        #f)))
              #f))
      (peg-ds:lit1 ctx pos #\~ "~" "'~'")
      (let ((sp_1556 (peg-ds:lit1 ctx pos #\! "!" "'!'")))
          (if sp_1556
              (let ((sv_1557 (parse-ctx-res-val ctx)))
                (let ((sp_1558 (let ((pred_1560 (peg-ds:lit1 ctx sp_1556 #\= "=" "'='")))
                          (if pred_1560
                              #f
                              (begin (parse-ctx-res-val-set! ctx #t) sp_1556)))))
                    (if sp_1558
                        (let ((sv_1559 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1557 sv_1559))
                              sp_1558))
                        #f)))
              #f)))))
      (if rdec_1561
          (c99ds-decorate-rule 'unary_operator ctx env pos rdec_1561 (parse-ctx-res-val ctx))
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
      (let ((sp_1562 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1562
              (let ((sv_1563 (parse-ctx-res-val ctx)))
                (let ((sp_1564 (let rloop_1566 ((rcur_1567 sp_1562) (racc_1568 '()))
                          (let ((rnext_1569 (peg-ds:char-class ctx rcur_1567 *c99ds-cc-2* "[0-9a-fA-F]")))
                            (if (and rnext_1569 (> rnext_1569 rcur_1567))
                                (rloop_1566 rnext_1569 (cons (parse-ctx-res-val ctx) racc_1568))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1568)) rcur_1567))))))
                    (if sp_1564
                        (let ((sv_1565 (parse-ctx-res-val ctx)))
                          (let ((sp_1570 (peg-ds:lit1 ctx sp_1564 #\. "." "'.'")))
                              (if sp_1570
                                  (let ((sv_1571 (parse-ctx-res-val ctx)))
                                    (let ((sp_1572 (let ((rp1_1578 (peg-ds:char-class ctx sp_1570 *c99ds-cc-2* "[0-9a-fA-F]")))
                                              (if rp1_1578
                                                  (let ((rv1_1579 (parse-ctx-res-val ctx)))
                                                    (if (<= rp1_1578 sp_1570)
                                                        (begin (parse-ctx-res-val-set! ctx (list rv1_1579)) rp1_1578)
                                                        (let rloop_1574 ((rcur_1575 rp1_1578) (racc_1576 (list rv1_1579)))
                                                          (let ((rnext_1577 (peg-ds:char-class ctx rcur_1575 *c99ds-cc-2* "[0-9a-fA-F]")))
                                                            (if (and rnext_1577 (> rnext_1577 rcur_1575))
                                                                (rloop_1574 rnext_1577 (cons (parse-ctx-res-val ctx) racc_1576))
                                                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1576)) rcur_1575))))))
                                                  #f))))
                                        (if sp_1572
                                            (let ((sv_1573 (parse-ctx-res-val ctx)))
                                              (let ((sp_1580 (c99ds-binary_exponent ctx env sp_1572)))
                                                  (if sp_1580
                                                      (let ((sv_1581 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1582 (let ((opt_1584 (c99ds-float_suffix ctx env sp_1580)))
                                                                  (if opt_1584
                                                                      opt_1584
                                                                      (begin (parse-ctx-res-val-set! ctx #f) sp_1580)))))
                                                            (if sp_1582
                                                                (let ((sv_1583 (parse-ctx-res-val ctx)))
                                                                  (let ((sp_1585 (let ((pred_1587 (c99ds-ident_cont ctx env sp_1582)))
                                                                            (if pred_1587
                                                                                #f
                                                                                (begin (parse-ctx-res-val-set! ctx #t) sp_1582)))))
                                                                      (if sp_1585
                                                                          (let ((sv_1586 (parse-ctx-res-val ctx)))
                                                                            (begin
                                                                                (parse-ctx-res-val-set! ctx (list sv_1563 sv_1565 sv_1571 sv_1573 sv_1581 sv_1583 sv_1586))
                                                                                sp_1585))
                                                                          #f)))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1588 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1588
              (let ((sv_1589 (parse-ctx-res-val ctx)))
                (let ((sp_1590 (let ((rp1_1596 (peg-ds:char-class ctx sp_1588 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1596
                              (let ((rv1_1597 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1596 sp_1588)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1597)) rp1_1596)
                                    (let rloop_1592 ((rcur_1593 rp1_1596) (racc_1594 (list rv1_1597)))
                                      (let ((rnext_1595 (peg-ds:char-class ctx rcur_1593 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1595 (> rnext_1595 rcur_1593))
                                            (rloop_1592 rnext_1595 (cons (parse-ctx-res-val ctx) racc_1594))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1594)) rcur_1593))))))
                              #f))))
                    (if sp_1590
                        (let ((sv_1591 (parse-ctx-res-val ctx)))
                          (let ((sp_1598 (let ((opt_1600 (peg-ds:lit1 ctx sp_1590 #\. "." "'.'")))
                                    (if opt_1600
                                        opt_1600
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1590)))))
                              (if sp_1598
                                  (let ((sv_1599 (parse-ctx-res-val ctx)))
                                    (let ((sp_1601 (c99ds-binary_exponent ctx env sp_1598)))
                                        (if sp_1601
                                            (let ((sv_1602 (parse-ctx-res-val ctx)))
                                              (let ((sp_1603 (let ((opt_1605 (c99ds-float_suffix ctx env sp_1601)))
                                                        (if opt_1605
                                                            opt_1605
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1601)))))
                                                  (if sp_1603
                                                      (let ((sv_1604 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1606 (let ((pred_1608 (c99ds-ident_cont ctx env sp_1603)))
                                                                  (if pred_1608
                                                                      #f
                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1603)))))
                                                            (if sp_1606
                                                                (let ((sv_1607 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1589 sv_1591 sv_1599 sv_1602 sv_1604 sv_1607))
                                                                      sp_1606))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1609 (let rloop_1611 ((rcur_1612 pos) (racc_1613 '()))
                (let ((rnext_1614 (peg-ds:char-class ctx rcur_1612 *c99ds-cc-3* "[0-9]")))
                  (if (and rnext_1614 (> rnext_1614 rcur_1612))
                      (rloop_1611 rnext_1614 (cons (parse-ctx-res-val ctx) racc_1613))
                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1613)) rcur_1612))))))
          (if sp_1609
              (let ((sv_1610 (parse-ctx-res-val ctx)))
                (let ((sp_1615 (peg-ds:lit1 ctx sp_1609 #\. "." "'.'")))
                    (if sp_1615
                        (let ((sv_1616 (parse-ctx-res-val ctx)))
                          (let ((sp_1617 (let ((rp1_1623 (peg-ds:char-class ctx sp_1615 *c99ds-cc-3* "[0-9]")))
                                    (if rp1_1623
                                        (let ((rv1_1624 (parse-ctx-res-val ctx)))
                                          (if (<= rp1_1623 sp_1615)
                                              (begin (parse-ctx-res-val-set! ctx (list rv1_1624)) rp1_1623)
                                              (let rloop_1619 ((rcur_1620 rp1_1623) (racc_1621 (list rv1_1624)))
                                                (let ((rnext_1622 (peg-ds:char-class ctx rcur_1620 *c99ds-cc-3* "[0-9]")))
                                                  (if (and rnext_1622 (> rnext_1622 rcur_1620))
                                                      (rloop_1619 rnext_1622 (cons (parse-ctx-res-val ctx) racc_1621))
                                                      (begin (parse-ctx-res-val-set! ctx (reverse racc_1621)) rcur_1620))))))
                                        #f))))
                              (if sp_1617
                                  (let ((sv_1618 (parse-ctx-res-val ctx)))
                                    (let ((sp_1625 (let ((opt_1627 (c99ds-decimal_exponent ctx env sp_1617)))
                                              (if opt_1627
                                                  opt_1627
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1617)))))
                                        (if sp_1625
                                            (let ((sv_1626 (parse-ctx-res-val ctx)))
                                              (let ((sp_1628 (let ((opt_1630 (c99ds-float_suffix ctx env sp_1625)))
                                                        (if opt_1630
                                                            opt_1630
                                                            (begin (parse-ctx-res-val-set! ctx #f) sp_1625)))))
                                                  (if sp_1628
                                                      (let ((sv_1629 (parse-ctx-res-val ctx)))
                                                        (let ((sp_1631 (let ((pred_1633 (c99ds-ident_cont ctx env sp_1628)))
                                                                  (if pred_1633
                                                                      #f
                                                                      (begin (parse-ctx-res-val-set! ctx #t) sp_1628)))))
                                                            (if sp_1631
                                                                (let ((sv_1632 (parse-ctx-res-val ctx)))
                                                                  (begin
                                                                      (parse-ctx-res-val-set! ctx (list sv_1610 sv_1616 sv_1618 sv_1626 sv_1629 sv_1632))
                                                                      sp_1631))
                                                                #f)))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1634 (let ((rp1_1640 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1640
                    (let ((rv1_1641 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1640 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1641)) rp1_1640)
                          (let rloop_1636 ((rcur_1637 rp1_1640) (racc_1638 (list rv1_1641)))
                            (let ((rnext_1639 (peg-ds:char-class ctx rcur_1637 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1639 (> rnext_1639 rcur_1637))
                                  (rloop_1636 rnext_1639 (cons (parse-ctx-res-val ctx) racc_1638))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1638)) rcur_1637))))))
                    #f))))
          (if sp_1634
              (let ((sv_1635 (parse-ctx-res-val ctx)))
                (let ((sp_1642 (peg-ds:lit1 ctx sp_1634 #\. "." "'.'")))
                    (if sp_1642
                        (let ((sv_1643 (parse-ctx-res-val ctx)))
                          (let ((sp_1644 (let ((opt_1646 (c99ds-decimal_exponent ctx env sp_1642)))
                                    (if opt_1646
                                        opt_1646
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1642)))))
                              (if sp_1644
                                  (let ((sv_1645 (parse-ctx-res-val ctx)))
                                    (let ((sp_1647 (let ((opt_1649 (c99ds-float_suffix ctx env sp_1644)))
                                              (if opt_1649
                                                  opt_1649
                                                  (begin (parse-ctx-res-val-set! ctx #f) sp_1644)))))
                                        (if sp_1647
                                            (let ((sv_1648 (parse-ctx-res-val ctx)))
                                              (let ((sp_1650 (let ((pred_1652 (c99ds-ident_cont ctx env sp_1647)))
                                                        (if pred_1652
                                                            #f
                                                            (begin (parse-ctx-res-val-set! ctx #t) sp_1647)))))
                                                  (if sp_1650
                                                      (let ((sv_1651 (parse-ctx-res-val ctx)))
                                                        (begin
                                                            (parse-ctx-res-val-set! ctx (list sv_1635 sv_1643 sv_1645 sv_1648 sv_1651))
                                                            sp_1650))
                                                      #f)))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1653 (let ((rp1_1659 (peg-ds:char-class ctx pos *c99ds-cc-3* "[0-9]")))
                (if rp1_1659
                    (let ((rv1_1660 (parse-ctx-res-val ctx)))
                      (if (<= rp1_1659 pos)
                          (begin (parse-ctx-res-val-set! ctx (list rv1_1660)) rp1_1659)
                          (let rloop_1655 ((rcur_1656 rp1_1659) (racc_1657 (list rv1_1660)))
                            (let ((rnext_1658 (peg-ds:char-class ctx rcur_1656 *c99ds-cc-3* "[0-9]")))
                              (if (and rnext_1658 (> rnext_1658 rcur_1656))
                                  (rloop_1655 rnext_1658 (cons (parse-ctx-res-val ctx) racc_1657))
                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1657)) rcur_1656))))))
                    #f))))
          (if sp_1653
              (let ((sv_1654 (parse-ctx-res-val ctx)))
                (let ((sp_1661 (c99ds-decimal_exponent ctx env sp_1653)))
                    (if sp_1661
                        (let ((sv_1662 (parse-ctx-res-val ctx)))
                          (let ((sp_1663 (let ((opt_1665 (c99ds-float_suffix ctx env sp_1661)))
                                    (if opt_1665
                                        opt_1665
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1661)))))
                              (if sp_1663
                                  (let ((sv_1664 (parse-ctx-res-val ctx)))
                                    (let ((sp_1666 (let ((pred_1668 (c99ds-ident_cont ctx env sp_1663)))
                                              (if pred_1668
                                                  #f
                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1663)))))
                                        (if sp_1666
                                            (let ((sv_1667 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1654 sv_1662 sv_1664 sv_1667))
                                                  sp_1666))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: decimal_exponent [bare]
(define (c99ds-decimal_exponent ctx env pos)
  (let ((sp_1669 (or
            (peg-ds:lit1 ctx pos #\e "e" "'e'")
            (peg-ds:lit1 ctx pos #\E "E" "'E'"))))
      (if sp_1669
          (let ((sv_1670 (parse-ctx-res-val ctx)))
            (let ((sp_1671 (let ((opt_1673 (or
                            (peg-ds:lit1 ctx sp_1669 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1669 #\- "-" "'-'"))))
                      (if opt_1673
                          opt_1673
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1669)))))
                (if sp_1671
                    (let ((sv_1672 (parse-ctx-res-val ctx)))
                      (let ((sp_1674 (let ((rp1_1680 (peg-ds:char-class ctx sp_1671 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1680
                                    (let ((rv1_1681 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1680 sp_1671)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1681)) rp1_1680)
                                          (let rloop_1676 ((rcur_1677 rp1_1680) (racc_1678 (list rv1_1681)))
                                            (let ((rnext_1679 (peg-ds:char-class ctx rcur_1677 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1679 (> rnext_1679 rcur_1677))
                                                  (rloop_1676 rnext_1679 (cons (parse-ctx-res-val ctx) racc_1678))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1678)) rcur_1677))))))
                                    #f))))
                          (if sp_1674
                              (let ((sv_1675 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1670 sv_1672 sv_1675))
                                    sp_1674))
                              #f)))
                    #f)))
          #f)))

;;; Rule: binary_exponent [bare]
(define (c99ds-binary_exponent ctx env pos)
  (let ((sp_1682 (or
            (peg-ds:lit1 ctx pos #\p "p" "'p'")
            (peg-ds:lit1 ctx pos #\P "P" "'P'"))))
      (if sp_1682
          (let ((sv_1683 (parse-ctx-res-val ctx)))
            (let ((sp_1684 (let ((opt_1686 (or
                            (peg-ds:lit1 ctx sp_1682 #\+ "+" "'+'")
                            (peg-ds:lit1 ctx sp_1682 #\- "-" "'-'"))))
                      (if opt_1686
                          opt_1686
                          (begin (parse-ctx-res-val-set! ctx #f) sp_1682)))))
                (if sp_1684
                    (let ((sv_1685 (parse-ctx-res-val ctx)))
                      (let ((sp_1687 (let ((rp1_1693 (peg-ds:char-class ctx sp_1684 *c99ds-cc-3* "[0-9]")))
                                (if rp1_1693
                                    (let ((rv1_1694 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1693 sp_1684)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1694)) rp1_1693)
                                          (let rloop_1689 ((rcur_1690 rp1_1693) (racc_1691 (list rv1_1694)))
                                            (let ((rnext_1692 (peg-ds:char-class ctx rcur_1690 *c99ds-cc-3* "[0-9]")))
                                              (if (and rnext_1692 (> rnext_1692 rcur_1690))
                                                  (rloop_1689 rnext_1692 (cons (parse-ctx-res-val ctx) racc_1691))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1691)) rcur_1690))))))
                                    #f))))
                          (if sp_1687
                              (let ((sv_1688 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1683 sv_1685 sv_1688))
                                    sp_1687))
                              #f)))
                    #f)))
          #f)))

;;; Rule: float_suffix [bare]
(define (c99ds-float_suffix ctx env pos)
  (or
      (let ((sp_1695 (or
                (peg-ds:lit1 ctx pos #\f "f" "'f'")
                (peg-ds:lit1 ctx pos #\F "F" "'F'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1695
              (let ((sv_1696 (parse-ctx-res-val ctx)))
                (let ((sp_1697 (let ((opt_1699 (or
                                (peg-ds:lit1 ctx sp_1695 #\i "i" "'i'")
                                (peg-ds:lit1 ctx sp_1695 #\I "I" "'I'")
                                (peg-ds:lit1 ctx sp_1695 #\j "j" "'j'")
                                (peg-ds:lit1 ctx sp_1695 #\J "J" "'J'"))))
                          (if opt_1699
                              opt_1699
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1695)))))
                    (if sp_1697
                        (let ((sv_1698 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1696 sv_1698))
                              sp_1697))
                        #f)))
              #f))
      (let ((sp_1700 (or
                (peg-ds:lit1 ctx pos #\i "i" "'i'")
                (peg-ds:lit1 ctx pos #\I "I" "'I'")
                (peg-ds:lit1 ctx pos #\j "j" "'j'")
                (peg-ds:lit1 ctx pos #\J "J" "'J'"))))
          (if sp_1700
              (let ((sv_1701 (parse-ctx-res-val ctx)))
                (let ((sp_1702 (let ((opt_1704 (or
                                (peg-ds:lit1 ctx sp_1700 #\f "f" "'f'")
                                (peg-ds:lit1 ctx sp_1700 #\F "F" "'F'")
                                (peg-ds:lit1 ctx sp_1700 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1700 #\L "L" "'L'"))))
                          (if opt_1704
                              opt_1704
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1700)))))
                    (if sp_1702
                        (let ((sv_1703 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1701 sv_1703))
                              sp_1702))
                        #f)))
              #f))))

;;; Rule: integer_constant [bare]
(define (c99ds-integer_constant ctx env pos)
  (or
      (let ((sp_1705 (or
                (peg-ds:lit ctx pos "0x" 2 #\0 "'0x'")
                (peg-ds:lit ctx pos "0X" 2 #\0 "'0X'"))))
          (if sp_1705
              (let ((sv_1706 (parse-ctx-res-val ctx)))
                (let ((sp_1707 (let ((rp1_1713 (peg-ds:char-class ctx sp_1705 *c99ds-cc-2* "[0-9a-fA-F]")))
                          (if rp1_1713
                              (let ((rv1_1714 (parse-ctx-res-val ctx)))
                                (if (<= rp1_1713 sp_1705)
                                    (begin (parse-ctx-res-val-set! ctx (list rv1_1714)) rp1_1713)
                                    (let rloop_1709 ((rcur_1710 rp1_1713) (racc_1711 (list rv1_1714)))
                                      (let ((rnext_1712 (peg-ds:char-class ctx rcur_1710 *c99ds-cc-2* "[0-9a-fA-F]")))
                                        (if (and rnext_1712 (> rnext_1712 rcur_1710))
                                            (rloop_1709 rnext_1712 (cons (parse-ctx-res-val ctx) racc_1711))
                                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1711)) rcur_1710))))))
                              #f))))
                    (if sp_1707
                        (let ((sv_1708 (parse-ctx-res-val ctx)))
                          (let ((sp_1715 (let ((opt_1717 (c99ds-integer_suffix ctx env sp_1707)))
                                    (if opt_1717
                                        opt_1717
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1707)))))
                              (if sp_1715
                                  (let ((sv_1716 (parse-ctx-res-val ctx)))
                                    (let ((sp_1718 (let ((pred_1720 (c99ds-ident_cont ctx env sp_1715)))
                                              (if pred_1720
                                                  #f
                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1715)))))
                                        (if sp_1718
                                            (let ((sv_1719 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1706 sv_1708 sv_1716 sv_1719))
                                                  sp_1718))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1721 (peg-ds:lit1 ctx pos #\0 "0" "'0'")))
          (if sp_1721
              (let ((sv_1722 (parse-ctx-res-val ctx)))
                (let ((sp_1723 (let rloop_1725 ((rcur_1726 sp_1721) (racc_1727 '()))
                          (let ((rnext_1728 (peg-ds:char-class ctx rcur_1726 *c99ds-cc-4* "[0-7]")))
                            (if (and rnext_1728 (> rnext_1728 rcur_1726))
                                (rloop_1725 rnext_1728 (cons (parse-ctx-res-val ctx) racc_1727))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1727)) rcur_1726))))))
                    (if sp_1723
                        (let ((sv_1724 (parse-ctx-res-val ctx)))
                          (let ((sp_1729 (let ((opt_1731 (c99ds-integer_suffix ctx env sp_1723)))
                                    (if opt_1731
                                        opt_1731
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1723)))))
                              (if sp_1729
                                  (let ((sv_1730 (parse-ctx-res-val ctx)))
                                    (let ((sp_1732 (let ((pred_1734 (c99ds-ident_cont ctx env sp_1729)))
                                              (if pred_1734
                                                  #f
                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1729)))))
                                        (if sp_1732
                                            (let ((sv_1733 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1722 sv_1724 sv_1730 sv_1733))
                                                  sp_1732))
                                            #f)))
                                  #f)))
                        #f)))
              #f))
      (let ((sp_1735 (peg-ds:char-class ctx pos *c99ds-cc-5* "[1-9]")))
          (if sp_1735
              (let ((sv_1736 (parse-ctx-res-val ctx)))
                (let ((sp_1737 (let rloop_1739 ((rcur_1740 sp_1735) (racc_1741 '()))
                          (let ((rnext_1742 (peg-ds:char-class ctx rcur_1740 *c99ds-cc-3* "[0-9]")))
                            (if (and rnext_1742 (> rnext_1742 rcur_1740))
                                (rloop_1739 rnext_1742 (cons (parse-ctx-res-val ctx) racc_1741))
                                (begin (parse-ctx-res-val-set! ctx (reverse racc_1741)) rcur_1740))))))
                    (if sp_1737
                        (let ((sv_1738 (parse-ctx-res-val ctx)))
                          (let ((sp_1743 (let ((opt_1745 (c99ds-integer_suffix ctx env sp_1737)))
                                    (if opt_1745
                                        opt_1745
                                        (begin (parse-ctx-res-val-set! ctx #f) sp_1737)))))
                              (if sp_1743
                                  (let ((sv_1744 (parse-ctx-res-val ctx)))
                                    (let ((sp_1746 (let ((pred_1748 (c99ds-ident_cont ctx env sp_1743)))
                                              (if pred_1748
                                                  #f
                                                  (begin (parse-ctx-res-val-set! ctx #t) sp_1743)))))
                                        (if sp_1746
                                            (let ((sv_1747 (parse-ctx-res-val ctx)))
                                              (begin
                                                  (parse-ctx-res-val-set! ctx (list sv_1736 sv_1738 sv_1744 sv_1747))
                                                  sp_1746))
                                            #f)))
                                  #f)))
                        #f)))
              #f))))

;;; Rule: integer_suffix [bare]
(define (c99ds-integer_suffix ctx env pos)
  (or
      (let ((sp_1749 (or
                (peg-ds:lit1 ctx pos #\u "u" "'u'")
                (peg-ds:lit1 ctx pos #\U "U" "'U'"))))
          (if sp_1749
              (let ((sv_1750 (parse-ctx-res-val ctx)))
                (let ((sp_1751 (let ((opt_1753 (or
                                (peg-ds:lit ctx sp_1749 "ll" 2 #\l "'ll'")
                                (peg-ds:lit ctx sp_1749 "LL" 2 #\L "'LL'")
                                (peg-ds:lit1 ctx sp_1749 #\l "l" "'l'")
                                (peg-ds:lit1 ctx sp_1749 #\L "L" "'L'"))))
                          (if opt_1753
                              opt_1753
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1749)))))
                    (if sp_1751
                        (let ((sv_1752 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1750 sv_1752))
                              sp_1751))
                        #f)))
              #f))
      (let ((sp_1754 (or
                (peg-ds:lit ctx pos "ll" 2 #\l "'ll'")
                (peg-ds:lit ctx pos "LL" 2 #\L "'LL'")
                (peg-ds:lit1 ctx pos #\l "l" "'l'")
                (peg-ds:lit1 ctx pos #\L "L" "'L'"))))
          (if sp_1754
              (let ((sv_1755 (parse-ctx-res-val ctx)))
                (let ((sp_1756 (let ((opt_1758 (or
                                (peg-ds:lit1 ctx sp_1754 #\u "u" "'u'")
                                (peg-ds:lit1 ctx sp_1754 #\U "U" "'U'"))))
                          (if opt_1758
                              opt_1758
                              (begin (parse-ctx-res-val-set! ctx #f) sp_1754)))))
                    (if sp_1756
                        (let ((sv_1757 (parse-ctx-res-val ctx)))
                          (begin
                              (parse-ctx-res-val-set! ctx (list sv_1755 sv_1757))
                              sp_1756))
                        #f)))
              #f))))

;;; Rule: char_constant [bare]
(define (c99ds-char_constant ctx env pos)
  (let ((sp_1759 (let ((opt_1761 (peg-ds:lit1 ctx pos #\L "L" "'L'")))
            (if opt_1761
                opt_1761
                (begin (parse-ctx-res-val-set! ctx #f) pos)))))
      (if sp_1759
          (let ((sv_1760 (parse-ctx-res-val ctx)))
            (let ((sp_1762 (peg-ds:lit1 ctx sp_1759 #\' "'" "'''")))
                (if sp_1762
                    (let ((sv_1763 (parse-ctx-res-val ctx)))
                      (let ((sp_1764 (let ((rp1_1770 (or
                                      (c99ds-escape_seq ctx env sp_1762)
                                      (peg-ds:char-class ctx sp_1762 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                (if rp1_1770
                                    (let ((rv1_1771 (parse-ctx-res-val ctx)))
                                      (if (<= rp1_1770 sp_1762)
                                          (begin (parse-ctx-res-val-set! ctx (list rv1_1771)) rp1_1770)
                                          (let rloop_1766 ((rcur_1767 rp1_1770) (racc_1768 (list rv1_1771)))
                                            (let ((rnext_1769 (or
                                              (c99ds-escape_seq ctx env rcur_1767)
                                              (peg-ds:char-class ctx rcur_1767 *c99ds-cc-6* "[^'\\\\\\r\\n]"))))
                                              (if (and rnext_1769 (> rnext_1769 rcur_1767))
                                                  (rloop_1766 rnext_1769 (cons (parse-ctx-res-val ctx) racc_1768))
                                                  (begin (parse-ctx-res-val-set! ctx (reverse racc_1768)) rcur_1767))))))
                                    #f))))
                          (if sp_1764
                              (let ((sv_1765 (parse-ctx-res-val ctx)))
                                (let ((sp_1772 (peg-ds:lit1 ctx sp_1764 #\' "'" "'''")))
                                    (if sp_1772
                                        (let ((sv_1773 (parse-ctx-res-val ctx)))
                                          (begin
                                              (parse-ctx-res-val-set! ctx (list sv_1760 sv_1763 sv_1765 sv_1773))
                                              sp_1772))
                                        #f)))
                              #f)))
                    #f)))
          #f)))

;;; Rule: string_literal [bare]
(define (c99ds-string_literal ctx env pos)
  (c99ds-leaf-string-literal ctx env pos))

;;; Rule: escape_seq [bare]
(define (c99ds-escape_seq ctx env pos)
  (let ((sp_1774 (peg-ds:lit1 ctx pos #\\ "\\" "'\\'")))
      (if sp_1774
          (let ((sv_1775 (parse-ctx-res-val ctx)))
            (let ((sp_1776 (peg-ds:any-char ctx sp_1774)))
                (if sp_1776
                    (let ((sv_1777 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1775 sv_1777))
                          sp_1776))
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
      (let ((np_1778 (c99ds-char_constant ctx env pos)))
          (if np_1778
              (begin
                (parse-ctx-res-val-set! ctx (cons 'ch (parse-ctx-res-val ctx)))
                np_1778)
              #f))
      (let ((np_1779 (c99ds-string_literal ctx env pos)))
          (if np_1779
              (begin
                (parse-ctx-res-val-set! ctx (cons 'str (parse-ctx-res-val ctx)))
                np_1779)
              #f))
      (let ((np_1780 (c99ds-c99_keyword ctx env pos)))
          (if np_1780
              (begin
                (parse-ctx-res-val-set! ctx (cons 'kw (parse-ctx-res-val ctx)))
                np_1780)
              #f))
      (let ((np_1781 (c99ds-identifier ctx env pos)))
          (if np_1781
              (begin
                (parse-ctx-res-val-set! ctx (cons 'id (parse-ctx-res-val ctx)))
                np_1781)
              #f))
      (let ((np_1782 (c99ds-float_constant ctx env pos)))
          (if np_1782
              (begin
                (parse-ctx-res-val-set! ctx (cons 'flt (parse-ctx-res-val ctx)))
                np_1782)
              #f))
      (let ((np_1783 (c99ds-integer_constant ctx env pos)))
          (if np_1783
              (begin
                (parse-ctx-res-val-set! ctx (cons 'int (parse-ctx-res-val ctx)))
                np_1783)
              #f))
      (let ((np_1784 (c99ds-c99_punctuator ctx env pos)))
          (if np_1784
              (begin
                (parse-ctx-res-val-set! ctx (cons 'punct (parse-ctx-res-val ctx)))
                np_1784)
              #f))))

;;; Rule: ws [bare]
(define (c99ds-ws ctx env pos)
  (c99ds-leaf-ws ctx env pos))

;;; Rule: line_comment [bare]
(define (c99ds-line_comment ctx env pos)
  (let ((sp_1785 (peg-ds:lit ctx pos "//" 2 #\/ "'//'")))
      (if sp_1785
          (let ((sv_1786 (parse-ctx-res-val ctx)))
            (let ((sp_1787 (let rloop_1789 ((rcur_1790 sp_1785) (racc_1791 '()))
                      (let ((rnext_1792 (peg-ds:char-class ctx rcur_1790 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1792 (> rnext_1792 rcur_1790))
                            (rloop_1789 rnext_1792 (cons (parse-ctx-res-val ctx) racc_1791))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1791)) rcur_1790))))))
                (if sp_1787
                    (let ((sv_1788 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1786 sv_1788))
                          sp_1787))
                    #f)))
          #f)))

;;; Rule: block_comment [bare]
(define (c99ds-block_comment ctx env pos)
  (let ((sp_1793 (peg-ds:lit ctx pos "/*" 2 #\/ "'/*'")))
      (if sp_1793
          (let ((sv_1794 (parse-ctx-res-val ctx)))
            (let ((sp_1795 (let rloop_1797 ((rcur_1798 sp_1793) (racc_1799 '()))
                      (let ((rnext_1800 (let ((sp_1801 (let ((pred_1803 (peg-ds:lit ctx rcur_1798 "*/" 2 #\* "'*/'")))
                                  (if pred_1803
                                      #f
                                      (begin (parse-ctx-res-val-set! ctx #t) rcur_1798)))))
                            (if sp_1801
                                (let ((sv_1802 (parse-ctx-res-val ctx)))
                                  (let ((sp_1804 (peg-ds:any-char ctx sp_1801)))
                                      (if sp_1804
                                          (let ((sv_1805 (parse-ctx-res-val ctx)))
                                            (begin
                                                (parse-ctx-res-val-set! ctx (list sv_1802 sv_1805))
                                                sp_1804))
                                          #f)))
                                #f))))
                        (if (and rnext_1800 (> rnext_1800 rcur_1798))
                            (rloop_1797 rnext_1800 (cons (parse-ctx-res-val ctx) racc_1799))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1799)) rcur_1798))))))
                (if sp_1795
                    (let ((sv_1796 (parse-ctx-res-val ctx)))
                      (let ((sp_1806 (peg-ds:lit ctx sp_1795 "*/" 2 #\* "'*/'")))
                          (if sp_1806
                              (let ((sv_1807 (parse-ctx-res-val ctx)))
                                (begin
                                    (parse-ctx-res-val-set! ctx (list sv_1794 sv_1796 sv_1807))
                                    sp_1806))
                              #f)))
                    #f)))
          #f)))

;;; Rule: pp_line [bare]
(define (c99ds-pp_line ctx env pos)
  (let ((sp_1808 (peg-ds:lit1 ctx pos #\# "#" "'#'")))
      (if sp_1808
          (let ((sv_1809 (parse-ctx-res-val ctx)))
            (let ((sp_1810 (let rloop_1812 ((rcur_1813 sp_1808) (racc_1814 '()))
                      (let ((rnext_1815 (peg-ds:char-class ctx rcur_1813 *c99ds-cc-9* "[^\\r\\n]")))
                        (if (and rnext_1815 (> rnext_1815 rcur_1813))
                            (rloop_1812 rnext_1815 (cons (parse-ctx-res-val ctx) racc_1814))
                            (begin (parse-ctx-res-val-set! ctx (reverse racc_1814)) rcur_1813))))))
                (if sp_1810
                    (let ((sv_1811 (parse-ctx-res-val ctx)))
                      (begin
                          (parse-ctx-res-val-set! ctx (list sv_1809 sv_1811))
                          sp_1810))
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
