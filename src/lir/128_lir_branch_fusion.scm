;;; =======================================================================
;;; Pass 128: LIR Branch Fusion & Hot/Cold Split Facade
;;; Decomposed into 128a_branch_fusion.scm & 128b_hot_cold_split.scm (#1297)
;;; =======================================================================

(define (lir-fuse-branches ir)
  (let* ((w (%lir-fuse-branches-window ir))
         (c (lir-fuse-c99-branches-in-ir w))
         (s (lir-split-hot-cold-blocks c)))
    (if (eq? s ir) ir s)))

(define (optimize-branch-fusion insts)
  (lir-fuse-branches insts))
