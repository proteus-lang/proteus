;; Bounded structural WAT preview of proteus-vm.wasm (Issue #1196 zero-toolchain native Wasm32)
;; Binary size: 2,942,430 bytes | Defined funcs: 1,413 | Code section: 2,853,348 bytes | Data section: 82,594 bytes
;; Full disassembly exceeds browser preview limits; inspect locally via:
;;   llvm-objdump-18 -d build/proteus-vm.wasm
;;   PATH=/nonexistent ./bin/proteus build --target=wasm-js --emit-wat proteus-vm.full.wat -o build/proteus-vm.wasm build/proteus_vm_wasm_in.scm
(module
  ;; Sections: Type(78B), Import(100B), Function(1,415B), Table(5B), Memory(3B), Global(2,121B), Export(42B), Element(2,688B), Code(2,853,348B), Data(82,594B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (import "env" "proteus_host_io" (func $imp_3 (param i32 i32 i32 i32) (result i32)))
  (table 1394 funcref)
  (memory (export "memory") 32 ;; 2,097,152 B initial, grows up to 128 MiB GC heap)
  (export "scheme_entry" (func 1415))
  (export "proteus_main" (func 1416))
  ;; 14 function signature types, 1,413 compiled function bodies omitted for bounded browser preview (<= 256 KiB).
  (func $proteus_vm_summary
    ;; Includes: R7RS-small core (30 modules), bytecode_isa, bytecode_compiler, bytecode_vm, eval, copying GC, :wasm-js OSAL/VFS
    nop)
)
