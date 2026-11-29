-- Optional Recorder input state and transition notifications.
local M={}
function M.connect(modules,extensions)
  local active=false
  for _,extension in ipairs(extensions) do
    if extension.name=='recorder' then active=true end
  end
  local recorder=active and modules.recorder
  local adapter={read=function() return 0 end}
  if not recorder or recorder.inputStateVersion~=1 then return adapter end
  local function inactive(state)
    return type(state)=='table' and (state.status=='disabled' or state.status=='waiting'
      or state.status=='initializing')
  end
  local readState
  if type(recorder.getInputState)=='function' then
    readState=function() return recorder:getInputState() end
    function adapter.read()
      local state=readState()
      if inactive(state) then return 0 end
      local generation=type(state)=='table' and state.generation
      if type(generation)=='number' and generation>=0 and generation<=9007199254740991
          and generation==math.floor(generation) then
        if state.blocked==true and type(state.replayViewReady)=='boolean' then
          if state.replayViewReady then return generation,'replay',state.status=='playing' end
          if state.mode=='play' then return generation,'blocked',false end
          return generation,'blocked'
        end
        return generation
      end
      return 0
    end
  end
  if type(recorder.observeInputTransitions)=='function' then
    function adapter.observe(callback)
      return recorder:observeInputTransitions(function()
        if not readState or not inactive(readState()) then callback() end
      end)
    end
  end
  return adapter
end
return M
