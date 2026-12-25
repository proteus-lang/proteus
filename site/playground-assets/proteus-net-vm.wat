;; Bounded structural WAT preview of proteus-net-vm.wasm (Issue #1238 virtual-loopback TCP/HTTP VM)
;; Binary size: 4,249,153 bytes | Defined funcs: 2,032 | Code section: 4,134,152 bytes | Data section: 107,258 bytes
(module
  ;; Sections: Type(78B), Import(100B), Function(2,034B), Table(5B), Memory(3B), Global(2,841B), Export(63B), Element(2,583B), Code(4,134,152B), Data(107,258B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1319 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 2033))
  (export "proteus_main" (func 2034))
  (export "proteus_print_val" (func 2035))
  ;; 14 function signature types, 2,032 compiled function bodies omitted for bounded browser preview.
  (func $proteus_net_vm_summary
    ;; Includes: R7RS VM + (scheme json), (srfi 19/27/106/207), (proteus net tcp/http) over virtual loopback
    nop)
)
