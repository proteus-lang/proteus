;;; Static keep-list for standard/full interpreter profiles (Issue #1184)
(define *proteus-large-static-embedded* #t)
(define (proteus-large-static-keep-list)
  (list
    ;; (srfi 18) M:1 Green Threads & epoll readiness
    current-thread thread? make-thread thread-name thread-specific
    thread-specific-set! thread-start! thread-yield! thread-sleep!
    thread-terminate! thread-join! make-mutex mutex? mutex-name
    mutex-specific mutex-specific-set! mutex-state mutex-lock! mutex-unlock!
    green-wait-fd-readable! green-wait-fd-writable!
    green-epoll-unregister-fd! green-epoll-stats green-reset-epoll-after-fork!
    green-io-backend green-set-io-backend! green-io-uring-available?
    ;; (srfi 19) Time Data Types & UTC Formatting
    time-utc time-monotonic time-duration time-tai make-time time?
    time-type time-nanosecond time-second set-time-type! set-time-nanosecond!
    set-time-second! copy-time current-time time=? time<? time>?
    time<=? time>=? time-difference add-duration subtract-duration
    make-date date? date-nanosecond date-second date-minute date-hour
    date-day date-month date-year date-zone-offset date-week-day
    date-year-day time-utc->date date->time-utc current-date
    date->string string->date
    ;; (srfi 27) Sources of Random Bits
    default-random-source make-random-source random-source?
    random-source-state-ref random-source-state-set! random-source-randomize!
    random-source-pseudo-randomize! random-source-make-integers
    random-source-make-reals random-integer random-real
    ;; (srfi 106) Basic Socket Interface
    *af-unspec* *af-inet* *af-inet6* *sock-stream* *sock-dgram*
    *ai-passive* *ai-canonname* *ai-numerichost* *ai-v4mapped* *ai-all*
    *ai-addrconfig* *ai-numericserv* *ipproto-ip* *ipproto-tcp* *ipproto-udp* *so-reuseport* *tcp-nodelay*
    *shut-rd* *shut-wr* *shut-rdwr* *msg-oob* *msg-peek* *msg-waitall*
    socket? make-client-socket make-server-socket make-server-socket-reuseport socket-accept
    socket-recv socket-recv-into! socket-try-recv-into!
    socket-send socket-send-range socket-try-send-all
    socket-try-accept socket-fd socket-realtime-sec
    socket-epoll-create socket-epoll-ctl! socket-epoll-wait! socket-close-fd!
    socket-shutdown socket-close
    socket-input-port socket-output-port call-with-socket
    socket-merge-flags socket-purge-flags socket-local-port
    socket-set-nonblocking! socket-set-nodelay! socket-set-reuseport! socket-get-reuseport socket-set-wait-hooks!
    ;; (srfi 170) POSIX API Essential Subset
    posix-error? posix-error-number posix-error-name posix-error-message
    file-info file-info? file-info:device file-info:inode file-info:mode
    file-info:nlinks file-info:uid file-info:gid file-info:rdev
    file-info:size file-info:blksize file-info:blocks file-info:atime
    file-info:mtime file-info:ctime file-info:regular? file-info:directory?
    file-info:symlink? file-info:fifo? file-info:socket? directory-files
    create-directory delete-directory current-directory pid
    *sigint* *sigkill* *sigterm* *sigchld* *wnohang*
    parent-pid process-fork process-waitpid process-kill
    ;; (proteus process) Subprocess Capture & Safe Filesystem Helpers
    process-result? process-result-exit-code process-result-stdout process-result-stderr
    process-result-stdout-bytes process-result-stderr-bytes process-result-timed-out?
    process-result-truncated? process-result-elapsed-ns
    process-run process-capture process-run-parallel
    file-size file-regular? file-directory? file-symlink?
    create-directory-parents delete-directory-recursive directory-walk make-temp-directory
    posix-time
    monotonic-time sleep-nanoseconds
    ;; (srfi 207) Bytestrings
    bytestring-error? bytestring make-bytestring make-bytestring!
    make-bytestring-generator bytestring->list bytevector->hex-string
    hex-string->bytevector bytevector->base64 base64->bytevector
    bytestring=? bytestring<? bytestring>? bytestring<=? bytestring>=?
    bytestring-index bytestring-index-right bytestring-break bytestring-span
    bytestring-split bytestring-join bytestring-starts-with?
    bytestring-ends-with? bytestring-contains bytestring-replace
    bytestring-pad bytestring-pad-right bytestring-trim
    bytestring-trim-right bytestring-trim-both
    ;; (scheme json) RFC 8259
    json-error? json-error-reason json-null? json-nesting-depth-limit
    json-number-of-character-limit json-read json-write json-generator
    json-accumulator json-fold json-lines-read json-sequence-read
    string->json json->string bytes->json json->bytes
    ;; (scheme bytevector) R6RS Endianness & Multi-byte Operations
    native-endianness bytevector-s8-ref bytevector-s8-set!
    bytevector-u16-ref bytevector-s16-ref bytevector-u16-set! bytevector-s16-set!
    bytevector-u16-native-ref bytevector-s16-native-ref
    bytevector-u16-native-set! bytevector-s16-native-set!
    bytevector-u32-ref bytevector-s32-ref bytevector-u32-set! bytevector-s32-set!
    bytevector-u32-native-ref bytevector-s32-native-ref
    bytevector-u32-native-set! bytevector-s32-native-set!
    bytevector-u64-ref bytevector-s64-ref bytevector-u64-set! bytevector-s64-set!
    bytevector-u64-native-ref bytevector-s64-native-ref
    bytevector-u64-native-set! bytevector-s64-native-set!
    bytevector-uint-ref bytevector-sint-ref bytevector-uint-set! bytevector-sint-set!
    bytevector->u8-list u8-list->bytevector bytevector-fill!))
