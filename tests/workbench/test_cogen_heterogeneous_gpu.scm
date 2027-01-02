;;; =======================================================================
;;; Unit & Integration Test Suite: Direct Cogen Heterogeneous CPU+GPU (#1367)
;;; Verifies:
;;;   1. SSOT layout table (offsets, alignment, strides, static const evaporation)
;;;   2. CWE-190 / CWE-400 limits (COGEN-GPU-LIMIT)
;;;   3. Map (SAXPY, 2D stride-evaporated) & Reduce (shared tile + barrier)
;;;   4. PTX / WGSL / CUDA C / Host C99 _Static_assert / Host Scheme parity
;;;   5. gpu-kernel-simulate CPU reference oracle numerical match
;;;   6. Fail-Closed COGEN-GPU-INELIGIBLE + DualSourceSpan diagnostics
;;; =======================================================================

(test-begin "Direct Cogen Heterogeneous CPU+GPU Dual Specialization (#1367)")

(define (%t1367-contains? s sub)
  (let ((n (string-length s)) (m (string-length sub)))
    (if (= m 0)
        #t
        (let loop ((i 0))
          (if (> (+ i m) n)
              #f
              (let inner ((j 0))
                (cond
                  ((= j m) #t)
                  ((char=? (string-ref s (+ i j)) (string-ref sub j)) (inner (+ j 1)))
                  (else (loop (+ i 1))))))))))

;; 1. SSOT layout table: 1D + static scalar evaporation + natural alignment
(let* ((lt-res (cogen-gpu-build-layout-table
                'saxpy
                '((const alpha f32 2.0)
                  (buffer x const-global f32 (8))
                  (scalar bias f32)
                  (buffer y global f32 (8)))
                8 8 "saxpy.tensor" 1 1 "tensor_interp.scm" 1 1))
       (lt (cadr lt-res))
       (fields (cdr (assq 'fields lt)))
       (consts (cdr (assq 'evaporated-constants lt)))
       (hdr (cogen-gpu-emit-host-c-header lt))
       (scm (cogen-gpu-emit-host-scheme-dispatch lt)))
  (assert-equal "1.1 layout build succeeds" 'ok (car lt-res))
  (assert-equal "1.2 alpha evaporated from runtime fields" 1 (length consts))
  (assert-equal "1.3 runtime fields = x, bias, y, n" 4 (length fields))
  (assert-equal "1.4 struct size aligned to 8B (8 + 4 + pad4 + 8 + 4 + pad4 = 32)" 32 (cdr (assq 'struct-size lt)))
  (assert-equal "1.5 x offset = 0" 0 (cdr (assq 'offset (list-ref fields 0))))
  (assert-equal "1.6 bias offset = 8" 8 (cdr (assq 'offset (list-ref fields 1))))
  (assert-equal "1.7 y offset = 16 (aligned to 8)" 16 (cdr (assq 'offset (list-ref fields 2))))
  (assert-equal "1.8 n offset = 24" 24 (cdr (assq 'offset (list-ref fields 3))))
  (assert-equal "1.9 x buffer bytes = 32" 32 (cdr (assq 'buffer-bytes (list-ref fields 0))))
  (assert-true "1.10 C header has _Static_assert sizeof == 32"
               (%t1367-contains? hdr "_Static_assert(sizeof(saxpy_launch_args_t) == 32u"))
  (assert-true "1.11 C header has _Static_assert offsetof y == 16"
               (%t1367-contains? hdr "_Static_assert(offsetof(saxpy_launch_args_t, y) == 16u"))
  (assert-true "1.12 Host Scheme matches *saxpy-gpu-abi-layout*"
               (%t1367-contains? scm "(define *saxpy-gpu-abi-layout*")))

;; 2. 2D tensor stride calculation & evaporation
(let* ((lt-res (cogen-gpu-build-layout-table
                'mat_scale
                '((const factor f32 3.0)
                  (buffer mat const-global f32 (4 8))
                  (buffer out global f32 (32)))
                16 32 "mat.tensor" 1 1 "tensor_interp.scm" 1 1))
       (lt (cadr lt-res))
       (mat-f (car (cdr (assq 'fields lt)))))
  (assert-equal "2.1 2D layout succeeds" 'ok (car lt-res))
  (assert-equal "2.2 2D strides = (8 1)" '(8 1) (cdr (assq 'strides mat-f)))
  (assert-equal "2.3 2D elem count = 32" 32 (cdr (assq 'elem-count mat-f)))
  (assert-equal "2.4 2D byte size = 128" 128 (cdr (assq 'buffer-bytes mat-f)))
  (assert-equal "2.5 grid-x = 2 for 32 elems / wg 16" 2 (cdr (assq 'grid-x lt))))

;; 3. CWE-400 / CWE-190 limits (COGEN-GPU-LIMIT)
(let ((r-rank (cogen-gpu-build-layout-table
               'bad_rank '((buffer x global f32 (2 2 2 2 2 2 2 2 2))) 4 512 "g.t" 1 1 "i.scm" 1 1))
      (r-elems (cogen-gpu-build-layout-table
                'bad_elems '((buffer x global f32 (99999999))) 4 99999999 "g.t" 1 1 "i.scm" 1 1))
      (r-wg (cogen-gpu-build-layout-table
             'bad_wg '((buffer x global f32 (8))) 2048 8 "g.t" 1 1 "i.scm" 1 1))
      (r-neg (cogen-gpu-build-layout-table
              'bad_neg '((buffer x global f32 (-4))) 4 4 "g.t" 1 1 "i.scm" 1 1))
      (r-args (cogen-gpu-build-layout-table
               'bad_args
               (let lp ((i 0) (acc '()))
                 (if (>= i 33) acc (lp (+ i 1) (cons (list 'scalar (string->symbol (string-append "p" (number->string i))) 'u32) acc))))
               4 4 "g.t" 1 1 "i.scm" 1 1)))
  (assert-equal "3.1 rejects rank > 8" "COGEN-GPU-LIMIT" (cadr r-rank))
  (assert-equal "3.2 rejects elems > 16777216" "COGEN-GPU-LIMIT" (cadr r-elems))
  (assert-equal "3.3 rejects workgroup > 1024" "COGEN-GPU-LIMIT" (cadr r-wg))
  (assert-equal "3.4 rejects negative dim" "COGEN-GPU-LIMIT" (cadr r-neg))
  (assert-equal "3.5 rejects > 32 args" "COGEN-GPU-LIMIT" (cadr r-args)))

;; 4. Full dual specialization for SAXPY map + CPU reference simulator parity
(let* ((spec-src "kernel saxpy (workgroup 8)\nconst alpha : f32 = 2.0\nin x : f32[8]\ninout y : f32[8]\nmap i in 0..8: y[i] = alpha * x[i] + y[i]\n")
       (parsed (cogen-gpu-parse-tensor-dsl spec-src "saxpy.tensor" "tensor_interp.scm"))
       (res (cogen-specialize-heterogeneous-gpu (cadr parsed) '(ptx wgsl cuda host-c host-scm)))
       (arts (cadr res))
       (kform (cdr (assq 'kernel-form arts)))
       (ptx (cdr (assq 'ptx arts)))
       (wgsl (cdr (assq 'wgsl arts)))
       (cuda (cdr (assq 'cuda arts)))
       (xv (vector 1.0 2.0 3.0 4.0 5.0 6.0 7.0 8.0))
       (yv (vector 11.0 12.0 13.0 14.0 15.0 16.0 17.0 18.0))
       (sim (gpu-kernel-simulate kform 1 1 (list (cons 'x xv) (cons 'y yv) (cons 'n 8)))))
  (assert-equal "4.1 parse succeeds" 'ok (car parsed))
  (assert-equal "4.2 dual specialization succeeds" 'ok (car res))
  (assert-equal "4.3 verify-gpu-kernel-ir passes" 'ok (car (verify-gpu-kernel-ir kform)))
  (assert-true "4.4 PTX structure valid" (%t1367-contains? ptx ".visible .entry saxpy("))
  (assert-true "4.5 alpha param evaporated from PTX" (not (%t1367-contains? ptx "param_alpha")))
  (assert-true "4.6 WGSL structure valid" (%t1367-contains? wgsl "fn saxpy("))
  (assert-true "4.7 alpha param evaporated from WGSL" (not (%t1367-contains? wgsl "var<uniform> alpha")))
  (assert-true "4.8 CUDA C structure valid" (%t1367-contains? cuda "__global__ void saxpy("))
  (assert-equal "4.9 gpu-kernel-simulate matches SAXPY"
                (vector 13.0 16.0 19.0 22.0 25.0 28.0 31.0 34.0)
                yv)
  (assert-equal "4.10 simulator returns ok" 'ok (car sim)))

;; 5. Shared-memory workgroup reduction kernel dual specialization + simulation
(let* ((spec-src "kernel sum_reduce (workgroup 8)\nin x : f32[8]\nout s : f32[1]\nreduce + s[0] = x[i] over i in 0..8\n")
       (parsed (cogen-gpu-parse-tensor-dsl spec-src "sum.tensor" "tensor_interp.scm"))
       (res (cogen-specialize-heterogeneous-gpu (cadr parsed) '(ptx wgsl cuda host-c host-scm)))
       (arts (cadr res))
       (kform (cdr (assq 'kernel-form arts)))
       (xv (vector 1.0 2.0 3.0 4.0 5.0 6.0 7.0 8.0))
       (sv (vector 0.0))
       (sim (gpu-kernel-simulate kform 1 1 (list (cons 'x xv) (cons 's sv) (cons 'n 8)))))
  (assert-equal "5.1 reduce specialization ok" 'ok (car res))
  (assert-true "5.2 PTX contains bar.sync 0;" (%t1367-contains? (cdr (assq 'ptx arts)) "bar.sync 0;"))
  (assert-true "5.3 WGSL contains workgroupBarrier();" (%t1367-contains? (cdr (assq 'wgsl arts)) "workgroupBarrier();"))
  (assert-true "5.4 CUDA C contains __syncthreads();" (%t1367-contains? (cdr (assq 'cuda arts)) "__syncthreads();"))
  (assert-equal "5.5 reduce simulator computes 36.0" (vector 36.0) sv)
  (assert-equal "5.6 reduce sim ok" 'ok (car sim)))

;; 6. Fail-Closed COGEN-GPU-INELIGIBLE + DualSourceSpan diagnostics
(let ((bad-cons (cogen-gpu-check-expr-eligible '(cons 1 2) 'k "bad.tensor" 5 3 "tensor_interp.scm" 10 1))
      (bad-lam  (cogen-gpu-check-expr-eligible '(lambda (x) x) 'k "bad.tensor" 6 1 "tensor_interp.scm" 10 1))
      (bad-vec  (cogen-gpu-check-expr-eligible '(make_vector 4 0) 'k "bad.tensor" 7 1 "tensor_interp.scm" 10 1))
      (bad-rec  (cogen-gpu-check-expr-eligible '(my_k 1) 'my_k "bad.tensor" 8 1 "tensor_interp.scm" 10 1))
      (bad-tgt  (cogen-gpu-parse-targets-csv "ptx,bogus")))
  (assert-equal "6.1 rejects cons" "COGEN-GPU-INELIGIBLE" (cadr bad-cons))
  (assert-true "6.2 cons sexpr has dual-span" (%t1367-contains? (caddr bad-cons) "(dual-span"))
  (assert-true "6.3 cons sexpr has guest line 5" (%t1367-contains? (caddr bad-cons) "(line 5)"))
  (assert-equal "6.4 rejects lambda" "COGEN-GPU-INELIGIBLE" (cadr bad-lam))
  (assert-equal "6.5 rejects make_vector" "COGEN-GPU-INELIGIBLE" (cadr bad-vec))
  (assert-equal "6.6 rejects recursion" "COGEN-GPU-INELIGIBLE" (cadr bad-rec))
  (assert-equal "6.7 rejects invalid target" "COGEN-GPU-INVALID-TARGET" (cadr bad-tgt)))

(assert-report)
