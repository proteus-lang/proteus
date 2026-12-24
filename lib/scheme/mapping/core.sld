;;; =======================================================================
;;; Proteus R7RS-large Library: (scheme mapping core) — SRFI 146 SSOT Core
;;; Specification: R7RS-large Tangerine Edition / SRFI 146
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (scheme mapping core)
  (import (scheme base) (scheme case-lambda) (scheme cxr) (srfi 128))
  (export
    ;; Ordered Mapping Constructors
    mapping mapping-unfold
    mapping/ordered mapping-unfold/ordered
    ;; Ordered Mapping Predicates
    mapping? mapping-contains? mapping-empty? mapping-disjoint?
    ;; Ordered Mapping Accessors
    mapping-ref mapping-ref/default mapping-key-comparator
    ;; Ordered Mapping Updaters
    mapping-adjoin mapping-adjoin!
    mapping-set mapping-set!
    mapping-replace mapping-replace!
    mapping-delete mapping-delete!
    mapping-delete-all mapping-delete-all!
    mapping-intern mapping-intern!
    mapping-update mapping-update!
    mapping-update/default mapping-update!/default
    mapping-pop mapping-pop!
    mapping-search mapping-search!
    ;; The whole mapping
    mapping-size mapping-find mapping-count
    mapping-any? mapping-every?
    mapping-keys mapping-values mapping-entries
    ;; Mapping and folding
    mapping-map mapping-for-each mapping-fold
    mapping-map->list
    mapping-filter mapping-filter!
    mapping-remove mapping-remove!
    mapping-partition mapping-partition!
    ;; Copying and conversion
    mapping-copy mapping->alist
    alist->mapping alist->mapping!
    alist->mapping/ordered alist->mapping/ordered!
    ;; Submappings & Set-theoretic operations
    mapping=? mapping<? mapping>? mapping<=? mapping>=?
    mapping-union mapping-intersection mapping-difference mapping-xor
    mapping-union! mapping-intersection! mapping-difference! mapping-xor!
    ;; Ordered key operations
    mapping-min-key mapping-max-key
    mapping-min-value mapping-max-value
    mapping-min-entry mapping-max-entry
    mapping-key-predecessor mapping-key-successor
    mapping-range= mapping-range< mapping-range> mapping-range<= mapping-range>=
    mapping-range=! mapping-range<! mapping-range>! mapping-range<=! mapping-range>=!
    mapping-split
    mapping-catenate mapping-catenate!
    mapping-map/monotone mapping-map/monotone!
    mapping-fold/reverse
    ;; Mapping Comparators
    mapping-comparator make-mapping-comparator
    ;; Hashmap Constructors
    hashmap hashmap-unfold
    ;; Hashmap Predicates
    hashmap? hashmap-contains? hashmap-empty? hashmap-disjoint?
    ;; Hashmap Accessors
    hashmap-ref hashmap-ref/default hashmap-key-comparator
    ;; Hashmap Updaters
    hashmap-adjoin hashmap-adjoin!
    hashmap-set hashmap-set!
    hashmap-replace hashmap-replace!
    hashmap-delete hashmap-delete!
    hashmap-delete-all hashmap-delete-all!
    hashmap-intern hashmap-intern!
    hashmap-update hashmap-update!
    hashmap-update/default hashmap-update!/default
    hashmap-pop hashmap-pop!
    hashmap-search hashmap-search!
    ;; The whole hashmap
    hashmap-size hashmap-find hashmap-count
    hashmap-any? hashmap-every?
    hashmap-keys hashmap-values hashmap-entries
    ;; Hashmap mapping and folding
    hashmap-map hashmap-for-each hashmap-fold
    hashmap-map->list
    hashmap-filter hashmap-filter!
    hashmap-remove hashmap-remove!
    hashmap-partition hashmap-partition!
    ;; Hashmap copying and conversion
    hashmap-copy hashmap->alist
    alist->hashmap alist->hashmap!
    ;; Hashmap submappings & set-theoretic operations
    hashmap=? hashmap<? hashmap>? hashmap<=? hashmap>=?
    hashmap-union hashmap-intersection hashmap-difference hashmap-xor
    hashmap-union! hashmap-intersection! hashmap-difference! hashmap-xor!
    ;; Hashmap Comparators
    hashmap-comparator make-hashmap-comparator)
  (include "../../core/mapping.scm"))
