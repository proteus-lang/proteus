;;; Traceability: docs/ref_r7rs_compliance.md
;;; Reference external .sld thin C binding using (import-c ...) (Issue #1291)
(define-library (proteus example vec_math)
  (export
    VEC_MODE_ADD
    VEC_MODE_SUB
    VEC_MODE_SCALE
    make-Vec2
    Vec2?
    Vec2-x
    Vec2-y
    make-Vec4
    Vec4?
    Vec4-a
    Vec4-b
    Vec4-c
    Vec4-d
    vm_add_i32
    vm_add_u64
    vm_scale_f32
    vm_dot2
    vm_vec2_add
    vm_vec4_make
    vm_vec4_sum
    vm_sum_bytes
    vm_str_len)
  (import (scheme base))
  (import-c "vec_math.h"
            (sources "vec_math.c")
            (callback #f)))
