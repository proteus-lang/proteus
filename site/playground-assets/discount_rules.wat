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
  (type (;9;) (func (param i32 i64 i64) (result i64)))
  (type (;10;) (func (param i32 i32 i32) (result i64)))
  (type (;11;) (func (param i32 i32 i32 i32 i32 i32) (result i32)))
  (table (;0;) 44 funcref)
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
  (export "discount_wasm_alloc" (func 50))
  (export "discount_wasm_reset" (func 51))
  (export "discount_ctx_sizeof" (func 52))
  (export "discount_ctx_create" (func 53))
  (export "discount_ctx_init_static" (func 54))
  (export "discount_ctx_reset" (func 55))
  (export "discount_ctx_destroy" (func 56))
  (export "discount_ctx_last_error" (func 57))
  (export "discount_eval_discount" (func 58))
  (export "discount_checksum_bytes" (func 59))
  (export "discount_echo_bytes" (func 60))
  (elem (;0;) (i32.const 0) func 0 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 22)
  (func (;0;) (type 0)
    unreachable
  )
  (func (;1;) (type 7)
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
  (func (;2;) (type 8)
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
  (func (;3;) (type 8)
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
  (func (;4;) (type 8)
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
  (func (;5;) (type 8)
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
  (func (;6;) (type 0)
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
                                          i32.const 11
                                          local.set 0
                                          br 17
                                        end
                                        global.get 0
                                        local.set 2
                                        i64.const 8
                                        local.set 3
                                        local.get 2
                                        global.set 16
                                        local.get 3
                                        global.set 17
                                        global.get 16
                                        global.get 17
                                        i64.ne
                                        if
                                          i32.const 4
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
                                      global.get 15
                                      i32.wrap_i64
                                      i32.const -40
                                      i32.add
                                      global.get 0
                                      i64.store
                                      i64.const 320
                                      global.set 0
                                      global.get 15
                                      i32.wrap_i64
                                      i32.const -40
                                      i32.add
                                      i64.load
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
                                        i32.const 12
                                        local.set 0
                                        br 16
                                      end
                                      global.get 0
                                      global.set 4
                                      global.get 4
                                      i64.const 2
                                      i64.shr_s
                                      global.set 4
                                      global.get 4
                                      local.set 2
                                      global.get 15
                                      i32.wrap_i64
                                      i32.const -40
                                      i32.add
                                      i64.load
                                      local.set 3
                                      local.get 2
                                      local.get 3
                                      call 5
                                      global.set 3
                                      local.get 2
                                      local.get 3
                                      i64.mul
                                      global.set 4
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
                                        i32.const 12
                                        local.set 0
                                        br 16
                                      end
                                      global.get 4
                                      global.set 0
                                      i32.const 2
                                      local.set 0
                                      br 15
                                    end
                                    global.get 15
                                    i32.wrap_i64
                                    i32.const -48
                                    i32.add
                                    global.get 0
                                    i64.store
                                    i64.const 400
                                    global.set 0
                                    global.get 15
                                    i32.wrap_i64
                                    i32.const -48
                                    i32.add
                                    i64.load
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
                                      br 15
                                    end
                                    global.get 0
                                    local.set 2
                                    i64.const 0
                                    local.set 3
                                    local.get 2
                                    global.set 16
                                    local.get 3
                                    global.set 17
                                    global.get 16
                                    global.get 17
                                    i64.eq
                                    if
                                      i32.const 13
                                      local.set 0
                                      br 15
                                    end
                                    global.get 0
                                    local.set 2
                                    i64.const -4
                                    local.set 3
                                    local.get 2
                                    global.set 16
                                    local.get 3
                                    global.set 17
                                    global.get 16
                                    global.get 17
                                    i64.eq
                                    if
                                      i32.const 13
                                      local.set 0
                                      br 15
                                    end
                                    global.get 0
                                    global.set 4
                                    global.get 15
                                    i32.wrap_i64
                                    i32.const -48
                                    i32.add
                                    i64.load
                                    global.set 0
                                    global.get 0
                                    i64.const 2
                                    i64.shr_s
                                    global.set 0
                                    global.get 4
                                    i64.const 2
                                    i64.shr_s
                                    global.set 4
                                    global.get 0
                                    local.set 2
                                    global.get 4
                                    local.set 3
                                    local.get 2
                                    local.get 3
                                    i64.rem_s
                                    global.set 3
                                    local.get 2
                                    local.get 3
                                    i64.div_s
                                    global.set 0
                                    global.get 0
                                    i64.const 2
                                    i64.shl
                                    global.set 0
                                    i32.const 3
                                    local.set 0
                                    br 14
                                  end
                                  i32.const 10
                                  local.set 0
                                  br 13
                                end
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
                                  i32.const 14
                                  local.set 0
                                  br 13
                                end
                                global.get 0
                                local.set 2
                                i64.const 4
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
                                  br 13
                                end
                                i32.const 5
                                local.set 0
                                br 12
                              end
                              global.get 15
                              i32.wrap_i64
                              i32.const -32
                              i32.add
                              i64.load
                              global.set 0
                              global.get 15
                              i32.wrap_i64
                              i32.const -40
                              i32.add
                              global.get 0
                              i64.store
                              i64.const 360
                              global.set 0
                              global.get 15
                              i32.wrap_i64
                              i32.const -40
                              i32.add
                              i64.load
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
                              global.set 4
                              global.get 4
                              i64.const 2
                              i64.shr_s
                              global.set 4
                              global.get 4
                              local.set 2
                              global.get 15
                              i32.wrap_i64
                              i32.const -40
                              i32.add
                              i64.load
                              local.set 3
                              local.get 2
                              local.get 3
                              call 5
                              global.set 3
                              local.get 2
                              local.get 3
                              i64.mul
                              global.set 4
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
                              global.get 4
                              global.set 0
                              i32.const 6
                              local.set 0
                              br 11
                            end
                            global.get 15
                            i32.wrap_i64
                            i32.const -48
                            i32.add
                            global.get 0
                            i64.store
                            i64.const 400
                            global.set 0
                            global.get 15
                            i32.wrap_i64
                            i32.const -48
                            i32.add
                            i64.load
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
                            i64.const 0
                            local.set 3
                            local.get 2
                            global.set 16
                            local.get 3
                            global.set 17
                            global.get 16
                            global.get 17
                            i64.eq
                            if
                              i32.const 16
                              local.set 0
                              br 11
                            end
                            global.get 0
                            local.set 2
                            i64.const -4
                            local.set 3
                            local.get 2
                            global.set 16
                            local.get 3
                            global.set 17
                            global.get 16
                            global.get 17
                            i64.eq
                            if
                              i32.const 16
                              local.set 0
                              br 11
                            end
                            global.get 0
                            global.set 4
                            global.get 15
                            i32.wrap_i64
                            i32.const -48
                            i32.add
                            i64.load
                            global.set 0
                            global.get 0
                            i64.const 2
                            i64.shr_s
                            global.set 0
                            global.get 4
                            i64.const 2
                            i64.shr_s
                            global.set 4
                            global.get 0
                            local.set 2
                            global.get 4
                            local.set 3
                            local.get 2
                            local.get 3
                            i64.rem_s
                            global.set 3
                            local.get 2
                            local.get 3
                            i64.div_s
                            global.set 0
                            global.get 0
                            i64.const 2
                            i64.shl
                            global.set 0
                            i32.const 7
                            local.set 0
                            br 10
                          end
                          i32.const 9
                          local.set 0
                          br 9
                        end
                        global.get 15
                        i32.wrap_i64
                        i32.const -32
                        i32.add
                        i64.load
                        global.set 0
                        i32.const 9
                        local.set 0
                        br 8
                      end
                      i32.const 10
                      local.set 0
                      br 7
                    end
                    return
                  end
                  global.get 15
                  i32.wrap_i64
                  i32.const -40
                  i32.add
                  global.get 0
                  i64.store
                  i64.const 8
                  global.set 0
                  i64.const 0
                  global.set 7
                  global.get 15
                  i64.const -48
                  i64.add
                  global.set 15
                  call 31
                  global.get 15
                  i64.const 48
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
                    i32.const 4
                    local.set 0
                    br 6
                  end
                  i32.const 1
                  local.set 0
                  br 5
                end
                i64.const 0
                global.set 7
                global.get 15
                i64.const -48
                i64.add
                global.set 15
                call 27
                global.get 15
                i64.const 48
                i64.add
                global.set 15
                i32.const 2
                local.set 0
                br 4
              end
              i64.const 0
              global.set 7
              global.get 15
              i64.const -64
              i64.add
              global.set 15
              call 42
              global.get 15
              i64.const 64
              i64.add
              global.set 15
              i32.const 3
              local.set 0
              br 3
            end
            global.get 15
            i32.wrap_i64
            i32.const -40
            i32.add
            global.get 0
            i64.store
            i64.const 4
            global.set 0
            i64.const 0
            global.set 7
            global.get 15
            i64.const -48
            i64.add
            global.set 15
            call 31
            global.get 15
            i64.const 48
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
              br 3
            end
            i32.const 5
            local.set 0
            br 2
          end
          i64.const 0
          global.set 7
          global.get 15
          i64.const -48
          i64.add
          global.set 15
          call 27
          global.get 15
          i64.const 48
          i64.add
          global.set 15
          i32.const 6
          local.set 0
          br 1
        end
        i64.const 0
        global.set 7
        global.get 15
        i64.const -64
        i64.add
        global.set 15
        call 42
        global.get 15
        i64.const 64
        i64.add
        global.set 15
        i32.const 7
        local.set 0
        br 0
      end
    end
  )
  (func (;7;) (type 0)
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
                              local.get 0
                              br_table 0 1 2 3 4 5 6 7 8 9 10 12
                            end
                            global.get 15
                            i32.wrap_i64
                            i32.const -24
                            i32.add
                            global.get 1
                            i64.store
                            global.get 15
                            i32.wrap_i64
                            i32.const -24
                            i32.add
                            i64.load
                            global.set 0
                            global.get 0
                            i64.const 7
                            i64.sub
                            global.set 0
                            global.get 0
                            i32.wrap_i64
                            i64.load
                            global.set 0
                            global.get 15
                            i32.wrap_i64
                            i32.const -32
                            i32.add
                            global.get 0
                            i64.store
                            i64.const 0
                            global.set 0
                            global.get 15
                            i32.wrap_i64
                            i32.const -56
                            i32.add
                            global.get 0
                            i64.store
                            i64.const 0
                            global.set 0
                            global.get 15
                            i32.wrap_i64
                            i32.const -64
                            i32.add
                            global.get 0
                            i64.store
                            global.get 15
                            i32.wrap_i64
                            i32.const -56
                            i32.add
                            i64.load
                            global.set 3
                            global.get 15
                            i32.wrap_i64
                            i32.const -40
                            i32.add
                            global.get 3
                            i64.store
                            i64.const 0
                            global.set 3
                            global.get 15
                            i32.wrap_i64
                            i32.const -48
                            i32.add
                            global.get 3
                            i64.store
                            i32.const 1
                            local.set 0
                            br 10
                            i32.const 7
                            local.set 0
                            br 10
                          end
                          global.get 15
                          i32.wrap_i64
                          i32.const -40
                          i32.add
                          i64.load
                          global.set 0
                          global.get 15
                          i32.wrap_i64
                          i32.const -56
                          i32.add
                          global.get 0
                          i64.store
                          global.get 15
                          i32.wrap_i64
                          i32.const -32
                          i32.add
                          i64.load
                          global.set 0
                          global.get 0
                          global.set 3
                          global.get 3
                          global.get 15
                          i32.wrap_i64
                          i32.const -56
                          i32.add
                          i64.load
                          i64.or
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
                            i32.const 8
                            local.set 0
                            br 10
                          end
                          global.get 15
                          i32.wrap_i64
                          i32.const -56
                          i32.add
                          i64.load
                          local.set 2
                          global.get 0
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
                            br 10
                          end
                          i32.const 2
                          local.set 0
                          br 9
                        end
                        global.get 15
                        i32.wrap_i64
                        i32.const -48
                        i32.add
                        i64.load
                        global.set 0
                        i32.const 6
                        local.set 0
                        br 8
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
                        i32.const 9
                        local.set 0
                        br 8
                      end
                      global.get 0
                      global.set 4
                      global.get 4
                      local.set 2
                      i64.const 4
                      local.set 3
                      local.get 2
                      local.get 3
                      call 3
                      global.set 3
                      local.get 2
                      local.get 3
                      i64.add
                      global.set 4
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
                        i32.const 9
                        local.set 0
                        br 8
                      end
                      global.get 4
                      global.set 0
                      i32.const 4
                      local.set 0
                      br 7
                    end
                    global.get 15
                    i32.wrap_i64
                    i32.const -56
                    i32.add
                    global.get 0
                    i64.store
                    global.get 15
                    i32.wrap_i64
                    i32.const -40
                    i32.add
                    i64.load
                    global.set 0
                    global.get 0
                    i64.const 2
                    i64.shr_s
                    global.set 0
                    global.get 15
                    i32.wrap_i64
                    i32.const -24
                    i32.add
                    i64.load
                    global.set 3
                    global.get 3
                    i32.wrap_i64
                    global.get 0
                    i32.wrap_i64
                    i32.add
                    i32.const 1
                    i32.add
                    i64.load8_u
                    global.set 0
                    global.get 0
                    i64.const 2
                    i64.shl
                    global.set 0
                    global.get 0
                    global.set 5
                    global.get 15
                    i32.wrap_i64
                    i32.const -48
                    i32.add
                    i64.load
                    global.set 0
                    global.get 15
                    i32.wrap_i64
                    i32.const -72
                    i32.add
                    global.get 0
                    i64.store
                    global.get 5
                    global.set 0
                    global.get 0
                    global.set 3
                    global.get 3
                    global.get 15
                    i32.wrap_i64
                    i32.const -72
                    i32.add
                    i64.load
                    i64.or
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
                      i32.const 10
                      local.set 0
                      br 7
                    end
                    global.get 0
                    global.set 4
                    global.get 4
                    local.set 2
                    global.get 15
                    i32.wrap_i64
                    i32.const -72
                    i32.add
                    i64.load
                    local.set 3
                    local.get 2
                    local.get 3
                    call 3
                    global.set 3
                    local.get 2
                    local.get 3
                    i64.add
                    global.set 4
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
                      i32.const 10
                      local.set 0
                      br 7
                    end
                    global.get 4
                    global.set 0
                    i32.const 5
                    local.set 0
                    br 6
                  end
                  global.get 15
                  i32.wrap_i64
                  i32.const -64
                  i32.add
                  global.get 0
                  i64.store
                  global.get 15
                  i32.wrap_i64
                  i32.const -56
                  i32.add
                  i64.load
                  global.set 0
                  global.get 15
                  i32.wrap_i64
                  i32.const -72
                  i32.add
                  global.get 0
                  i64.store
                  global.get 15
                  i32.wrap_i64
                  i32.const -64
                  i32.add
                  i64.load
                  global.set 0
                  global.get 15
                  i32.wrap_i64
                  i32.const -80
                  i32.add
                  global.get 0
                  i64.store
                  global.get 15
                  i32.wrap_i64
                  i32.const -72
                  i32.add
                  i64.load
                  global.set 3
                  global.get 15
                  i32.wrap_i64
                  i32.const -40
                  i32.add
                  global.get 3
                  i64.store
                  global.get 0
                  global.set 3
                  global.get 15
                  i32.wrap_i64
                  i32.const -48
                  i32.add
                  global.get 3
                  i64.store
                  i32.const 1
                  local.set 0
                  br 5
                end
                i32.const 7
                local.set 0
                br 4
              end
              return
            end
            i64.const 0
            global.set 7
            global.get 15
            i64.const -64
            i64.add
            global.set 15
            call 39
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
              br 3
            end
            i32.const 2
            local.set 0
            br 2
          end
          global.get 15
          i32.wrap_i64
          i32.const -56
          i32.add
          global.get 0
          i64.store
          i64.const 4
          global.set 0
          i64.const 0
          global.set 7
          global.get 15
          i64.const -64
          i64.add
          global.set 15
          call 23
          global.get 15
          i64.const 64
          i64.add
          global.set 15
          i32.const 4
          local.set 0
          br 1
        end
        i64.const 0
        global.set 7
        global.get 15
        i64.const -80
        i64.add
        global.set 15
        call 23
        global.get 15
        i64.const 80
        i64.add
        global.set 15
        i32.const 5
        local.set 0
        br 0
      end
    end
  )
  (func (;8;) (type 0)
    (local i32 i32)
    (local i64 i64 i64)
    (local f64)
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
    i32.const -24
    i32.add
    i64.load
    global.set 0
    return
  )
  (func (;9;) (type 0)
    unreachable
  )
  (func (;10;) (type 0)
    unreachable
  )
  (func (;11;) (type 0)
    unreachable
  )
  (func (;12;) (type 0)
    unreachable
  )
  (func (;13;) (type 0)
    unreachable
  )
  (func (;14;) (type 0)
    unreachable
  )
  (func (;15;) (type 0)
    unreachable
  )
  (func (;16;) (type 0)
    unreachable
  )
  (func (;17;) (type 0)
    unreachable
  )
  (func (;18;) (type 0)
    unreachable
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
    global.get 0
    global.set 1
    i64.const 4
    global.set 0
    i64.const 0
    global.set 7
    call 10
  )
  (func (;23;) (type 0)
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
    call 9
  )
  (func (;24;) (type 0)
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
    call 9
  )
  (func (;25;) (type 0)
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
    call 10
  )
  (func (;26;) (type 0)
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
    call 10
  )
  (func (;27;) (type 0)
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
    call 11
  )
  (func (;28;) (type 0)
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
    call 11
  )
  (func (;29;) (type 0)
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
    call 12
  )
  (func (;30;) (type 0)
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
    call 12
  )
  (func (;31;) (type 0)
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
    call 13
  )
  (func (;32;) (type 0)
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
    call 13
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
    call 14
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
    call 14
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
    call 15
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
    call 15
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
    call 16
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
    call 16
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
    call 17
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
    call 17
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
    call 18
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
    call 18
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
    call 19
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
    call 19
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
    call 20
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
    call 20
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
    call 21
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
    call 21
  )
  (func (;49;) (type 1)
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
    i64.const 3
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
    global.set 5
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
    i64.const 2
    global.set 0
    global.get 7
    i32.wrap_i64
    i32.const -1
    i32.add
    global.get 0
    i64.store
    global.get 7
    global.set 0
    global.get 15
    i32.wrap_i64
    i32.const -16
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
    global.get 15
    i32.wrap_i64
    i32.const -16
    i32.add
    i64.load
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const -1
    i32.add
    global.get 3
    i64.store
    global.get 5
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const 7
    i32.add
    global.get 3
    i64.store
    global.get 0
    global.set 5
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
    global.get 7
    global.set 0
    global.get 15
    i32.wrap_i64
    i32.const -16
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
    global.get 15
    i32.wrap_i64
    i32.const -16
    i32.add
    i64.load
    global.set 3
    global.get 0
    i32.wrap_i64
    i32.const -1
    i32.add
    global.get 3
    i64.store
    global.get 5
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
  (func (;50;) (type 2)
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
  (func (;51;) (type 0)
    i32.const 0
    global.set 19
  )
  (func (;52;) (type 3)
    i32.const 40
  )
  (func (;53;) (type 4)
    (local i32 i32)
    local.get 0
    i32.const 4096
    i32.lt_u
    if
      i32.const 4096
      local.set 0
    end
    i32.const 40
    call 50
    local.set 2
    local.get 2
    i32.eqz
    if
      i32.const 0
      return
    end
    local.get 0
    call 50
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
  (func (;54;) (type 5)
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
  (func (;55;) (type 6)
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
  (func (;56;) (type 6)
  )
  (func (;57;) (type 2)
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
  (func (;58;) (type 9)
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
    local.set 3
    local.get 3
    i32.eqz
    if
      i64.const -1
      return
    end
    local.get 0
    i32.const 4
    i32.add
    i32.load
    local.set 4
    local.get 0
    i32.const 16
    i32.add
    i64.load
    local.set 8
    local.get 0
    i32.const 24
    i32.add
    i64.load
    local.set 9
    local.get 8
    i64.const 0
    i64.gt_u
    local.get 9
    local.get 8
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
    local.get 9
    i64.const 1
    i64.add
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 3
    local.get 0
    i32.const 8
    i32.add
    i32.load
    i32.add
    i64.extend_i32_u
    global.set 11
    local.get 3
    local.get 4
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
    i64.const 16
    global.set 7
    call 6
    global.get 11
    local.get 3
    i64.extend_i32_u
    i64.ge_u
    global.get 11
    local.get 3
    local.get 4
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
      local.get 3
      i32.sub
      i32.store
    end
    global.get 0
    i64.const 2
    i64.shr_s
  )
  (func (;59;) (type 10)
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
    local.set 3
    local.get 3
    i32.eqz
    if
      i64.const -1
      return
    end
    local.get 0
    i32.const 4
    i32.add
    i32.load
    local.set 4
    local.get 0
    i32.const 16
    i32.add
    i64.load
    local.set 8
    local.get 0
    i32.const 24
    i32.add
    i64.load
    local.set 9
    local.get 8
    i64.const 0
    i64.gt_u
    local.get 9
    local.get 8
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
    local.get 9
    i64.const 1
    i64.add
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 1
    i32.eqz
    local.get 2
    i32.const 0
    i32.gt_u
    i32.and
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -1
      i32.store
      i64.const -1
      return
    end
    local.get 2
    i32.const 16777216
    i32.gt_u
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -2
      i32.store
      i64.const -2
      return
    end
    local.get 3
    local.get 0
    i32.const 8
    i32.add
    i32.load
    i32.add
    i64.extend_i32_u
    global.set 11
    local.get 3
    local.get 4
    i32.add
    i64.extend_i32_u
    global.set 12
    i64.const 266240
    global.set 15
    local.get 2
    i32.const 7
    i32.add
    i32.const -8
    i32.and
    i32.const 8
    i32.add
    local.set 5
    global.get 11
    local.get 5
    i64.extend_i32_u
    i64.add
    global.get 12
    i64.gt_u
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -4
      i32.store
      i64.const -4
      return
    end
    global.get 11
    i32.wrap_i64
    local.get 2
    i64.extend_i32_u
    i64.const 2
    i64.shl
    i64.store
    local.get 2
    i32.const 0
    i32.gt_u
    if
      global.get 11
      i32.wrap_i64
      i32.const 8
      i32.add
      local.get 1
      local.get 2
      call 1
    end
    global.get 11
    i64.const 7
    i64.or
    global.set 1
    global.get 11
    local.get 5
    i64.extend_i32_u
    i64.add
    global.set 11
    i64.const 8
    global.set 7
    call 7
    global.get 11
    local.get 3
    i64.extend_i32_u
    i64.ge_u
    global.get 11
    local.get 3
    local.get 4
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
      local.get 3
      i32.sub
      i32.store
    end
    global.get 0
    i64.const 2
    i64.shr_s
  )
  (func (;60;) (type 11)
    (local i32 i32 i32 i32 i32)
    (local i64 i64)
    local.get 0
    i32.eqz
    if
      i32.const -1
      return
    end
    local.get 0
    i32.load
    local.set 6
    local.get 6
    i32.eqz
    if
      i32.const -1
      return
    end
    local.get 0
    i32.const 4
    i32.add
    i32.load
    local.set 7
    local.get 0
    i32.const 16
    i32.add
    i64.load
    local.set 11
    local.get 0
    i32.const 24
    i32.add
    i64.load
    local.set 12
    local.get 11
    i64.const 0
    i64.gt_u
    local.get 12
    local.get 11
    i64.ge_u
    i32.and
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -3
      i32.store
      i32.const -3
      return
    end
    local.get 0
    i32.const 24
    i32.add
    local.get 12
    i64.const 1
    i64.add
    i64.store
    local.get 0
    i32.const 32
    i32.add
    i32.const 0
    i32.store
    local.get 1
    i32.eqz
    local.get 2
    i32.const 0
    i32.gt_u
    i32.and
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -1
      i32.store
      i32.const -1
      return
    end
    local.get 2
    i32.const 16777216
    i32.gt_u
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -2
      i32.store
      i32.const -2
      return
    end
    local.get 3
    i32.eqz
    local.get 5
    i32.eqz
    i32.or
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -1
      i32.store
      i32.const -1
      return
    end
    local.get 6
    local.get 0
    i32.const 8
    i32.add
    i32.load
    i32.add
    i64.extend_i32_u
    global.set 11
    local.get 6
    local.get 7
    i32.add
    i64.extend_i32_u
    global.set 12
    i64.const 266240
    global.set 15
    local.get 2
    i32.const 7
    i32.add
    i32.const -8
    i32.and
    i32.const 8
    i32.add
    local.set 8
    global.get 11
    local.get 8
    i64.extend_i32_u
    i64.add
    global.get 12
    i64.gt_u
    if
      local.get 0
      i32.const 32
      i32.add
      i32.const -4
      i32.store
      i32.const -4
      return
    end
    global.get 11
    i32.wrap_i64
    local.get 2
    i64.extend_i32_u
    i64.const 2
    i64.shl
    i64.store
    local.get 2
    i32.const 0
    i32.gt_u
    if
      global.get 11
      i32.wrap_i64
      i32.const 8
      i32.add
      local.get 1
      local.get 2
      call 1
    end
    global.get 11
    i64.const 7
    i64.or
    global.set 1
    global.get 11
    local.get 8
    i64.extend_i32_u
    i64.add
    global.set 11
    local.get 4
    i64.extend_i32_u
    i64.const 2
    i64.shl
    global.set 2
    i64.const 16
    global.set 7
    call 8
    global.get 11
    local.get 6
    i64.extend_i32_u
    i64.ge_u
    global.get 11
    local.get 6
    local.get 7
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
      local.get 6
      i32.sub
      i32.store
    end
    global.get 0
    i64.const 7
    i64.and
    i64.const 7
    i64.eq
    if
      global.get 0
      i64.const 7
      i64.sub
      i32.wrap_i64
      local.set 9
      local.get 9
      i64.load
      i64.const 2
      i64.shr_u
      i32.wrap_i64
      local.set 10
      local.get 10
      local.get 4
      i32.gt_u
      if
        local.get 0
        i32.const 32
        i32.add
        i32.const -5
        i32.store
        i32.const -5
        return
      end
      local.get 10
      i32.const 0
      i32.gt_u
      if
        local.get 3
        local.get 9
        i32.const 8
        i32.add
        local.get 10
        call 1
      end
      local.get 5
      local.get 10
      i32.store
      i32.const 0
      return
    end
    local.get 0
    i32.const 32
    i32.add
    i32.const -1
    i32.store
    i32.const -1
    return
  )
  (data (;0;) (i32.const 270336) "\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00\00")
)
