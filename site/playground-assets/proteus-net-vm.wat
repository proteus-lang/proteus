;; Bounded structural WAT preview of proteus-net-vm.wasm (Issue #1238 virtual-loopback TCP/HTTP VM)
;; Binary size: 4,297,319 bytes | Defined funcs: 2,162 | Code section: 4,176,593 bytes | Data section: 112,642 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(2,164B), Table(5B), Memory(3B), Global(2,911B), Export(63B), Element(2,724B), Code(4,176,593B), Data(112,642B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1390 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 2163))
  (export "proteus_main" (func 2164))
  (export "proteus_print_val" (func 2165))
  ;; 14 function signature types, 2,162 compiled function bodies omitted for bounded browser preview.
  (func $proteus_net_vm_summary
    ;; Includes: R7RS VM + (scheme json), (srfi 19/27/106/207), (proteus net tcp/http) over virtual loopback
    nop)
)
