local M = {}
local Mouse=require('code/mouse_messages')
local Binding=require('code/binding')
local kinds = {[0x100]='down',[0x101]='up',[0x102]='char',
  [0x104]='down',[0x105]='up',[0x106]='char',[0x103]='char',[0x107]='char'}
local barriers = {[0x6]=true,[0x7]=true,[0x8]=true,[0x1c]=true,[0x51]=true,
  [0x10d]=true,[0x10e]=true,[0x10f]=true,[0x82]=true}

-- Pure message adapter. The native owner provides the real HWND and key state.
-- Non-owned windows and unconsumed messages retain all original arguments and
-- CallNextProc's return value. No GetMainProc or SendInput recursion.
function M.new(router, nextProc, modifierState, ownsWindow, exclusiveInput)
  local failed = false
  local debts = {}
  local function stop()
    failed = true
    pcall(router.barrier,router)
  end
  -- Physical flags come from the original wparam; forwarded targets are set after every
  -- remapped button's own flag is cleared.
  local function pointerFlags(wparam,debt)
    local original,targets=wparam,{}
    for name,code in pairs(Binding.buttons) do
      local target=debt[code]
      if type(target)=='string' then
        local held=router.held and router.held[code]
        if (held==nil or held.blocked or held.forwarded==nil) and not Mouse.down(original,name) then
          -- No forwarded hold and the button is up: only its release stays suppressed.
          debt[code]=true
        else
          wparam=Mouse.flags(wparam,name,target,false)
          if not failed and held~=nil and not held.blocked and held.forwarded~=nil then
            targets[#targets+1]=target
          end
        end
      end
    end
    for _,target in ipairs(targets) do wparam=Mouse.flags(wparam,target,target,true) end
    return wparam
  end
  -- True while a remapped button is held, so WM_MOUSEMOVE flags need rewriting.
  local function remapped()
    for _,debt in pairs(debts) do
      for _,code in pairs(Binding.buttons) do
        if type(debt[code])=='string' then return true end
      end
    end
    return false
  end
  return function(priority, hwnd, message, wparam, lparam)
    local button,mouseKind,double=Mouse.decode(message,wparam)
    local kind = mouseKind or kinds[message]
    local raw = lparam % 4294967296
    local physical = button and Binding.buttons[button]
      or math.floor(raw/65536)%256 + 256*(math.floor(raw/16777216)%2)
    local repeated=not button and math.floor(raw/1073741824)%2~=0
    local debt = debts[hwnd]
    -- Once dispatch has stopped, drain only gestures we already consumed.
    -- Retain character debt after key-up because TranslateMessage may have
    -- queued WM_CHAR behind it. A fresh down starts native ownership again.
    if failed then
      if message==0x200 and debt then wparam=pointerFlags(wparam,debt) end
      if debt and kind then
        if kind == 'down' and not repeated then
          debt[physical] = nil
        elseif debt[physical] then return 0 end
      end
      return nextProc(priority,hwnd,message,wparam,lparam)
    end
    local ownOk, owned = pcall(ownsWindow,hwnd)
    if not ownOk then
      stop()
      if debt and kind and debt[physical] then
        if kind == 'down' and not repeated then
          debt[physical] = nil
        else return 0 end
      end
    end
    if not ownOk or not owned then return nextProc(priority,hwnd,message,wparam,lparam) end
    if message==0x20a then
      -- IME/focus still come from the input owner.
      local entered=false
      local ok,consumed=pcall(function()
        local modifiers=modifierState()
        local wheel,mods,delta=Mouse.wheel(wparam,modifiers.mods)
        if not wheel then return false end
        entered=true
        return router:handle({kind='down',wheel=wheel,repeated=false,
          mods=mods,win=modifiers.win,altgr=modifiers.altgr,composing=modifiers.composing,delta=delta})
      end)
      if not ok then stop();if entered then return 0 end
      elseif consumed then return 0 end
    elseif barriers[message] then
      local ok = pcall(router.barrier,router)
      if not ok then stop() end
    elseif kind then
      debts[hwnd] = debt or {}
      debt = debts[hwnd]
      if kind == 'down' and not repeated then debt[physical] = nil end
      local nativeRelease=not button and kind=='up' and debt[physical]==false
      local entered = false
      local ok, consumed,forwarded = pcall(function()
        local modifiers = modifierState()
        local event = {kind=kind,scan=button and 0 or math.floor(raw/65536)%256,button=button,
          extended=not button and math.floor(raw/16777216)%2==1,repeated=repeated,
          mods=modifiers.mods,altgr=modifiers.altgr,win=modifiers.win,
          composing=modifiers.composing,value=wparam,position=button and lparam or nil}
        entered = true
        local routed,target=router:handle(event)
        if nativeRelease then return false end
        if routed then return true,target end
        -- Editor mouse controls retain their native UI handler. Mouse capture
        -- is already exclusive in the router, before this keyboard-only path.
        if not button and exclusiveInput and exclusiveInput(event)==true then return true end
        -- An exclusive editor may close before its release/character arrives.
        -- Keep that gesture suppressed until the next fresh down.
        return not not debt[physical]
      end)
      if not ok then
        stop()
        -- If routing began, a native action may already have happened.
        -- Never retry that activation via the original message handler.
        if not nativeRelease and (entered or debt[physical]) then
          if debt[physical]~=false then debt[physical]=true end
          return 0
        end
      end
      if nativeRelease then debt[physical]=nil
      elseif ok and consumed then
        if debt[physical]~=false then debt[physical]=kind=='down' and forwarded or true end
        if forwarded then
          local translated,flags=Mouse.forward(message,wparam,button,forwarded,kind,double)
          return nextProc(priority,hwnd,translated,flags,lparam)
        end
        return 0
      elseif not button and kind=='down' then
        -- A native down owns its release even if a repeat or modal consumes input.
        debt[physical]=false
      end
    end
    if message==0x200 and debt then
      wparam=pointerFlags(wparam,debt)
    end
    return nextProc(priority,hwnd,message,wparam,lparam)
  end, remapped
end

return M
