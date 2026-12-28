;; Bounded structural WAT preview of proteus-net-vm.wasm (Issue #1238 virtual-loopback TCP/HTTP VM)
;; Binary size: 4,372,728 bytes | Defined funcs: 2,179 | Code section: 4,245,663 bytes | Data section: 118,938 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(2,181B), Table(5B), Memory(3B), Global(2,931B), Export(63B), Element(2,730B), Code(4,245,663B), Data(118,938B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1393 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 2180))
  (export "proteus_main" (func 2181))
  (export "proteus_print_val" (func 2182))
  ;; 14 function signature types, 2,179 compiled function bodies omitted for bounded browser preview.
  (func $proteus_net_vm_summary
    ;; Includes: R7RS VM + (scheme json), (srfi 19/27/106/207), (proteus net tcp/http) over virtual loopback
    nop)
)
