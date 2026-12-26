;; Bounded structural WAT preview of proteus-net-vm.wasm (Issue #1238 virtual-loopback TCP/HTTP VM)
;; Binary size: 4,470,044 bytes | Defined funcs: 2,109 | Code section: 4,350,935 bytes | Data section: 111,138 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(2,111B), Table(5B), Memory(3B), Global(2,896B), Export(63B), Element(2,679B), Code(4,350,935B), Data(111,138B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1367 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 2110))
  (export "proteus_main" (func 2111))
  (export "proteus_print_val" (func 2112))
  ;; 14 function signature types, 2,109 compiled function bodies omitted for bounded browser preview.
  (func $proteus_net_vm_summary
    ;; Includes: R7RS VM + (scheme json), (srfi 19/27/106/207), (proteus net tcp/http) over virtual loopback
    nop)
)
