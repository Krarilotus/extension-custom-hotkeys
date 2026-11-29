local Binding = require('code/binding')
local Context = require('code/context')
local Catalog = require('code/catalog')
local empty = {}
local M = {}
M.__index = M

local replayRotationKeys = {[0x58]='view.rotate-left',[0x43]='view.rotate-right'}
local replayRotationArrows = {[0x25]='view.rotate-left',[0x27]='view.rotate-right'}
local stanceKeys = {[0x51]=true,[0x57]=true,[0x45]=true}

-- Native adapter owns eligibility resolution, validated action submission and
-- cancellation of local holds. It must not generate messages through GetMainProc.
function M.new(catalog, bindings, adapter)
  assert(type(adapter.resolve) == 'function' and type(adapter.dispatch) == 'function'
    and type(adapter.recover) == 'function' and type(adapter.canRecover) == 'function'
    and type(adapter.cancelLocalHold) == 'function', 'adapter.required')
  local self = setmetatable({catalog=catalog, adapter=adapter, held={}, charBlocked={}, blocked=false, localHolds=0}, M)
  assert(self:apply(bindings))
  return self
end

function M:block(where,problem)
  if self.blocked then return end
  self.blocked=true
  if self.adapter.report then pcall(self.adapter.report,where,problem) end
end

function M:cancelGestures()
  self.pointerHolds=0
  self.wheelPending=nil
  self.wheelGesture=nil
  -- Native cancellation may inspect another key's ownership. Revoke every
  -- gesture first so table traversal order cannot preserve an old native hold.
  for _, held in pairs(self.held) do held.blocked = true end
  for _,held in pairs(self.held) do
    if held.forwarded then
      held.forwarded=nil
      if self.adapter.cancelPointerHold then self.adapter.cancelPointerHold() end
    end
  end
  if self.adapter.cancelPending then self.adapter.cancelPending() end
  for _, held in pairs(self.held) do self:cancelHold(held) end
end

-- While the exclusive workflow a wheel gesture started is active, its further
-- notches are router input, like a consumed button release, and not native
-- pointer takeover. Once the workflow ends, wheel input is native again.
function M:ownsWheel(wheel,mods)
  if wheel == nil or self.wheelGesture == nil
      or self.wheelGesture ~= Binding.key({wheel=wheel,mods=mods}) then return false end
  local ok,active = pcall(self.adapter.exclusive or function() return false end)
  return ok and active == true
end

function M:barrier()
  self:cancelGestures()
  self:cancelCapture()
  self.context = nil
end

function M:cancelCapture()
  local callback = self.capture
  self.capture = nil
  if callback then
    local ok,err = pcall(callback, nil, 'capture.cancel')
    if not ok then self:block('capture cancel',err) end
  end
end

function M:cancelHold(held)
  if not held.localHold then return end
  local action = held.localHold
  held.localHold = nil
  self.localHolds=self.localHolds-1
  -- Cancellation only releases local input ownership, including when the old
  -- screen is already gone. It must never submit a simulation command.
  local wasDispatching = self.dispatching
  self.dispatching = true
  local ok,err = pcall(self.adapter.cancelLocalHold, action)
  self.dispatching = wasDispatching
  if not ok then self:block('hold release',err) end
end

function M:apply(bindings,options)
  local normalized, err, detail = Catalog.validate(self.catalog, bindings)
  if not normalized then return nil, err, detail end
  self:barrier()
  self.bindings, self.index, self.nativeMasks, self.nativeDispatch = normalized, {}, {}, {}
  for id, binding in pairs(normalized) do
    if binding then
      local action=self.catalog.actions[id]
      local key = Binding.key(binding)
      self.index[key] = self.index[key] or {}
      for owner in pairs(action.contexts) do
        local states=self.index[key][owner] or {}
        self.index[key][owner]=states
        for state in pairs(action.states) do
          -- Compile each key's disjoint native panels on Apply. Input retains
          -- constant-time lookup and never enumerates inactive menus.
          local scope=states[state] or {panels={},modals={}}
          states[state]=scope
          if action.panels or action.modals then
            local slots=action.panels and scope.panels or scope.modals
            for value in pairs(action.panels or action.modals) do
              assert(not slots[value],'binding.conflict')
              slots[value]=action
            end
          else
            assert(not scope.any,'binding.conflict')
            scope.any=action
          end
        end
      end
    end
  end
  local nativeAssignments={}
  if options and options.nativeAliases==true then
    for _,original in ipairs(self.catalog.originals) do
      if Binding.same(normalized[original.action] or nil,original.binding) then
        nativeAssignments[original.action]=true
      end
    end
  end
  for _,original in ipairs(self.catalog.originals) do
    if original.forward and Binding.same(normalized[original.action] or nil,original.binding) then
      self.nativeDispatch[Binding.key(original.binding)]=original.action
    end
    if not original.retain and not nativeAssignments[original.action]
        and not Binding.same(normalized[original.action] or nil,original.binding) then
      local key=Binding.key(original.binding)
      self.nativeMasks[key]=self.nativeMasks[key] or {}
      table.insert(self.nativeMasks[key],self.catalog.actions[original.action])
    end
  end
  return true
