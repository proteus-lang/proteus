;; Bounded structural WAT preview of proteus-cc.wasm (Issue #1237 C99 Compiler + Checked LIR VM)
;; Binary size: 6,355,623 bytes | Defined funcs: 1,463 | Code section: 6,115,631 bytes | Data section: 234,666 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(1,465B), Table(5B), Memory(3B), Global(2,966B), Export(63B), Element(610B), Code(6,115,631B), Data(234,666B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 311 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 1464))
  (export "proteus_main" (func 1465))
  (export "proteus_print_val" (func 1466))
  ;; 14 function signature types, 1,463 compiled function bodies omitted for bounded browser preview.
  (func $proteus_cc_summary
    ;; Includes: C99 preprocessor (24 built-in headers), PEG parser, sema, LIR lowering, checked LIR VM (Shadow Memory + Fuel)
    nop)
)
