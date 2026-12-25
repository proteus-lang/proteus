;; Bounded structural WAT preview of proteus-vm.wasm (Issue #1196 zero-toolchain native Wasm32)
;; Binary size: 7,687,335 bytes | Defined funcs: 3,074 | Code section: 7,521,545 bytes | Data section: 154,786 bytes
;; Full disassembly exceeds browser preview limits; inspect locally via:
;;   llvm-objdump-18 -d build/proteus-vm.wasm
;;   PATH=/nonexistent ./bin/proteus build --target=wasm-js --emit-wat proteus-vm.full.wat -o build/proteus-vm.wasm build/proteus_vm_wasm_in.scm
(module
  ;; Sections: Type(78B), Import(100B), Function(3,076B), Table(5B), Memory(3B), Global(3,356B), Export(63B), Element(4,287B), Code(7,521,545B), Data(154,786B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 2171 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 3075))
  (export "proteus_main" (func 3076))
  (export "proteus_print_val" (func 3077))
  ;; 14 function signature types, 3,074 compiled function bodies omitted for bounded browser preview (<= 256 KiB).
  (func $proteus_vm_summary
    ;; Includes: R7RS-small core (30 modules), bytecode_isa, bytecode_compiler, bytecode_vm, eval, copying GC, :wasm-js OSAL/VFS
    nop)
)
