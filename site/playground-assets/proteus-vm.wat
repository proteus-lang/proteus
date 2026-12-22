;; Bounded structural WAT preview of proteus-vm.wasm (Issue #1194)
;; Binary size: 3,278,592 bytes | Defined funcs: 1,321 | Code section: 3,173,759 bytes | Data section: 101,627 bytes
;; Full disassembly exceeds browser preview limits; inspect locally via:
;;   llvm-objdump-18 -d build/proteus-vm.wasm
;;   ./bin/proteus build --target=wasm-js-via-c --emit-wat proteus-vm.full.wat -o build/proteus-vm.wasm build/proteus_vm_wasm_in.scm
(module
  ;; Sections: Type(53B), Import(78B), Function(1,323B), Table(5B), Memory(3B), Global(8B), Export(26B), Element(1,671B), DataCount(2B), Code(3,173,759B), Data(101,627B)
  (import "env" "proteus_host_write" (func $imp_0 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_read" (func $imp_1 (param i32 i32 i32) (result i32)))
  (import "env" "proteus_host_clock_ns" (func $imp_2 (result i64)))
  (table 879 funcref)
  (memory (export "memory") 26 ;; 1,703,936 B initial, grows up to 128 MiB GC heap)
  (export "proteus_main" (func 187))
  ;; 10 function signature types, 1,321 compiled function bodies omitted for bounded browser preview (<= 256 KiB).
  (func $proteus_vm_summary
    ;; Includes: R7RS-small core (30 modules), bytecode_isa, bytecode_compiler, bytecode_vm, eval, copying GC, :wasm-js OSAL/VFS
    nop)
)