end

function M:startCapture(callback)
  self:barrier()
  self.capture = callback
end

function M:readContext()
  local ok, facts = pcall(self.adapter.resolve)
  return ok and Context.resolve(facts) or nil
end

function M:refresh()
  local current = self:readContext()
  if not current or current.owner ~= 'hotkeys.capture' then self:cancelCapture() end
  if not Context.same(self.context, current) then
    -- A change cancels gestures, but preserves down/up forwarding ownership.
    self:cancelGestures()
    self.context = current
  end
  return current
end

local function dispatch(self,id,context,nativeBinding,event)
  self.dispatching=true
  local ok,result=pcall(self.adapter.dispatch,id,context,nativeBinding,event)
  self.dispatching=false
  if not ok then self:block(id,result);self:barrier() end
  return ok,result
end

local function replayFallback(self,context,event,physical)
  if not context or context.state~='replay' or context.modal~=''
      or event.kind~='down' or event.button or event.wheel or type(event.value)~='number'
      or event.win==true or Binding.system(event) then return false end
  local key,mods=event.value,event.mods
  local rotation=replayRotationKeys[key]
    or (type(mods)=='number' and mods%2==1 and replayRotationArrows[key])
  -- Top-row and keypad digits select or assign groups. Ctrl+Alt uses camera bookmarks.
  local group=(key>=0x30 and key<=0x39 or key>=0x60 and key<=0x69) and mods~=5 and mods~=7
  local panel=stanceKeys[key] and context.screen=='14' and Context.panel(context)
  -- F4 through F10 submit taunts in skirmish mode. Recorder owns F3.
  local taunt=context.mode==3 and key>=0x73 and key<=0x79
  if not rotation and not group and panel~='61' and panel~='62' and not taunt then return false end
  local held=self.held[physical]
  if held then held.consumed=true end
  if rotation and event.repeated==false and not self.blocked and not event.altgr then
    local now=self:readContext()
    if Context.same(context,now) and Context.allows(self.catalog.actions[rotation],now) then
      dispatch(self,rotation,now,false,event)
    end
  end
  return true
end

