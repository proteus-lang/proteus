;; Bounded structural WAT preview of proteus-vm.wasm (Issue #1196 zero-toolchain native Wasm32)
;; Binary size: 7,757,427 bytes | Defined funcs: 3,102 | Code section: 7,590,942 bytes | Data section: 155,394 bytes
;; Full disassembly exceeds browser preview limits; inspect locally via:
;;   llvm-objdump-18 -d build/proteus-vm.wasm
;;   PATH=/nonexistent ./bin/proteus build --target=wasm-js --emit-wat proteus-vm.full.wat -o build/proteus-vm.wasm build/proteus_vm_wasm_in.scm
(module
  ;; Sections: Type(78B), Import(100B), Function(3,104B), Table(5B), Memory(3B), Global(3,371B), Export(63B), Element(4,331B), Code(7,590,942B), Data(155,394B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 2193 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 3103))
  (export "proteus_main" (func 3104))
  (export "proteus_print_val" (func 3105))
  ;; 14 function signature types, 3,102 compiled function bodies omitted for bounded browser preview (<= 256 KiB).
  (func $proteus_vm_summary
    ;; Includes: R7RS-small core (30 modules), bytecode_isa, bytecode_compiler, bytecode_vm, eval, copying GC, :wasm-js OSAL/VFS
    nop)
)
