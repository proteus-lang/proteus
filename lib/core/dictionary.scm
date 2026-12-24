;;; =======================================================================
;;; Proteus Standard Library: Generic Dictionary Operations (SRFI 225)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

;; §1 DTO & Error Record Types

(define *dto-id-sentinel* (cons 'dto-id '()))

(define-record-type <dto>
  (%make-dto table)
  dto?
  (table %dto-table))

(define-record-type <dict-error>
  (%make-dict-error message irritants)
  dictionary-error?
  (message %dict-error-message)
  (irritants %dict-error-irritants))

(define (%dict-error msg . irritants)
  (raise (%make-dict-error msg irritants)))

(define (%dto-check who dto)
  (if (not (dto? dto))
      (%dict-error (string-append who ": expected a dto") dto)))

(define (%proc->dto-key proc)
  (cond
    ((symbol? proc) proc)
    ((procedure? proc)
     (let ((k (proc *dto-id-sentinel*)))
       (if (symbol? k)
           k
           (%dict-error "make-dto: invalid generic dictionary procedure" proc))))
    (else
     (%dict-error "make-dto: expected procedure key" proc))))

(define (%dto-lookup dto key-sym)
  (let loop ((xs (%dto-table dto)))
    (if (null? xs)
        #f
        (if (eq? (car (car xs)) key-sym)
            (cdr (car xs))
            (loop (cdr xs))))))

