;;; =======================================================================
;;; Proteus L4 Example Server: Minimal TCP Echo Server (DSN-38 M1 / #1116 / #1133)
;;; Single-Source Dual Execution: runs identically on proteus / proteus-vm /
;;; proteus-cng / proteus --mode=tiered and compiled with proteus --target=elf.
;;; Usage: minimal_echo_server [port [max-conns]]
;;; =======================================================================

(import (scheme base)
        (proteus net tcp))

(run-tcp-seq-cli
  (lambda (peer)
    (tcp-pipe! peer peer)))
