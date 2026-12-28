;;; =======================================================================
;;; Pass 133d: C99 Intra-TU Opts Index/Facade (Issue #1297 / Phase O1)
;;; Decomposed into 133d1..133d6 single-responsibility modules:
;;;   - 133d1_c99_inliner.scm          (Phase 2 static inliner)
;;;   - 133d2_c99_local_addr_fold.scm  (local stack addr deref fold)
;;;   - 133d3_c99_diamond_join.scm     (Phase 17a diamond slot join)
;;;   - 133d4_c99_pco.scm              (PCO LIR consumer #1296/#1311)
;;;   - 133d5_c99_ebb_cse.scm          (Phase 17b intra-EBB heap CSE)
;;;   - 133d6_c99_entry_dedup.scm      (Phase 28 entry slot copy dedup)
;;; =======================================================================