(define (%make-dto-alist pairs)
  (let loop ((xs pairs) (acc '()))
    (if (null? xs)
        (%make-dto (reverse acc))
        (let* ((p (car xs))
               (key-sym (%proc->dto-key (car p)))
               (impl (cdr p)))
          (if (not (procedure? impl))
              (%dict-error "make-dto: expected procedure implementation" impl))
          (loop (cdr xs) (cons (cons key-sym impl) acc))))))

(define (make-dto . args)
  (let loop ((xs args) (acc '()))
    (if (null? xs)
        (%make-dto (reverse acc))
        (if (null? (cdr xs))
            (%dict-error "make-dto: odd number of arguments")
            (let ((key-sym (%proc->dto-key (car xs)))
                  (impl (car (cdr xs))))
              (if (not (procedure? impl))
                  (%dict-error "make-dto: expected procedure implementation" impl))
              (loop (cdr (cdr xs)) (cons (cons key-sym impl) acc)))))))

;; §2 Core Generic Dictionary Protocol & Default Derivations

(define (dictionary? dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dictionary?
      (begin
        (%dto-check "dictionary?" dto)
        (let ((impl (%dto-lookup dto 'dictionary?)))
          (if impl (impl dto (car args)) #f)))))

(define (dict-pure? dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-pure?
      (begin
        (%dto-check "dict-pure?" dto)
        (let ((impl (%dto-lookup dto 'dict-pure?)))
          (if impl (impl dto (car args)) #f)))))

(define (dict-comparator dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-comparator
      (begin
        (%dto-check "dict-comparator" dto)
        (let ((impl (%dto-lookup dto 'dict-comparator)))
          (if impl (impl dto (car args)) #f)))))

(define (dict-find-update! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-find-update!
      (begin
        (%dto-check "dict-find-update!" dto)
        (let ((impl (%dto-lookup dto 'dict-find-update!))
              (dict (car args))
              (key (car (cdr args)))
              (failure (car (cdr (cdr args))))
              (success (car (cdr (cdr (cdr args))))))
          (if impl
              (impl dto dict key failure success)
              (%dict-error "dict-find-update!: not implemented in dto" dto))))))

(define (dict-for-each dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-for-each
      (begin
        (%dto-check "dict-for-each" dto)
        (let ((impl (%dto-lookup dto 'dict-for-each))
              (proc (car args))
              (dict (car (cdr args))))
          (if impl
              (impl dto proc dict)
              (%dict-error "dict-for-each: not implemented in dto" dto))))))

(define (dict-size dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-size
      (begin
        (%dto-check "dict-size" dto)
        (let ((impl (%dto-lookup dto 'dict-size))
              (dict (car args)))
          (if impl
              (impl dto dict)
              (let ((cnt-cell (cons 0 '())))
                (dict-for-each dto (lambda (_k _v) (set-car! cnt-cell (+ (car cnt-cell) 1))) dict)
                (car cnt-cell)))))))

(define (dict-empty? dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-empty?
      (begin
        (%dto-check "dict-empty?" dto)
        (let ((impl (%dto-lookup dto 'dict-empty?))
              (dict (car args)))
          (if impl
              (impl dto dict)
              (= (dict-size dto dict) 0))))))

(define (dict-contains? dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-contains?
      (begin
        (%dto-check "dict-contains?" dto)
        (let ((impl (%dto-lookup dto 'dict-contains?))
              (dict (car args))
              (key (car (cdr args))))
          (if impl
              (impl dto dict key)
              (call-with-values
                  (lambda ()
                    (dict-find-update!
                     dto dict key
                     (lambda (_ins ignore) (ignore #f))
                     (lambda (_k _v _upd _del) (values dict #t))))
                (lambda (_d found?) found?)))))))

(define (dict-ref dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-ref
      (begin
        (%dto-check "dict-ref" dto)
        (let ((impl (%dto-lookup dto 'dict-ref))
              (dict (car args))
              (key (car (cdr args)))
              (rest (cdr (cdr args))))
          (if impl
              (apply impl (cons dto args))
              (let* ((failure (if (null? rest)
                                  (lambda () (%dict-error "dict-ref: key not found" key))
                                  (car rest)))
                     (rest2 (if (null? rest) '() (cdr rest)))
                     (success (if (null? rest2)
                                  (lambda (v) v)
                                  (car rest2))))
                (call-with-values
                    (lambda ()
                      (dict-find-update!
                       dto dict key
                       (lambda (_ins ignore) (ignore (failure)))
                       (lambda (_k v _upd _del) (values dict (success v)))))
                  (lambda (_d res) res))))))))

(define (dict-ref/default dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-ref/default
      (begin
        (%dto-check "dict-ref/default" dto)
        (let ((impl (%dto-lookup dto 'dict-ref/default))
              (dict (car args))
              (key (car (cdr args)))
              (default (car (cdr (cdr args)))))
          (if impl
              (impl dto dict key default)
              (dict-ref dto dict key (lambda () default) (lambda (v) v)))))))

(define (dict-set! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-set!
      (begin
        (%dto-check "dict-set!" dto)
        (let ((impl (%dto-lookup dto 'dict-set!))
              (dict (car args))
              (kvs (cdr args)))
          (if impl
              (apply impl (cons dto args))
              (let loop ((xs kvs) (d dict))
                (if (null? xs)
                    d
                    (if (null? (cdr xs))
                        (%dict-error "dict-set!: odd number of key/value arguments")
                        (let ((k (car xs))
                              (v (car (cdr xs))))
                          (call-with-values
                              (lambda ()
                                (dict-find-update!
                                 dto d k
                                 (lambda (insert _ign) (insert v #f))
                                 (lambda (_k _old update _del) (update k v #f))))
                            (lambda (nd _res)
                              (loop (cdr (cdr xs)) nd))))))))))))

(define (dict-adjoin! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-adjoin!
      (begin
        (%dto-check "dict-adjoin!" dto)
        (let ((impl (%dto-lookup dto 'dict-adjoin!))
              (dict (car args))
              (kvs (cdr args)))
          (if impl
              (apply impl (cons dto args))
              (let loop ((xs kvs) (d dict))
                (if (null? xs)
                    d
                    (if (null? (cdr xs))
                        (%dict-error "dict-adjoin!: odd number of key/value arguments")
                        (let ((k (car xs))
                              (v (car (cdr xs))))
                          (call-with-values
                              (lambda ()
                                (dict-find-update!
                                 dto d k
                                 (lambda (insert _ign) (insert v #f))
                                 (lambda (_k _old _upd _del) (values d #f))))
                            (lambda (nd _res)
                              (loop (cdr (cdr xs)) nd))))))))))))

(define (dict-delete-all! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-delete-all!
      (begin
        (%dto-check "dict-delete-all!" dto)
        (let ((impl (%dto-lookup dto 'dict-delete-all!))
              (dict (car args))
              (keys (car (cdr args))))
          (if impl
              (impl dto dict keys)
              (let loop ((xs keys) (d dict))
                (if (null? xs)
                    d
                    (let ((k (car xs)))
                      (call-with-values
                          (lambda ()
                            (dict-find-update!
                             dto d k
                             (lambda (_ins ignore) (ignore #f))
                             (lambda (_k _v _upd delete) (delete #f))))
                        (lambda (nd _res)
                          (loop (cdr xs) nd)))))))))))

(define (dict-delete! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-delete!
      (begin
        (%dto-check "dict-delete!" dto)
        (let ((impl (%dto-lookup dto 'dict-delete!))
              (dict (car args))
              (keys (cdr args)))
          (if impl
              (apply impl (cons dto args))
              (dict-delete-all! dto dict keys))))))

(define (dict-replace! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-replace!
      (begin
        (%dto-check "dict-replace!" dto)
        (let ((impl (%dto-lookup dto 'dict-replace!))
              (dict (car args))
              (key (car (cdr args)))
              (val (car (cdr (cdr args)))))
          (if impl
              (impl dto dict key val)
              (call-with-values
                  (lambda ()
                    (dict-find-update!
                     dto dict key
                     (lambda (_ins ignore) (ignore #f))
                     (lambda (_k _old update _del) (update key val #f))))
                (lambda (nd _res) nd)))))))

(define (dict-intern! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-intern!
      (begin
        (%dto-check "dict-intern!" dto)
        (let ((impl (%dto-lookup dto 'dict-intern!))
              (dict (car args))
              (key (car (cdr args)))
              (failure (car (cdr (cdr args)))))
          (if impl
              (impl dto dict key failure)
              (dict-find-update!
               dto dict key
               (lambda (insert _ign)
                 (let ((v (failure)))
                   (insert v v)))
               (lambda (_k v _upd _del)
                 (values dict v))))))))

(define (dict-update! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-update!
      (begin
        (%dto-check "dict-update!" dto)
        (let ((impl (%dto-lookup dto 'dict-update!))
              (dict (car args))
              (key (car (cdr args)))
              (updater (car (cdr (cdr args))))
              (rest (cdr (cdr (cdr args)))))
          (if impl
              (apply impl (cons dto args))
              (let* ((failure (if (null? rest)
                                  (lambda () (%dict-error "dict-update!: key not found" key))
                                  (car rest)))
                     (rest2 (if (null? rest) '() (cdr rest)))
                     (success (if (null? rest2)
                                  (lambda (v) v)
                                  (car rest2))))
                (call-with-values
                    (lambda ()
                      (dict-find-update!
                       dto dict key
                       (lambda (insert _ign) (insert (updater (failure)) #f))
                       (lambda (_k v update _del) (update key (updater (success v)) #f))))
                  (lambda (nd _res) nd))))))))

(define (dict-update/default! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-update/default!
      (begin
        (%dto-check "dict-update/default!" dto)
        (let ((impl (%dto-lookup dto 'dict-update/default!))
              (dict (car args))
              (key (car (cdr args)))
              (updater (car (cdr (cdr args))))
              (default (car (cdr (cdr (cdr args))))))
          (if impl
              (impl dto dict key updater default)
              (dict-update! dto dict key updater (lambda () default) (lambda (v) v)))))))

(define (dict-pop! dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-pop!
      (begin
        (%dto-check "dict-pop!" dto)
        (let ((impl (%dto-lookup dto 'dict-pop!))
              (dict (car args)))
          (if impl
              (impl dto dict)
              (let ((found-cell (cons #f '())))
                (dict-for-each
                 dto
                 (lambda (k v)
                   (if (not (car found-cell))
                       (set-car! found-cell (cons k v))))
                 dict)
                (let ((kv (car found-cell)))
                  (if (not kv)
                      (%dict-error "dict-pop!: empty dictionary")
                      (let ((nd (dict-delete! dto dict (car kv))))
                        (values nd (car kv) (cdr kv)))))))))))

(define (dict-map dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-map
      (begin
        (%dto-check "dict-map" dto)
        (let ((impl (%dto-lookup dto 'dict-map))
              (proc (car args))
              (dict (car (cdr args))))
          (if impl
              (impl dto proc dict)
              (%dict-error "dict-map: not implemented in dto" dto))))))

(define (dict-filter dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-filter
      (begin
        (%dto-check "dict-filter" dto)
        (let ((impl (%dto-lookup dto 'dict-filter))
              (pred (car args))
              (dict (car (cdr args))))
          (if impl
              (impl dto pred dict)
              (let ((drop-cell (cons '() '())))
                (dict-for-each
                 dto
                 (lambda (k v)
                   (if (not (pred k v))
                       (set-car! drop-cell (cons k (car drop-cell)))))
                 dict)
                (dict-delete-all! dto dict (car drop-cell))))))))

(define (dict-remove dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-remove
      (begin
        (%dto-check "dict-remove" dto)
        (let ((impl (%dto-lookup dto 'dict-remove))
              (pred (car args))
              (dict (car (cdr args))))
          (if impl
              (impl dto pred dict)
              (dict-filter dto (lambda (k v) (not (pred k v))) dict))))))

(define (dict-count dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-count
      (begin
        (%dto-check "dict-count" dto)
        (let ((pred (car args))
              (dict (car (cdr args)))
              (cnt-cell (cons 0 '())))
          (dict-for-each
           dto
           (lambda (k v)
             (if (pred k v)
                 (set-car! cnt-cell (+ (car cnt-cell) 1))))
           dict)
          (car cnt-cell)))))

(define (dict-any dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-any
      (begin
        (%dto-check "dict-any" dto)
        (let ((pred (car args))
              (dict (car (cdr args)))
              (hit-cell (cons #f '())))
          (dict-for-each
           dto
           (lambda (k v)
             (if (not (car hit-cell))
                 (let ((r (pred k v)))
                   (if r (set-car! hit-cell r)))))
           dict)
          (car hit-cell)))))

(define (dict-every dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-every
      (begin
        (%dto-check "dict-every" dto)
        (let ((pred (car args))
              (dict (car (cdr args)))
              (ok-cell (cons #t '())))
          (dict-for-each
           dto
           (lambda (k v)
             (if (car ok-cell)
                 (let ((r (pred k v)))
                   (set-car! ok-cell (if r r #f)))))
           dict)
          (car ok-cell)))))

(define (dict-keys dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-keys
      (begin
        (%dto-check "dict-keys" dto)
        (let ((dict (car args))
              (acc-cell (cons '() '())))
          (dict-for-each dto (lambda (k _v) (set-car! acc-cell (cons k (car acc-cell)))) dict)
          (reverse (car acc-cell))))))

(define (dict-values dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-values
      (begin
        (%dto-check "dict-values" dto)
        (let ((dict (car args))
              (acc-cell (cons '() '())))
          (dict-for-each dto (lambda (_k v) (set-car! acc-cell (cons v (car acc-cell)))) dict)
          (reverse (car acc-cell))))))

(define (dict-entries dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-entries
      (begin
        (%dto-check "dict-entries" dto)
        (let ((dict (car args))
              (k-cell (cons '() '()))
              (v-cell (cons '() '())))
          (dict-for-each
           dto
           (lambda (k v)
             (set-car! k-cell (cons k (car k-cell)))
             (set-car! v-cell (cons v (car v-cell))))
           dict)
          (values (reverse (car k-cell)) (reverse (car v-cell)))))))

(define (dict-fold dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-fold
      (begin
        (%dto-check "dict-fold" dto)
        (let* ((proc (car args))
               (knil (car (cdr args)))
               (dict (car (cdr (cdr args))))
               (acc-cell (cons knil '())))
          (dict-for-each
           dto
           (lambda (k v) (set-car! acc-cell (proc k v (car acc-cell))))
           dict)
          (car acc-cell)))))

(define (dict-map->list dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict-map->list
      (begin
        (%dto-check "dict-map->list" dto)
        (let ((proc (car args))
              (dict (car (cdr args)))
              (acc-cell (cons '() '())))
          (dict-for-each
           dto
           (lambda (k v) (set-car! acc-cell (cons (proc k v) (car acc-cell))))
           dict)
          (reverse (car acc-cell))))))

(define (dict->alist dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict->alist
      (begin
        (%dto-check "dict->alist" dto)
        (let ((impl (%dto-lookup dto 'dict->alist))
              (dict (car args)))
          (if impl
              (impl dto dict)
              (dict-map->list dto (lambda (k v) (cons k v)) dict))))))

(define (dict->generator dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict->generator
      (begin
        (%dto-check "dict->generator" dto)
        (let* ((dict (car args))
               (xs-cell (cons (dict->alist dto dict) '())))
          (lambda ()
            (let ((xs (car xs-cell)))
              (if (null? xs)
                  (eof-object)
                  (begin
                    (set-car! xs-cell (cdr xs))
                    (car xs)))))))))

(define (dict=? dto . args)
  (if (eq? dto *dto-id-sentinel*)
      'dict=?
      (begin
        (%dto-check "dict=?" dto)
        (let ((veq (car args))
              (dict1 (car (cdr args)))
              (dict2 (car (cdr (cdr args)))))
          (if (not (= (dict-size dto dict1) (dict-size dto dict2)))
              #f
              (let ((ok-cell (cons #t '())))
                (dict-for-each
                 dto
                 (lambda (k v1)
                   (if (car ok-cell)
                       (call-with-values
                           (lambda ()
                             (dict-find-update!
                              dto dict2 k
                              (lambda (_ins ignore) (ignore (cons #f #f)))
                              (lambda (_k v2 _upd _del) (values dict2 (cons #t v2)))))
                         (lambda (_d res)
                           (if (not (and (car res) (veq v1 (cdr res))))
                               (set-car! ok-cell #f))))))
                 dict1)
                (car ok-cell)))))))

;; §3 Built-in DTO: Association Lists (alist)

(define (%alist-replace-or-remove keq alist key mode new-key new-val)
  (let loop ((xs alist) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let ((p (car xs)))
          (if (keq (car p) key)
              (if (eq? mode 'replace)
                  (append (reverse acc) (cons (cons new-key new-val) (cdr xs)))
                  (append (reverse acc) (cdr xs)))
              (loop (cdr xs) (cons p acc)))))))

(define (%alist-find keq alist key)
  (let loop ((xs alist))
    (if (null? xs)
        #f
        (if (keq (car (car xs)) key)
            (car xs)
            (loop (cdr xs))))))

(define (make-alist-dto cmp)
  (let ((keq (lambda (a b) (=? cmp a b))))
    (%make-dto-alist
     (list
      (cons 'dictionary?
            (lambda (_dto obj)
              (and (list? obj)
                   (let loop ((xs obj))
                     (if (null? xs)
                         #t
                         (if (pair? (car xs))
                             (loop (cdr xs))
                             #f))))))
      (cons 'dict-pure? (lambda (_dto _d) #t))
      (cons 'dict-comparator (lambda (_dto _d) cmp))
      (cons 'dict-size (lambda (_dto d) (length d)))
      (cons 'dict-find-update!
            (lambda (_dto d key failure success)
              (let ((hit (%alist-find keq d key)))
                (if hit
                    (success
                     (car hit)
                     (cdr hit)
                     (lambda (nk nv obj)
                       (values (%alist-replace-or-remove keq d key 'replace nk nv) obj))
                     (lambda (obj)
                       (values (%alist-replace-or-remove keq d key 'delete key #f) obj)))
                    (failure
                     (lambda (v obj) (values (cons (cons key v) d) obj))
                     (lambda (obj) (values d obj)))))))
      (cons 'dict-for-each
            (lambda (_dto proc d)
              (let loop ((xs d))
                (if (not (null? xs))
                    (begin
                      (proc (car (car xs)) (cdr (car xs)))
                      (loop (cdr xs)))))))
      (cons 'dict-map
            (lambda (_dto proc d)
              (map (lambda (p) (cons (car p) (proc (car p) (cdr p)))) d)))))))

(define eq-alist-dto (make-alist-dto (make-eq-comparator)))
(define eqv-alist-dto (make-alist-dto (make-eqv-comparator)))
(define equal-alist-dto (make-alist-dto (make-equal-comparator)))

;; §4 Built-in DTO: Hash Tables (SRFI 125)

(define hash-table-dto
  (%make-dto-alist
   (list
    (cons 'dictionary? (lambda (_dto obj) (hash-table? obj)))
    (cons 'dict-pure? (lambda (_dto _d) #f))
    (cons 'dict-comparator (lambda (_dto _d) #f))
    (cons 'dict-size (lambda (_dto ht) (hash-table-size ht)))
    (cons 'dict-contains? (lambda (_dto ht k) (hash-table-contains? ht k)))
    (cons 'dict-find-update!
          (lambda (_dto ht key failure success)
            (if (hash-table-contains? ht key)
                (let ((v (hash-table-ref ht key)))
                  (success
                   key v
                   (lambda (nk nv obj)
                     (if (not (equal? nk key)) (hash-table-delete! ht key))
                     (hash-table-set! ht nk nv)
                     (values ht obj))
                   (lambda (obj)
                     (hash-table-delete! ht key)
                     (values ht obj))))
                (failure
                 (lambda (v obj)
                   (hash-table-set! ht key v)
                   (values ht obj))
                 (lambda (obj) (values ht obj))))))
    (cons 'dict-for-each (lambda (_dto proc ht) (hash-table-for-each proc ht)))
    (cons 'dict-map
          (lambda (_dto proc ht)
            (let ((out (hash-table-copy ht)))
              (hash-table-for-each
               (lambda (k v) (hash-table-set! out k (proc k v)))
               ht)
              out)))
    (cons 'dict-filter
          (lambda (_dto pred ht)
            (let ((out (hash-table-copy ht))
                  (drop-cell (cons '() '())))
              (hash-table-for-each
               (lambda (k v)
                 (if (not (pred k v))
                     (set-car! drop-cell (cons k (car drop-cell)))))
               ht)
              (let loop ((ks (car drop-cell)))
                (if (null? ks)
                    out
                    (begin
                      (hash-table-delete! out (car ks))
                      (loop (cdr ks))))))))
    (cons 'dict-remove
          (lambda (_dto pred ht)
            (let ((out (hash-table-copy ht))
                  (drop-cell (cons '() '())))
              (hash-table-for-each
               (lambda (k v)
                 (if (pred k v)
                     (set-car! drop-cell (cons k (car drop-cell)))))
               ht)
              (let loop ((ks (car drop-cell)))
                (if (null? ks)
                    out
                    (begin
                      (hash-table-delete! out (car ks))
                      (loop (cdr ks))))))))
    (cons 'dict->alist (lambda (_dto ht) (hash-table->alist ht)))
    (cons 'dict-pop!
          (lambda (_dto ht)
            (if (= (hash-table-size ht) 0)
                (%dict-error "dict-pop!: empty hash-table")
                (call-with-values (lambda () (hash-table-pop! ht))
                  (lambda (k v) (values ht k v)))))))))

;; §5 Built-in DTO: Integer Mappings (SRFI 224)

(define fxmapping-dto
  (%make-dto-alist
   (list
    (cons 'dictionary? (lambda (_dto obj) (fxmapping? obj)))
    (cons 'dict-pure? (lambda (_dto _d) #t))
    (cons 'dict-comparator (lambda (_dto _fm) exact-integer-comparator))
    (cons 'dict-size (lambda (_dto fm) (fxmapping-size fm)))
    (cons 'dict-contains? (lambda (_dto fm k) (fxmapping-contains? fm k)))
    (cons 'dict-find-update!
          (lambda (_dto fm key failure success)
            (if (fxmapping-contains? fm key)
                (let ((v (fxmapping-ref fm key)))
                  (success
                   key v
                   (lambda (nk nv obj)
                     (let ((fm1 (if (= nk key) fm (fxmapping-delete fm key))))
                       (values (fxmapping-set fm1 nk nv) obj)))
                   (lambda (obj)
                     (values (fxmapping-delete fm key) obj))))
                (failure
                 (lambda (v obj) (values (fxmapping-set fm key v) obj))
                 (lambda (obj) (values fm obj))))))
    (cons 'dict-for-each (lambda (_dto proc fm) (fxmapping-for-each proc fm)))
    (cons 'dict-map (lambda (_dto proc fm) (fxmapping-map proc fm)))
    (cons 'dict->alist (lambda (_dto fm) (fxmapping->alist fm))))))

;; §6 Built-in DTO: Ordered Mappings & Hashmaps (SRFI 146)

(define (%dict-check-mapping who m)
  (if (not (mapping? m))
      (%dict-error (string-append who ": expected a mapping") m)))

(define (%dict-check-hashmap who hm)
  (if (not (hashmap? hm))
      (%dict-error (string-append who ": expected a hashmap") hm)))

(define mapping-dto
  (%make-dto-alist
   (list
    (cons 'dictionary? (lambda (_dto obj) (mapping? obj)))
    (cons 'dict-pure? (lambda (_dto _m) #t))
    (cons 'dict-comparator
          (lambda (_dto m)
            (%dict-check-mapping "dict-comparator" m)
            (mapping-key-comparator m)))
    (cons 'dict-size
          (lambda (_dto m)
            (%dict-check-mapping "dict-size" m)
            (mapping-size m)))
    (cons 'dict-empty?
          (lambda (_dto m)
            (%dict-check-mapping "dict-empty?" m)
            (mapping-empty? m)))
    (cons 'dict-contains?
          (lambda (_dto m k)
            (%dict-check-mapping "dict-contains?" m)
            (mapping-contains? m k)))
    (cons 'dict-find-update!
          (lambda (_dto m key failure success)
            (%dict-check-mapping "dict-find-update!" m)
            (mapping-search m key failure success)))
    (cons 'dict-for-each
          (lambda (_dto proc m)
            (%dict-check-mapping "dict-for-each" m)
            (mapping-for-each proc m)))
    (cons 'dict-map
          (lambda (_dto proc m)
            (%dict-check-mapping "dict-map" m)
            (mapping-map (lambda (k v) (values k (proc k v)))
                         (mapping-key-comparator m)
                         m)))
    (cons 'dict-filter
          (lambda (_dto pred m)
            (%dict-check-mapping "dict-filter" m)
            (mapping-filter pred m)))
    (cons 'dict-remove
          (lambda (_dto pred m)
            (%dict-check-mapping "dict-remove" m)
            (mapping-remove pred m)))
    (cons 'dict->alist
          (lambda (_dto m)
            (%dict-check-mapping "dict->alist" m)
            (mapping->alist m)))
    (cons 'dict-pop!
          (lambda (_dto m)
            (%dict-check-mapping "dict-pop!" m)
            (mapping-pop m (lambda () (%dict-error "dict-pop!: empty mapping"))))))))

(define hashmap-dto
  (%make-dto-alist
   (list
    (cons 'dictionary? (lambda (_dto obj) (hashmap? obj)))
    (cons 'dict-pure? (lambda (_dto _hm) #t))
    (cons 'dict-comparator
          (lambda (_dto hm)
            (%dict-check-hashmap "dict-comparator" hm)
            (hashmap-key-comparator hm)))
    (cons 'dict-size
          (lambda (_dto hm)
            (%dict-check-hashmap "dict-size" hm)
            (hashmap-size hm)))
    (cons 'dict-empty?
          (lambda (_dto hm)
            (%dict-check-hashmap "dict-empty?" hm)
            (hashmap-empty? hm)))
    (cons 'dict-contains?
          (lambda (_dto hm k)
            (%dict-check-hashmap "dict-contains?" hm)
            (hashmap-contains? hm k)))
    (cons 'dict-find-update!
          (lambda (_dto hm key failure success)
            (%dict-check-hashmap "dict-find-update!" hm)
            (hashmap-search hm key failure success)))
    (cons 'dict-for-each
          (lambda (_dto proc hm)
            (%dict-check-hashmap "dict-for-each" hm)
            (hashmap-for-each proc hm)))
    (cons 'dict-map
          (lambda (_dto proc hm)
            (%dict-check-hashmap "dict-map" hm)
            (hashmap-map (lambda (k v) (values k (proc k v)))
                         (hashmap-key-comparator hm)
                         hm)))
    (cons 'dict-filter
          (lambda (_dto pred hm)
            (%dict-check-hashmap "dict-filter" hm)
            (hashmap-filter pred hm)))
    (cons 'dict-remove
          (lambda (_dto pred hm)
            (%dict-check-hashmap "dict-remove" hm)
            (hashmap-remove pred hm)))
    (cons 'dict->alist
          (lambda (_dto hm)
            (%dict-check-hashmap "dict->alist" hm)
            (hashmap->alist hm)))
    (cons 'dict-pop!
          (lambda (_dto hm)
            (%dict-check-hashmap "dict-pop!" hm)
            (hashmap-pop hm (lambda () (%dict-error "dict-pop!: empty hashmap"))))))))