local function route(self,event,physical,context)
  local held = self.held[physical]
  if event.kind == 'up' then
    if held and held.forwarded then self.pointerHolds=self.pointerHolds-1 end
    if held then self:cancelHold(held) end
    if held then self.charBlocked[physical] = held.consumed or held.blocked end
    self.held[physical] = nil
    return held ~= nil and held.consumed == true,held and not held.blocked and held.forwarded or nil
  end
  if event.kind == 'char' then
    return (held ~= nil and (held.consumed or held.blocked)) or self.charBlocked[physical] == true
  end
  if event.kind ~= 'down' then return false end
  -- Windows may deliver the release to another focused window. Only a fresh
  -- native down (previous-state bit clear) may retire a quarantined gesture.
  -- Repeated downs still belong to the old gesture across every barrier.
  if held and held.blocked and event.repeated == false then
    self:cancelHold(held)
    self.held[physical] = nil
    held = nil
  end
  if held then
    if held.system then return false end
    return held.consumed or held.blocked
  end
  held = {consumed=false, blocked=false}
  if not event.wheel then
    self.held[physical] = held
    self.charBlocked[physical] = nil
    self.wheelGesture = nil
  end
  -- Unknown held keys on focus regain must never become a new activation.
  if event.repeated ~= false then held.blocked = true; return false end
  if event.win ~= false or event.altgr ~= false or event.composing ~= false then
    if event.wheel then self.wheelPending=nil end
    return false
  end
  if type(event.mods) ~= 'number' or event.mods ~= math.floor(event.mods)
      or event.mods < 0 or event.mods > 7 then return false end
  if Binding.system(event) then
    held.system = true
    if self.capture then self.capture(nil, 'binding.reserved') end
    return false
  end
  if not context then
    -- A workflow started by this wheel gesture owns input until it ends.
    -- Its further notches must not reach the dialog it opened.
    return event.wheel ~= nil and self:ownsWheel(event.wheel,event.mods)
  end
  if self.capture and Binding.recovery(event) then
    held.consumed=true
    self:barrier()
    return true
  end
  if self.capture then
    if context.owner ~= 'hotkeys.capture' then self:cancelCapture(); return false end
    -- A modifier starts a chord; wait for its main key without flashing an
    -- invalid-binding error or allowing the modifier to activate a native menu.
    if Binding.modifier(event.scan) then held.consumed=true;return true end
    local candidate=event.wheel and {wheel=event.wheel,mods=event.mods}
      or event.button and {button=event.button,mods=event.mods}
      or {scan=event.scan,extended=event.extended,mods=event.mods}
    local binding, err = Binding.validate(candidate)
    held.consumed = true
    local callback = self.capture
    if event.scan == 1 and event.mods == 0 then
      self:barrier()
    elseif binding then
      self.capture = nil
      self:barrier(); callback(binding)
    else callback(nil, err) end
    return true
  end
  if Binding.recovery(event) then
    local now = self:readContext()
    if not Context.same(context, now) or self.adapter.canRecover(now) ~= true then
      self:barrier(); return false
    end
    held.consumed = true
    self.dispatching = true
    local ok,err = pcall(self.adapter.recover, now)
    self.dispatching = false
    self:barrier()
    if not ok then self:block('recovery',err) end
    return true
  end
  if self.blocked then return false end
  local owners = self.index[Binding.key(event)]
  local states = owners and owners[context.owner]
  local scope = states and states[context.state]
  local chosen = scope and (scope.modals[context.modal] or scope.panels[Context.panel(context)])
  if not Context.allows(chosen,context) then chosen=scope and scope.any end
  if not Context.allows(chosen,context) then chosen=nil end
  if not chosen then
    if event.wheel then self.wheelPending=nil end
    for _, action in ipairs(self.nativeMasks[Binding.key(event)] or empty) do
      if Context.allows(action, context) then
        if not Context.same(context, self:readContext()) then self:barrier(); return false end
        held.consumed = true
        return true
      end
    end
    return false
  end
  local now = self:readContext()
  if not Context.same(context, now) or not Context.allows(chosen, now) then
    self:barrier(); held.blocked = true; return false
  end
  -- Consume even a rejected native action: forwarding its original key would
  -- invoke a second, unrelated native shortcut. Never retry an uncertain call.
  held.consumed = true
  if chosen.behavior == 'hold-local' then
    held.localHold=chosen.id
    self.localHolds=self.localHolds+1
  end
  local key=Binding.key(event)
  local steps,wheelBatch=1,nil
  if event.wheel then
    local pending=self.wheelPending
    local units=math.abs(event.delta)+(pending and pending.key==key and pending.units or 0)
    steps=math.floor(units/120)
    wheelBatch={key=key,units=units%120}
    self.wheelPending=wheelBatch
    event.delta=event.delta>0 and 120 or -120
  end
  local nativeBinding=self.nativeDispatch[key]==chosen.id
  local ok,result
  for step=1,steps do
    -- The action's own barrier already ended the burst; a second barrier
    -- would cancel the workflow it has just started.
    if step>1 and self.wheelPending~=wheelBatch then break end
    if step>1 and not Context.same(now,self:readContext()) then
      self:barrier()
      break
    end
    ok,result = dispatch(self,chosen.id,now,nativeBinding,event)
    if not ok then break end
  end
  if ok and result=='pass' and chosen.extension then
    held.consumed=false
    if event.wheel then self.wheelPending=nil end
    return false
  end
  -- Set after dispatch: an action's own barrier must not end its gesture.
  if event.wheel and ok then self.wheelGesture=key end
  if ok and result=='native' and nativeBinding then held.consumed=false;return false end
  if ok and result=='pointer-native' and event.button and chosen.id:sub(1,8)=='pointer.' then
    held.consumed=false;return false
  end
  if ok and event.button and (result=='left' or result=='right') then
    self.pointerHolds=self.pointerHolds+1
    held.forwarded=result;return true,result
  end
  return true
end

function M:handle(event)
  if self.dispatching then
    return event.kind == 'down' or event.kind == 'up' or event.kind == 'char'
  end
  if event.kind == 'barrier' then self:barrier(); return false end
  if (event.wheel and (not Binding.wheels[event.wheel] or type(event.delta)~='number' or event.delta==0))
      or (event.button and not Binding.buttons[event.button]) or (not event.button and not event.wheel and
      (type(event.scan) ~= 'number' or event.scan < 1 or event.scan > 127
      or event.scan ~= math.floor(event.scan) or type(event.extended) ~= 'boolean'
  )) then
    self:barrier()
    return replayFallback(self,self:readContext(),event)
  end
  local physical = Binding.physical(event.scan,event.extended,event.button,event.wheel)
  local context = self:refresh()
  local consumed,forwarded=route(self,event,physical,context)
  if not consumed and replayFallback(self,context,event,physical) then return true end
  return consumed,forwarded
end

return M
