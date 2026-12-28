;;; =======================================================================
;;; Pass 143c: x86-64 Reg/Mem Peephole Index/Facade (Issue #1297 / Phase O1)
;;; Decomposed into 143c1..143c5 single-responsibility modules:
;;;   - 143c1_x86_peephole_addr_cmp.scm     (bitfield, addr & cmp fold)
;;;   - 143c2_x86_peephole_spill_fwd.scm    ([rsp] spill forwarding)
;;;   - 143c3_x86_peephole_callee_saved.scm (callee-saved compaction)
;;;   - 143c4_x86_peephole_mov_zext.scm     (mov-chain, zext & LEA)
;;;   - 143c5_x86_peephole_shift_fold.scm   (rotate/shift/test folds + pico)
;;; =======================================================================
