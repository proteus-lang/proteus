;; Bounded structural WAT preview of proteus-cc.wasm (Issue #1237 C99 Compiler + Checked LIR VM)
;; Binary size: 6,336,139 bytes | Defined funcs: 1,459 | Code section: 6,096,831 bytes | Data section: 234,002 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(1,461B), Table(5B), Memory(3B), Global(2,951B), Export(63B), Element(609B), Code(6,096,831B), Data(234,002B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 310 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 1460))
  (export "proteus_main" (func 1461))
  (export "proteus_print_val" (func 1462))
  ;; 14 function signature types, 1,459 compiled function bodies omitted for bounded browser preview.
  (func $proteus_cc_summary
    ;; Includes: C99 preprocessor (24 built-in headers), PEG parser, sema, LIR lowering, checked LIR VM (Shadow Memory + Fuel)
    nop)
)
