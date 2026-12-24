;;; =======================================================================
;;; Proteus Standard Library: Conditions (SRFI 35)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 Core Record Types

(define-record-type <condition-type>
  (%make-cond-type id parent fields all-fields)
  condition-type?
  (id %ct-id)
  (parent %ct-parent)
  (fields %ct-fields)
  (all-fields %ct-all-fields))

(define-record-type <simple-condition>
  (%make-simple-cond type alist)
  %simple-cond?
  (type %sc-type)
  (alist %sc-alist))

(define-record-type <compound-condition>
  (%make-compound-cond components)
  %compound-cond?
  (components %cc-components))

(define (%srfi35-native-condition? obj)
  (or (%simple-cond? obj) (%compound-cond? obj)))

(define (condition? obj)
  (or (%srfi35-native-condition? obj)
      (%r7rs-raw-error-object? obj)))

;; §2 Subtype & Field Validation Helpers

(define (%condition-subtype? ct target)
  (cond
    ((not ct) #f)
    ((eq? ct target) #t)
    (else (%condition-subtype? (%ct-parent ct) target))))

(define (%r7rs-error->components obj)
  (list (%make-simple-cond &error '())
        (%make-simple-cond &message (list (cons 'message (error-object-message obj))))))

(define (%condition-components c)
  (cond
    ((%simple-cond? c) (list c))
    ((%compound-cond? c) (%cc-components c))
    ((%r7rs-raw-error-object? c) (%r7rs-error->components c))
    (else '())))

(define (%condition-check-type who ct)
  (if (not (condition-type? ct))
      (error (string-append who ": expected a condition-type") ct)))

(define (%condition-check-cond who c)
  (if (not (condition? c))
      (error (string-append who ": expected a condition") c)))

;; §3 Condition Type & Condition Constructors

(define (make-condition-type id parent field-names)
  (if (not (symbol? id))
      (error "make-condition-type: expected symbol id" id))
  (%condition-check-type "make-condition-type" parent)
  (if (not (list? field-names))
      (error "make-condition-type: expected list of field names" field-names))
  (let ((parent-fields (%ct-all-fields parent)))
    (let loop ((fs field-names) (seen parent-fields))
      (if (null? fs)
          (%make-cond-type id parent field-names (append parent-fields field-names))
          (let ((f (car fs)))
            (if (not (symbol? f))
                (error "make-condition-type: field name must be symbol" f))
            (if (memq f seen)
                (error "make-condition-type: duplicate field name" f))
            (loop (cdr fs) (cons f seen)))))))

(define (%make-condition-alist type alist)
  (%condition-check-type "make-condition" type)
  (let ((expected (%ct-all-fields type)))
    ;; Check no duplicate or unknown fields
    (let check-in ((xs alist) (seen '()))
      (if (not (null? xs))
          (let ((f (car (car xs))))
            (if (not (memq f expected))
                (error "make-condition: unknown field" f type))
            (if (memq f seen)
                (error "make-condition: duplicate field" f type))
            (check-in (cdr xs) (cons f seen)))))
    ;; Check all required fields are present
    (let check-req ((fs expected))
      (if (null? fs)
          (%make-simple-cond type alist)
          (if (assq (car fs) alist)
              (check-req (cdr fs))
              (error "make-condition: missing required field" (car fs) type))))))

(define (make-condition type . field-vals)
  (let loop ((xs field-vals) (acc '()))
    (if (null? xs)
        (%make-condition-alist type (reverse acc))
        (if (null? (cdr xs))
            (error "make-condition: odd number of field/value arguments")
            (let ((f (car xs))
                  (v (car (cdr xs))))
              (loop (cdr (cdr xs)) (cons (cons f v) acc)))))))

(define (%make-compound-condition-list conds)
  (if (null? conds)
      (error "make-compound-condition: expected at least one condition"))
  (let loop ((xs conds) (rev '()))
    (if (null? xs)
        (let ((flat (reverse rev)))
          (if (null? (cdr flat))
              (car flat)
              (%make-compound-cond flat)))
        (let ((c (car xs)))
          (%condition-check-cond "make-compound-condition" c)
          (let inner ((cs (%condition-components c)) (acc rev))
            (if (null? cs)
                (loop (cdr xs) acc)
                (inner (cdr cs) (cons (car cs) acc))))))))

(define (make-compound-condition c1 . rest)
  (%make-compound-condition-list (cons c1 rest)))

;; §4 Condition Inspection & Extraction

(define (condition-has-type? c type)
  (%condition-check-cond "condition-has-type?" c)
  (%condition-check-type "condition-has-type?" type)
  (let loop ((cs (%condition-components c)))
    (if (null? cs)
        #f
        (if (%condition-subtype? (%sc-type (car cs)) type)
            #t
            (loop (cdr cs))))))

(define (condition-ref c field-name)
  (%condition-check-cond "condition-ref" c)
  (let loop ((cs (%condition-components c)))
    (if (null? cs)
        (error "condition-ref: field not found" field-name)
        (let ((hit (assq field-name (%sc-alist (car cs)))))
          (if hit
              (cdr hit)
              (loop (cdr cs)))))))

(define (extract-condition c type)
  (%condition-check-cond "extract-condition" c)
  (%condition-check-type "extract-condition" type)
  (let loop ((cs (%condition-components c)))
    (if (null? cs)
        (error "extract-condition: condition does not have type" c type)
        (let ((sc (car cs)))
          (if (%condition-subtype? (%sc-type sc) type)
              (let ((alist (%sc-alist sc)))
                (%make-simple-cond
                 type
                 (map (lambda (f) (cons f (cdr (assq f alist))))
                      (%ct-all-fields type))))
              (loop (cdr cs)))))))

;; §5 Standard Condition Types

(define &condition
  (%make-cond-type '&condition #f '() '()))

(define &message
  (make-condition-type '&message &condition '(message)))

(define (message-condition? obj)
  (and (condition? obj) (condition-has-type? obj &message)))

(define (condition-message c)
  (condition-ref (extract-condition c &message) 'message))

(define &serious
  (make-condition-type '&serious &condition '()))

(define (serious-condition? obj)
  (and (condition? obj) (condition-has-type? obj &serious)))

(define &error
  (make-condition-type '&error &serious '()))

(define (error? obj)
  (and (condition? obj) (condition-has-type? obj &error)))

;; §6 R7RS Exception Bridge Registration

(define (%srfi35-native-error? obj)
  (and (%srfi35-native-condition? obj)
       (condition-has-type? obj &error)))

(define (%srfi35-native-error-message obj)
  (if (condition-has-type? obj &message)
      (condition-message obj)
      ""))

(define (%srfi35-native-error-irritants obj)
  '())

(%r7rs-register-condition-bridge!
 %srfi35-native-error?
 %srfi35-native-error-message
 %srfi35-native-error-irritants)
