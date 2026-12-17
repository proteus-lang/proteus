;;; =======================================================================
;;; SRFI Standard Library: (srfi 170)
;;; Conforms to SRFI 170: POSIX API Essential Subset (Zero-libc Linux)
;;; Traceability: docs/ref_r7rs_compliance.md
;;; =======================================================================

(define-library (srfi 170)
  (export
    posix-error?
    posix-error-number
    posix-error-name
    posix-error-message
    file-info
    file-info?
    file-info:device
    file-info:inode
    file-info:mode
    file-info:nlinks
    file-info:uid
    file-info:gid
    file-info:rdev
    file-info:size
    file-info:blksize
    file-info:blocks
    file-info:atime
    file-info:mtime
    file-info:ctime
    file-info:regular?
    file-info:directory?
    file-info:symlink?
    file-info:fifo?
    file-info:socket?
    directory-files
    create-directory
    delete-directory
    current-directory
    pid
    *sigint*
    *sigkill*
    *sigterm*
    *sigchld*
    *wnohang*
    parent-pid
    process-fork
    process-waitpid
    process-kill
    posix-time
    monotonic-time
    sleep-nanoseconds)
  (include "../core/posix_srfi170.scm"))
