;; Bounded structural WAT preview of proteus-net-vm.wasm (Issue #1238 virtual-loopback TCP/HTTP VM)
;; Binary size: 3,893,444 bytes | Defined funcs: 2,188 | Code section: 3,764,661 bytes | Data section: 120,578 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(2,190B), Table(5B), Memory(3B), Global(2,986B), Export(63B), Element(2,744B), Code(3,764,661B), Data(120,578B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1398 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 2189))
  (export "proteus_main" (func 2190))
  (export "proteus_print_val" (func 2191))
  ;; 14 function signature types, 2,188 compiled function bodies omitted for bounded browser preview.
  (func $proteus_net_vm_summary
    ;; Includes: R7RS VM + (scheme json), (srfi 19/27/106/207), (proteus net tcp/http) over virtual loopback
    nop)
)
