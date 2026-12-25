(module
  (type (;0;) (func))
  (type (;1;) (func (result i64)))
  (type (;2;) (func (param i32) (result i32)))
  (type (;3;) (func (result i32)))
  (type (;4;) (func (param i32 i64) (result i32)))
  (type (;5;) (func (param i32 i32 i64) (result i32)))
  (type (;6;) (func (param i32)))
  (type (;7;) (func (param i32 i32 i32)))
  (type (;8;) (func (param i64 i64) (result i64)))
  (type (;9;) (func (param i32 i32 i32) (result i32)))
  (type (;10;) (func (param i32 i32 i32 i32) (result i32)))
  (type (;11;) (func (param i64 i64 i64 i64) (result i64)))
  (type (;12;) (func (param i64) (result i64)))
  (type (;13;) (func (param i64)))
  (type (;14;) (func (param i32 i64 i64 i64 i64) (result i64)))
  (import "env" "proteus_host_write" (func (;0;) (type 9)))
  (import "env" "proteus_host_read" (func (;1;) (type 9)))
  (import "env" "proteus_host_clock_ns" (func (;2;) (type 1)))
  (import "env" "proteus_host_io" (func (;3;) (type 10)))
  (table (;0;) 42 funcref)
  (memory (;0;) 35)
  (global (;0;) (mut i64) (i64.const 0))
  (global (;1;) (mut i64) (i64.const 0))
  (global (;2;) (mut i64) (i64.const 0))
  (global (;3;) (mut i64) (i64.const 0))
  (global (;4;) (mut i64) (i64.const 0))
  (global (;5;) (mut i64) (i64.const 0))
  (global (;6;) (mut i64) (i64.const 0))
  (global (;7;) (mut i64) (i64.const 0))
  (global (;8;) (mut i64) (i64.const 0))
  (global (;9;) (mut i64) (i64.const 0))
  (global (;10;) (mut i64) (i64.const 0))
  (global (;11;) (mut i64) (i64.const 0))
  (global (;12;) (mut i64) (i64.const 0))
  (global (;13;) (mut i64) (i64.const 0))
  (global (;14;) (mut i64) (i64.const 0))
  (global (;15;) (mut i64) (i64.const 266240))
  (global (;16;) (mut i64) (i64.const 0))
  (global (;17;) (mut i64) (i64.const 0))
  (global (;18;) (mut i32) (i32.const 0))
  (global (;19;) (mut i32) (i32.const 0))
  (global (;20;) (mut i64) (i64.const 1))
  (global (;21;) (mut f64) (f64.const 0.0))
  (global (;22;) (mut f64) (f64.const 0.0))
  (global (;23;) (mut f64) (f64.const 0.0))
  (global (;24;) (mut f64) (f64.const 0.0))
  (global (;25;) (mut f64) (f64.const 0.0))
  (global (;26;) (mut f64) (f64.const 0.0))
  (global (;27;) (mut f64) (f64.const 0.0))
  (global (;28;) (mut f64) (f64.const 0.0))
  (global (;29;) (mut f64) (f64.const 0.0))
  (global (;30;) (mut f64) (f64.const 0.0))
  (global (;31;) (mut f64) (f64.const 0.0))
  (global (;32;) (mut f64) (f64.const 0.0))
  (global (;33;) (mut f64) (f64.const 0.0))
  (global (;34;) (mut f64) (f64.const 0.0))
  (global (;35;) (mut f64) (f64.const 0.0))
  (global (;36;) (mut f64) (f64.const 0.0))
  (global (;37;) (mut i64) (i64.const 0))
  (global (;38;) (mut i64) (i64.const 0))
  (global (;39;) (mut i64) (i64.const 0))
  (global (;40;) (mut i64) (i64.const 0))
  (global (;41;) (mut i64) (i64.const 0))
  (global (;42;) (mut i64) (i64.const 0))
  (global (;43;) (mut i32) (i32.const 0))
  (global (;44;) (mut i64) (i64.const 0))
  (global (;45;) (mut i64) (i64.const 0))
  (export "memory" (memory 0))
  (export "mini_rules_wasm_alloc" (func 60))
  (export "mini_rules_wasm_reset" (func 61))
  (export "mini_rules_ctx_sizeof" (func 62))
  (export "mini_rules_ctx_create" (func 63))
  (export "mini_rules_ctx_init_static" (func 64))
  (export "mini_rules_ctx_reset" (func 65))
  (export "mini_rules_ctx_destroy" (func 66))
  (export "mini_rules_ctx_last_error" (func 67))
  (export "mini_rules_eval_rule" (func 68))
  (elem (;0;) (i32.const 0) func 4 18 19 20 21 22 23 24 25 26 27 28 29 30 31 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 32)
  (func (;4;) (type 0)
    unreachable
  )
  (func (;5;) (type 7)
    (local i32)
    i32.const 0
    local.set 3
    block
      loop
        local.get 3
        local.get 2
        i32.ge_u
        br_if 1
        local.get 0
        local.get 3
        i32.add
        local.get 1
        local.get 3
        i32.add
        i32.load8_u
        i32.store8
        local.get 3
        i32.const 1
        i32.add
        local.set 3
        br 0
      end
    end
  )
  (func (;6;) (type 8)
    (local i64 i64 i64)
    local.get 0
    i64.const 7
    i64.add
    i64.const -8
    i64.and
    local.set 3
    local.get 3
    local.get 0
    i64.lt_u
    if
      unreachable
    end
    global.get 11
    local.set 2
    local.get 2
    local.get 3
    i64.add
    local.set 4
    local.get 4
    local.get 2
    i64.lt_u
    local.get 4
    global.get 12
    i64.gt_u
    i32.or
    if
      unreachable
    end
    local.get 4
    global.set 11
    local.get 2
    local.get 1
    i64.add
  )
  (func (;7;) (type 8)
    local.get 1
    i64.const 0
    i64.gt_s
    local.get 0
    i64.const 9223372036854775807
    local.get 1
    i64.sub
    i64.gt_s
    i32.and
    local.get 1
    i64.const 0
    i64.lt_s
    local.get 0
    i64.const -9223372036854775808
    local.get 1
    i64.sub
    i64.lt_s
    i32.and
    i32.or
    i64.extend_i32_u
  )
  (func (;8;) (type 8)
    local.get 1
    i64.const 0
    i64.lt_s
    local.get 0
    i64.const 9223372036854775807
    local.get 1
    i64.add
    i64.gt_s
    i32.and
    local.get 1
    i64.const 0
    i64.gt_s
    local.get 0
    i64.const -9223372036854775808
    local.get 1
    i64.add
    i64.lt_s
    i32.and
    i32.or
    i64.extend_i32_u
  )
  (func (;9;) (type 8)
    local.get 0
    i64.eqz
    local.get 1
    i64.eqz
    i32.or
    if
      i64.const 0
      return
    end
    local.get 0
    i64.const -1
    i64.eq
    if
      local.get 1
      i64.const -9223372036854775808
      i64.eq
      i64.extend_i32_u
      return
    end
    local.get 1
    i64.const -1
    i64.eq
    if
      local.get 0
      i64.const -9223372036854775808
      i64.eq
      i64.extend_i32_u
      return
    end
    local.get 0
    local.get 1
    i64.mul
    local.get 1
    i64.div_s
    local.get 0
    i64.ne
    i64.extend_i32_u
  )
  (func (;10;) (type 6)
    (local i32)
    i32.const 267020
    i32.load
    local.set 1
    i32.const 266240
    local.get 1
    i32.add
    local.get 0
    i32.store8
    local.get 1
    i32.const 1
    i32.add
    local.set 1
    i32.const 267020
    local.get 1
    i32.store
    local.get 1
    i32.const 512
    i32.ge_u
    if
      call 11
    end
  )
  (func (;11;) (type 0)
    (local i32)
    i32.const 267020
    i32.load
    local.set 0
    local.get 0
    i32.const 0
    i32.gt_s
    if
      i32.const 267020
      i32.const 0
      i32.store
      i32.const 1
      i32.const 266240
      local.get 0
      call 0
      drop
    end
    i64.const 111
    global.set 0
  )
  (func (;12;) (type 0)
    (local i32)
    i32.const 267024
    i32.load
    local.set 0
    local.get 0
    i32.const 0
    i32.gt_s
    if
      i32.const 267024
      i32.const 0
      i32.store
      i32.const 2
      i32.const 266752
      local.get 0
      call 0
      drop
    end
    i64.const 111
    global.set 0
  )
  (func (;13;) (type 0)
    global.get 1
    i64.const 8
    i64.shr_s
    i32.wrap_i64
    i32.const 255
    i32.and
    call 10
    i64.const 111
    global.set 0
  )
  (func (;14;) (type 0)
    (local i32 i32)
    global.get 1
    i64.const 3
    i64.sub
    i32.wrap_i64
    local.set 0
    local.get 0
    i32.eqz
    if
      i64.const 111
      global.set 0
      return
    end
    block
      loop
        local.get 0
        i32.load8_u
        local.set 1
        local.get 1
        i32.eqz
        br_if 1
        local.get 1
        call 10
        local.get 0
        i32.const 1
        i32.add
        local.set 0
        br 0
      end
    end
    i64.const 111
    global.set 0
  )
  (func (;15;) (type 0)
    (local i32)
    i32.const 267016
    i32.load8_u
    if
      i32.const 267016
      i32.const 0
      i32.store8
      i32.const 267012
      i32.load8_u
      i64.extend_i32_u
      i64.const 8
      i64.shl
      i64.const 14
      i64.or
      global.set 0
      return
    end
    i32.const 0
    i32.const 267008
    i32.const 1
    call 1
    local.set 0
    local.get 0
    i32.const 0
    i32.le_s
    if
      i64.const 79
      global.set 0
    else
      i32.const 267008
      i32.load8_u
      i64.extend_i32_u
      i64.const 8
      i64.shl
      i64.const 14
      i64.or
      global.set 0
    end
  )
  (func (;16;) (type 0)
    (local i32)
    i32.const 267016
    i32.load8_u
    i32.eqz
    if
      i32.const 0
      i32.const 267012
      i32.const 1
      call 1
      local.set 0
      local.get 0
      i32.const 0
      i32.le_s
      if
        i64.const 79
        global.set 0
        return
      end
      i32.const 267016
      i32.const 1
      i32.store8
    end
    i32.const 267012
    i32.load8_u
    i64.extend_i32_u
    i64.const 8
    i64.shl
    i64.const 14
    i64.or
    global.set 0
  )
  (func (;17;) (type 11)
    (local i64 i64)
    (local i32 i32 i32 i32)
    memory.size
    i64.extend_i32_u
    i64.const 65536
    i64.mul
    local.set 4
    local.get 0
    i64.const 0
    i64.eq
    if
      local.get 2
      i64.const 0
      i64.lt_s
      local.get 3
      i64.const 0
      i64.lt_s
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 2
      i64.lt_u
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      local.get 1
      i64.const 1000
      i64.ge_s
      if
        i32.const 45
        local.get 1
        i32.wrap_i64
        local.get 2
        i32.wrap_i64
        local.get 3
        i32.wrap_i64
        call 3
        i64.extend_i32_s
        return
      end
      local.get 1
      i64.const 0
      i64.eq
      if
        local.get 3
        i64.eqz
        if
          i64.const 0
          return
        end
        i32.const 267016
        i32.load8_u
        if
          i32.const 267016
          i32.const 0
          i32.store8
          local.get 2
          i32.wrap_i64
          i32.const 267012
          i32.load8_u
          i32.store8
          i64.const 1
          return
        end
        i32.const 0
        local.get 2
        i32.wrap_i64
        local.get 3
        i32.wrap_i64
        call 1
        i64.extend_i32_s
        return
      end
      i64.const -9
      return
    end
    local.get 0
    i64.const 1
    i64.eq
    if
      local.get 2
      i64.const 0
      i64.lt_s
      local.get 3
      i64.const 0
      i64.lt_s
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 2
      i64.lt_u
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      local.get 1
      i64.const 1000
      i64.ge_s
      if
        i32.const 44
        local.get 1
        i32.wrap_i64
        local.get 2
        i32.wrap_i64
        local.get 3
        i32.wrap_i64
        call 3
        i64.extend_i32_s
        return
      end
      local.get 1
      i64.const 1
      i64.eq
      local.get 1
      i64.const 2
      i64.eq
      i32.or
      if
        local.get 1
        i64.const 1
        i64.eq
        if
          call 11
        end
        local.get 1
        i32.wrap_i64
        local.get 2
        i32.wrap_i64
        local.get 3
        i32.wrap_i64
        call 0
        i64.extend_i32_s
        return
      end
      i64.const -9
      return
    end
    local.get 0
    i64.const 2
    i64.eq
    if
      local.get 2
      i64.const 67
      i64.and
      i64.const 0
      i64.ne
      if
        i64.const -30
        return
      end
      local.get 1
      i64.const 0
      i64.le_s
      local.get 1
      local.get 4
      i64.ge_u
      i32.or
      if
        i64.const -13
        return
      end
      local.get 1
      i32.wrap_i64
      local.set 6
      i32.const 0
      local.set 8
      i32.const 0
      local.set 9
      block
        loop
          local.get 9
          i32.const 4096
          i32.ge_s
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          i32.or
          if
            i64.const -13
            return
          end
          local.get 6
          i32.load8_u
          local.set 7
          local.get 7
          i32.eqz
          br_if 1
          local.get 7
          i32.const 92
          i32.eq
          if
            i64.const -13
            return
          end
          local.get 8
          i32.const 46
          i32.eq
          local.get 7
          i32.const 46
          i32.eq
          i32.and
          if
            i64.const -13
            return
          end
          local.get 7
          local.set 8
          local.get 6
          i32.const 1
          i32.add
          local.set 6
          local.get 9
          i32.const 1
          i32.add
          local.set 9
          br 0
        end
      end
      local.get 1
      i32.wrap_i64
      local.set 6
      block
        loop
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          br_if 1
          local.get 6
          i32.load8_u
          i32.const 47
          i32.eq
          if
            local.get 6
            i32.const 1
            i32.add
            local.set 6
            br 1
          end
          local.get 6
          i64.extend_i32_u
          i64.const 2
          i64.add
          local.get 4
          i64.le_u
          if
            local.get 6
            i32.load8_u
            i32.const 46
            i32.eq
            local.get 6
            i32.const 1
            i32.add
            i32.load8_u
            i32.const 47
            i32.eq
            i32.and
            if
              local.get 6
              i32.const 2
              i32.add
              local.set 6
              br 2
            end
          end
        end
      end
      local.get 6
      i64.extend_i32_u
      i64.const 22
      i64.add
      local.get 4
      i64.le_u
      if
        i32.const 1
        local.set 9
        local.get 6
        i32.const 0
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 2
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 3
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 4
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 5
        i32.add
        i32.load8_u
        i32.const 117
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 6
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 7
        i32.add
        i32.load8_u
        i32.const 47
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 8
        i32.add
        i32.load8_u
        i32.const 118
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 9
        i32.add
        i32.load8_u
        i32.const 102
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 10
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 11
        i32.add
        i32.load8_u
        i32.const 45
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 12
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 13
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 14
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 15
        i32.add
        i32.load8_u
        i32.const 98
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 16
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 17
        i32.add
        i32.load8_u
        i32.const 46
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 18
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 19
        i32.add
        i32.load8_u
        i32.const 120
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 20
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 21
        i32.add
        i32.load8_u
        i32.const 0
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 9
        if
          i64.const 100
          return
        end
      end
      i64.const -2
      return
    end
    local.get 0
    i64.const 3
    i64.eq
    if
      local.get 1
      i64.const 1000
      i64.ge_s
      if
        i32.const 3
        local.get 1
        i32.wrap_i64
        i32.const 0
        i32.const 0
        call 3
        i64.extend_i32_s
        return
      end
      i64.const 0
      return
    end
    local.get 0
    i64.const 8
    i64.eq
    if
      i64.const -29
      return
    end
    local.get 0
    i64.const 21
    i64.eq
    if
      local.get 2
      i64.const 2
      i64.and
      i64.const 0
      i64.ne
      if
        i64.const -30
        return
      end
      local.get 1
      i64.const 0
      i64.le_s
      local.get 1
      local.get 4
      i64.ge_u
      i32.or
      if
        i64.const -13
        return
      end
      local.get 1
      i32.wrap_i64
      local.set 6
      i32.const 0
      local.set 8
      i32.const 0
      local.set 9
      block
        loop
          local.get 9
          i32.const 4096
          i32.ge_s
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          i32.or
          if
            i64.const -13
            return
          end
          local.get 6
          i32.load8_u
          local.set 7
          local.get 7
          i32.eqz
          br_if 1
          local.get 7
          i32.const 92
          i32.eq
          if
            i64.const -13
            return
          end
          local.get 8
          i32.const 46
          i32.eq
          local.get 7
          i32.const 46
          i32.eq
          i32.and
          if
            i64.const -13
            return
          end
          local.get 7
          local.set 8
          local.get 6
          i32.const 1
          i32.add
          local.set 6
          local.get 9
          i32.const 1
          i32.add
          local.set 9
          br 0
        end
      end
      local.get 1
      i32.wrap_i64
      local.set 6
      block
        loop
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          br_if 1
          local.get 6
          i32.load8_u
          i32.const 47
          i32.eq
          if
            local.get 6
            i32.const 1
            i32.add
            local.set 6
            br 1
          end
          local.get 6
          i64.extend_i32_u
          i64.const 2
          i64.add
          local.get 4
          i64.le_u
          if
            local.get 6
            i32.load8_u
            i32.const 46
            i32.eq
            local.get 6
            i32.const 1
            i32.add
            i32.load8_u
            i32.const 47
            i32.eq
            i32.and
            if
              local.get 6
              i32.const 2
              i32.add
              local.set 6
              br 2
            end
          end
        end
      end
      local.get 6
      i64.extend_i32_u
      i64.const 22
      i64.add
      local.get 4
      i64.le_u
      if
        i32.const 1
        local.set 9
        local.get 6
        i32.const 0
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 2
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 3
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 4
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 5
        i32.add
        i32.load8_u
        i32.const 117
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 6
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 7
        i32.add
        i32.load8_u
        i32.const 47
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 8
        i32.add
        i32.load8_u
        i32.const 118
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 9
        i32.add
        i32.load8_u
        i32.const 102
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 10
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 11
        i32.add
        i32.load8_u
        i32.const 45
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 12
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 13
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 14
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 15
        i32.add
        i32.load8_u
        i32.const 98
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 16
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 17
        i32.add
        i32.load8_u
        i32.const 46
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 18
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 19
        i32.add
        i32.load8_u
        i32.const 120
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 20
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 21
        i32.add
        i32.load8_u
        i32.const 0
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 9
        if
          i64.const 0
          return
        end
      end
      i64.const -2
      return
    end
    local.get 0
    i64.const 60
    i64.eq
    local.get 0
    i64.const 231
    i64.eq
    i32.or
    if
      call 11
      unreachable
    end
    local.get 0
    i64.const 228
    i64.eq
    if
      local.get 2
      i64.const 0
      i64.lt_s
      i64.const 16
      i64.const 0
      i64.lt_s
      i32.or
      local.get 2
      i64.const 16
      i64.add
      local.get 2
      i64.lt_u
      i32.or
      local.get 2
      i64.const 16
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      call 2
      local.set 5
      local.get 2
      i32.wrap_i64
      local.get 5
      i64.const 1000000000
      i64.div_u
      i64.store
      local.get 2
      i32.wrap_i64
      i32.const 8
      i32.add
      local.get 5
      i64.const 1000000000
      i64.rem_u
      i64.store
      i64.const 0
      return
    end
    local.get 0
    i64.const 257
    i64.eq
    if
      local.get 3
      i64.const 67
      i64.and
      i64.const 0
      i64.ne
      if
        i64.const -30
        return
      end
      local.get 2
      i64.const 0
      i64.le_s
      local.get 2
      local.get 4
      i64.ge_u
      i32.or
      if
        i64.const -13
        return
      end
      local.get 2
      i32.wrap_i64
      local.set 6
      i32.const 0
      local.set 8
      i32.const 0
      local.set 9
      block
        loop
          local.get 9
          i32.const 4096
          i32.ge_s
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          i32.or
          if
            i64.const -13
            return
          end
          local.get 6
          i32.load8_u
          local.set 7
          local.get 7
          i32.eqz
          br_if 1
          local.get 7
          i32.const 92
          i32.eq
          if
            i64.const -13
            return
          end
          local.get 8
          i32.const 46
          i32.eq
          local.get 7
          i32.const 46
          i32.eq
          i32.and
          if
            i64.const -13
            return
          end
          local.get 7
          local.set 8
          local.get 6
          i32.const 1
          i32.add
          local.set 6
          local.get 9
          i32.const 1
          i32.add
          local.set 9
          br 0
        end
      end
      local.get 2
      i32.wrap_i64
      local.set 6
      block
        loop
          local.get 6
          i64.extend_i32_u
          local.get 4
          i64.ge_u
          br_if 1
          local.get 6
          i32.load8_u
          i32.const 47
          i32.eq
          if
            local.get 6
            i32.const 1
            i32.add
            local.set 6
            br 1
          end
          local.get 6
          i64.extend_i32_u
          i64.const 2
          i64.add
          local.get 4
          i64.le_u
          if
            local.get 6
            i32.load8_u
            i32.const 46
            i32.eq
            local.get 6
            i32.const 1
            i32.add
            i32.load8_u
            i32.const 47
            i32.eq
            i32.and
            if
              local.get 6
              i32.const 2
              i32.add
              local.set 6
              br 2
            end
          end
        end
      end
      local.get 6
      i64.extend_i32_u
      i64.const 22
      i64.add
      local.get 4
      i64.le_u
      if
        i32.const 1
        local.set 9
        local.get 6
        i32.const 0
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 1
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 2
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 3
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 4
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 5
        i32.add
        i32.load8_u
        i32.const 117
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 6
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 7
        i32.add
        i32.load8_u
        i32.const 47
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 8
        i32.add
        i32.load8_u
        i32.const 118
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 9
        i32.add
        i32.load8_u
        i32.const 102
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 10
        i32.add
        i32.load8_u
        i32.const 115
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 11
        i32.add
        i32.load8_u
        i32.const 45
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 12
        i32.add
        i32.load8_u
        i32.const 112
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 13
        i32.add
        i32.load8_u
        i32.const 114
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 14
        i32.add
        i32.load8_u
        i32.const 111
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 15
        i32.add
        i32.load8_u
        i32.const 98
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 16
        i32.add
        i32.load8_u
        i32.const 101
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 17
        i32.add
        i32.load8_u
        i32.const 46
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 18
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 19
        i32.add
        i32.load8_u
        i32.const 120
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 20
        i32.add
        i32.load8_u
        i32.const 116
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 6
        i32.const 21
        i32.add
        i32.load8_u
        i32.const 0
        i32.eq
        local.get 9
        i32.and
        local.set 9
        local.get 9
        if
          i64.const 100
          return
        end
      end
      i64.const -2
      return
    end
    local.get 0
    i64.const 41
    i64.eq
    if
      i32.const 41
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      local.get 3
      i32.wrap_i64
      call 3
      i64.extend_i32_s
      return
    end
    local.get 0
    i64.const 42
    i64.eq
    local.get 0
    i64.const 49
    i64.eq
    i32.or
    if
      local.get 2
      i64.const 0
      i64.lt_s
      local.get 3
      i64.const 0
      i64.lt_s
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 2
      i64.lt_u
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      local.get 0
      i32.wrap_i64
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      local.get 3
      i32.wrap_i64
      call 3
      i64.extend_i32_s
      return
    end
    local.get 0
    i64.const 43
    i64.eq
    local.get 0
    i64.const 51
    i64.eq
    i32.or
    if
      local.get 2
      i64.const 0
      i64.ne
      if
        local.get 2
        i64.const 0
        i64.lt_s
        i64.const 16
        i64.const 0
        i64.lt_s
        i32.or
        local.get 2
        i64.const 16
        i64.add
        local.get 2
        i64.lt_u
        i32.or
        local.get 2
        i64.const 16
        i64.add
        local.get 4
        i64.gt_u
        i32.or
        if
          i64.const -14
          return
        end
      end
      local.get 3
      i64.const 0
      i64.ne
      if
        local.get 3
        i64.const 0
        i64.lt_s
        i64.const 4
        i64.const 0
        i64.lt_s
        i32.or
        local.get 3
        i64.const 4
        i64.add
        local.get 3
        i64.lt_u
        i32.or
        local.get 3
        i64.const 4
        i64.add
        local.get 4
        i64.gt_u
        i32.or
        if
          i64.const -14
          return
        end
      end
      local.get 0
      i32.wrap_i64
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      local.get 3
      i32.wrap_i64
      call 3
      i64.extend_i32_s
      return
    end
    local.get 0
    i64.const 44
    i64.eq
    local.get 0
    i64.const 45
    i64.eq
    i32.or
    if
      local.get 2
      i64.const 0
      i64.lt_s
      local.get 3
      i64.const 0
      i64.lt_s
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 2
      i64.lt_u
      i32.or
      local.get 2
      local.get 3
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      local.get 0
      i32.wrap_i64
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      local.get 3
      i32.wrap_i64
      call 3
      i64.extend_i32_s
      return
    end
    local.get 0
    i64.const 48
    i64.eq
    local.get 0
    i64.const 50
    i64.eq
    i32.or
    if
      local.get 0
      i32.wrap_i64
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      i32.const 0
      call 3
      i64.extend_i32_s
      return
    end
    local.get 0
    i64.const 54
    i64.eq
    local.get 0
    i64.const 55
    i64.eq
    i32.or
    local.get 0
    i64.const 72
    i64.eq
    i32.or
    if
      local.get 1
      i64.const 1000
      i64.ge_s
      if
        i64.const 0
        return
      end
    end
    local.get 0
    i64.const 318
    i64.eq
    if
      local.get 1
      i64.const 0
      i64.lt_s
      local.get 2
      i64.const 0
      i64.lt_s
      i32.or
      local.get 1
      local.get 2
      i64.add
      local.get 1
      i64.lt_u
      i32.or
      local.get 1
      local.get 2
      i64.add
      local.get 4
      i64.gt_u
      i32.or
      if
        i64.const -14
        return
      end
      i32.const 318
      local.get 1
      i32.wrap_i64
      local.get 2
      i32.wrap_i64
      local.get 3
      i32.wrap_i64
      call 3
      i64.extend_i32_s
      return
    end
    unreachable
    i64.const -38
  )
  (func (;18;) (type 0)
    (local i32 i32)
    (local i64 i64 i64)
    (local f64)
    i32.const 0
    local.set 0
    block
      loop
        block
          block
            block
              block
                block
                  block
                    block
                      block
                        block
                          block
                            block
                              block
                                block
                                  block
                                    block
                                      block
                                        block
                                          local.get 0
                                          br_table 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 18
                                        end
                                        global.get 15
                                        i32.wrap_i64
                                        i32.const -24
                                        i32.add
                                        global.get 1
                                        i64.store
                                        global.get 15
                                        i32.wrap_i64
                                        i32.const -32
                                        i32.add
                                        global.get 2
                                        i64.store
                                        global.get 15
                                        i32.wrap_i64
                                        i32.const -40
                                        i32.add
                                        global.get 3
                                        i64.store
                                        global.get 15
                                        i32.wrap_i64
                                        i32.const -48
                                        i32.add
                                        global.get 4
                                        i64.store
                                        global.get 15
                                        i32.wrap_i64
                                        i32.const -24
                                        i32.add
                                        i64.load
                                        global.set 0
                                        global.get 0
                                        global.set 3
                                        global.get 3
                                        i64.const 3
                                        i64.and
                                        global.set 3
                                        global.get 3
                                        local.set 2
                                        i64.const 0
                                        local.set 3
                                        local.get 2
                                        global.set 16
                                        local.get 3
                                        global.set 17
                                        global.get 16
                                        global.get 17
                                        i64.ne
                                        if
                                          i32.const 13
                                          local.set 0
                                          br 17
                                        end
                                        global.get 0
                                        local.set 2
                                        i64.const 2000
                                        local.set 3
                                        local.get 2
                                        global.set 16
                                        local.get 3
                                        global.set 17
                                        global.get 16
                                        global.get 17
                                        i64.lt_s
                                        if
                                          i32.const 3
                                          local.set 0
                                          br 17
                                        end
                                        i32.const 1
                                        local.set 0
                                        br 16
                                      end
                                      global.get 15
                                      i32.wrap_i64
                                      i32.const -32
                                      i32.add
                                      i64.load
                                      global.set 0
                                      global.get 0
                                      global.set 3
                                      global.get 3
                                      i64.const 3
                                      i64.and
                                      global.set 3
                                      global.get 3
                                      local.set 2
                                      i64.const 0
                                      local.set 3
                                      local.get 2
                                      global.set 16
                                      local.get 3
                                      global.set 17
                                      global.get 16
                                      global.get 17
                                      i64.ne
                                      if
                                        i32.const 14
                                        local.set 0
                                        br 16
                                      end
                                      global.get 0
                                      local.set 2
                                      i64.const 800
                                      local.set 3
                                      local.get 2
                                      global.set 16
                                      local.get 3
                                      global.set 17
                                      i64.const 111
                                      i64.const 47
                                      global.get 16
                                      global.get 17
                                      i64.gt_s
                                      select
                                      global.set 0
                                      i32.const 2
                                      local.set 0
                                      br 15
                                    end
                                    i32.const 4
                                    local.set 0
                                    br 14
                                  end
                                  i64.const 47
                                  global.set 0
                                  i32.const 4
                                  local.set 0
                                  br 13
                                end
                                global.get 0
                                i64.const 47
                                i64.eq
                                if
                                  i32.const 5
                                  local.set 0
                                  br 13
                                end
                                i64.const 8
                                global.set 0
                                i32.const 12
                                local.set 0
                                br 12
                              end
                              global.get 15
                              i32.wrap_i64
                              i32.const -40
                              i32.add
                              i64.load
                              global.set 0
                              global.get 0
                              global.set 3
                              global.get 3
                              i64.const 3
                              i64.and
                              global.set 3
                              global.get 3
                              local.set 2
                              i64.const 0
                              local.set 3
                              local.get 2
                              global.set 16
                              local.get 3
                              global.set 17
                              global.get 16
                              global.get 17
                              i64.ne
                              if
                                i32.const 15
                                local.set 0
                                br 12
                              end
                              global.get 0
                              local.set 2
                              i64.const 88
                              local.set 3
                              local.get 2
                              global.set 16
                              local.get 3
                              global.set 17
                              global.get 16
                              global.get 17
                              i64.ne
                              if
                                i32.const 8
                                local.set 0
                                br 12
                              end
                              i32.const 6
                              local.set 0
                              br 11
                            end
                            global.get 15
                            i32.wrap_i64
                            i32.const -48
                            i32.add
                            i64.load
                            global.set 0
                            global.get 0
                            global.set 3
                            global.get 3
                            i64.const 3
                            i64.and
                            global.set 3
                            global.get 3
                            local.set 2
                            i64.const 0
                            local.set 3
                            local.get 2
                            global.set 16
                            local.get 3
                            global.set 17
                            global.get 16
                            global.get 17
                            i64.ne
                            if
                              i32.const 16
                              local.set 0
                              br 11
                            end
                            global.get 0
                            local.set 2
                            i64.const 4
                            local.set 3
                            local.get 2
                            global.set 16
                            local.get 3
                            global.set 17
                            i64.const 111
                            i64.const 47
                            global.get 16
                            global.get 17
                            i64.eq
                            select
                            global.set 0
                            i32.const 7
                            local.set 0
                            br 10
                          end
                          i32.const 9
                          local.set 0
                          br 9
                        end
                        i64.const 47
                        global.set 0
                        i32.const 9
                        local.set 0
                        br 8
                      end
                      global.get 0
                      i64.const 47
                      i64.eq
                      if
                        i32.const 10
                        local.set 0
                        br 8
                      end
                      i64.const 4
                      global.set 0
                      i32.const 11
                      local.set 0
                      br 7
                    end
                    i64.const 0
                    global.set 0
                    i32.const 11
                    local.set 0
                    br 6
                  end
                  i32.const 12
                  local.set 0
                  br 5
                end
                return
              end
              global.get 15
              i32.wrap_i64
              i32.const -56
              i32.add
              global.get 0
              i64.store
              i64.const 2000
              global.set 0
              i64.const 0
              global.set 7
              global.get 15
              i64.const -64
              i64.add
              global.set 15
              call 49
              global.get 15
              i64.const 64
              i64.add
              global.set 15
              global.get 0
              local.set 2
              i64.const 47
              local.set 3
              local.get 2
              global.set 16
              local.get 3
              global.set 17
              global.get 16
              global.get 17
              i64.eq
              if
                i32.const 3
                local.set 0
                br 4
              end
              i32.const 1
              local.set 0
              br 3
            end
            global.get 15
            i32.wrap_i64
            i32.const -56
            i32.add
            global.get 0
            i64.store
            i64.const 800
            global.set 0
            i64.const 0
            global.set 7
            global.get 15
            i64.const -64
            i64.add
            global.set 15
            call 47
            global.get 15
            i64.const 64
            i64.add
            global.set 15
            i32.const 2
            local.set 0
            br 2
          end
          global.get 15
          i32.wrap_i64
          i32.const -64
          i32.add
          global.get 0
          i64.store
          i64.const 88
          global.set 0
          i64.const 0
          global.set 7
          global.get 15
          i64.const -80
          i64.add
          global.set 15
          call 42
          global.get 15
          i64.const 80
          i64.add
          global.set 15
          global.get 0
          local.set 2
          i64.const 47
          local.set 3
          local.get 2
          global.set 16
          local.get 3
          global.set 17
          global.get 16
          global.get 17
          i64.eq
          if
            i32.const 8
            local.set 0
            br 2
          end
          i32.const 6
          local.set 0
          br 1
        end
        global.get 15
        i32.wrap_i64
        i32.const -64
        i32.add
        global.get 0
        i64.store
        i64.const 4
        global.set 0
        i64.const 0
        global.set 7
        global.get 15
        i64.const -80
        i64.add
        global.set 15
        call 42
        global.get 15
        i64.const 80
        i64.add
        global.set 15
        i32.const 7
        local.set 0
        br 0
      end
    end
  )
  (func (;19;) (type 0)
    unreachable
  )
  (func (;20;) (type 0)
    unreachable
  )
  (func (;21;) (type 0)
    unreachable
  )
  (func (;22;) (type 0)
    unreachable
  )
  (func (;23;) (type 0)
    unreachable
  )
  (func (;24;) (type 0)
    unreachable
  )
  (func (;25;) (type 0)
    unreachable
  )
  (func (;26;) (type 0)
    unreachable
  )
  (func (;27;) (type 0)
    unreachable
  )
  (func (;28;) (type 0)
    unreachable
  )
  (func (;29;) (type 0)
    unreachable
  )
  (func (;30;) (type 0)
    unreachable
  )
  (func (;31;) (type 0)
    unreachable
  )
  (func (;32;) (type 0)
    global.get 0
    global.set 1
    i64.const 4
    global.set 0
    i64.const 0
    global.set 7
    call 20
  )
  (func (;33;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 19
  )
  (func (;34;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 19
  )
  (func (;35;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 20
  )
  (func (;36;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 20
  )
  (func (;37;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 21
  )
  (func (;38;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 21
  )
  (func (;39;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 22
  )
  (func (;40;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 22
  )
  (func (;41;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 23
  )
  (func (;42;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 23
  )
  (func (;43;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 24
  )
  (func (;44;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 24
  )
  (func (;45;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 25
  )
  (func (;46;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 25
  )
  (func (;47;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 26
  )
  (func (;48;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 26
  )
  (func (;49;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 27
  )
  (func (;50;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 27
  )
  (func (;51;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 28
  )
  (func (;52;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 28
  )
  (func (;53;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 29
  )
  (func (;54;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 29
  )
  (func (;55;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 30
  )
  (func (;56;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 30
  )
  (func (;57;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 8
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 31
  )
  (func (;58;) (type 0)
    global.get 15
    i32.wrap_i64
    i32.const 16
    i32.add
    i64.load
    global.set 1
    global.get 0
    global.set 2
    i64.const 8
    global.set 0
    i64.const 0
    global.set 7
    call 31
  )
  (func (;59;) (type 1)
    (local i32 i32)
    (local i64 i64 i64)
    (local f64)
    i64.const 589824
    global.set 11
    i64.const 2293760
    global.set 12
    i64.const 266240
    global.set 15
    i64.const 0
    global.set 41
    i32.const 0
    global.set 43
    i32.const 268064
    i64.const 270336
    i64.store
    i32.const 268072
    i64.const 0
    i64.store
    global.get 11
    global.set 7
    global.get 7
    i64.const 9
    i64.add
    global.set 7
    global.get 11
    i64.const 24
    i64.add
    global.set 11
    i64.const 4195336
    global.set 3
    global.get 7
    i32.wrap_i64
    i32.const -9
    i32.add
    global.get 3
    i64.store
    i64.const 1
    global.set 0
    global.get 7
    i32.wrap_i64
    i32.const -1
    i32.add
    global.get 0
    i64.store
    global.get 11
    global.set 0
    global.get 0
    i64.const 9
    i64.add
    global.set 0
    global.get 11
    i64.const 24
    i64.add
    global.set 11
    i64.const 4196356
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const -9
    i32.add
    global.get 3
    i64.store
    global.get 7
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const -1
    i32.add
    global.get 3
    i64.store
    i64.const 63
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const 7
    i32.add
    global.get 3
    i64.store
    global.get 0
    global.set 45
    global.get 45
    global.set 0
    global.get 0
    return
  )
  (func (;60;) (type 2)
    (local i32 i32)
    local.get 0
    i32.const 0
    i32.lt_s
    if
      i32.const 0
      return
    end
    local.get 0
    i32.const 7
    i32.add
    i32.const -8
    i32.and
    local.set 1
    local.get 1
    local.get 0
    i32.lt_u
    global.get 19
    local.get 1
    i32.add
    i32.const 262144
    i32.gt_u
    i32.or
    if
      i32.const 0
      return
    end
    i32.const 327680
    global.get 19
    i32.add
    local.set 2
    global.get 19
    local.get 1
    i32.add
    global.set 19
    local.get 2
  )
  (func (;61;) (type 0)
    i32.const 0
    global.set 19
  )
  (func (;62;) (type 3)
    i32.const 40
  )
  (func (;63;) (type 4)
    (local i32 i32)
    local.get 0
    i32.const 4096
    i32.lt_u
    if
      i32.const 4096
      local.set 0
    end
    i32.const 40
    call 60
    local.set 2
    local.get 2
    i32.eqz
    if
      i32.const 0
      return
    end
    local.get 0
    call 60
    local.set 3
    local.get 3
    i32.eqz
    if
      i32.const 0
      return
    end
    local.get 2
    local.get 3
    i32.store
    local.get 2
    i32.const 4
    i32.add
    local.get 0
    i32.store
    local.get 2
    i32.const 8
    i32.add
    i32.const 0
    i32.store
    local.get 2
    i32.const 16
    i32.add
    local.get 1
    i64.store
    local.get 2
    i32.const 24
    i32.add
    i64.const 0
    i64.store
    local.get 2
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 2
    i32.const 36
    i32.add
    i32.const 0
    i32.store
    local.get 2
  )
  (func (;64;) (type 5)
    (local i32)
    local.get 0
    i32.eqz
    local.get 1
    i32.const 104
    i32.le_u
    i32.or
    if
      i32.const 0
      return
    end
    i32.const 48
    local.set 3
    local.get 0
    local.get 0
    local.get 3
    i32.add
    i32.store
    local.get 0
    i32.const 4
    i32.add
    local.get 1
    local.get 3
    i32.sub
    i32.store
    local.get 0
    i32.const 8
    i32.add
    i32.const 0
    i32.store
    local.get 0
    i32.const 16
    i32.add
    local.get 2
    i64.store
    local.get 0
    i32.const 24
    i32.add
    i64.const 0
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 0
    i32.const 36
    i32.add
    i32.const 0
    i32.store
    local.get 0
  )
  (func (;65;) (type 6)
    local.get 0
    i32.eqz
    if
      return
    end
    local.get 0
    i32.const 8
    i32.add
    i32.const 0
    i32.store
    local.get 0
    i32.const 24
    i32.add
    i64.const 0
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
  )
  (func (;66;) (type 6)
  )
  (func (;67;) (type 2)
    local.get 0
    i32.eqz
    if
      i32.const -1
      return
    end
    local.get 0
    i32.const 32
    i32.add
    i32.load
  )
  (func (;68;) (type 14)
    (local i32 i32 i32 i32 i32)
    (local i64 i64)
    local.get 0
    i32.eqz
    if
      i64.const -1
      return
    end
    local.get 0
    i32.load
    local.set 5
    local.get 5
    i32.eqz
    if
      i64.const -1
      return
    end
    local.get 0
    i32.const 4
    i32.add
    i32.load
    local.set 6
    local.get 0
    i32.const 16
    i32.add
    i64.load
    local.set 10
    local.get 0
    i32.const 24
    i32.add
    i64.load
    local.set 11
    local.get 10
    i64.const 0
    i64.gt_u
    local.get 11
    local.get 10
    i64.ge_u
    i32.and
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -3
      i32.store
      i64.const -3
      return
    end
    local.get 0
    i32.const 24
    i32.add
    local.get 11
    i64.const 1
    i64.add
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 5
    local.get 0
    i32.const 8
    i32.add
    i32.load
    i32.add
    i64.extend_i32_u
    global.set 11
    local.get 5
    local.get 6
    i32.add
    i64.extend_i32_u
    global.set 12
    i64.const 266240
    global.set 15
    local.get 1
    i64.const 2
    i64.shl
    global.set 1
    local.get 2
    i64.const 2
    i64.shl
    global.set 2
    local.get 3
    i64.const 2
    i64.shl
    global.set 3
    local.get 4
    i64.const 2
    i64.shl
    global.set 4
    i64.const 32
    global.set 7
    call 18
    global.get 11
    local.get 5
    i64.extend_i32_u
    i64.ge_u
    global.get 11
    local.get 5
    local.get 6
    i32.add
    i64.extend_i32_u
    i64.le_u
    i32.and
    if
      local.get 0
      i32.const 8
      i32.add
      global.get 11
      i32.wrap_i64
      local.get 5
      i32.sub
      i32.store
    end
    global.get 0
    i64.const 2
    i64.shr_s
  )
  (data (;0;) (i32.const 270336) "\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00")
)
