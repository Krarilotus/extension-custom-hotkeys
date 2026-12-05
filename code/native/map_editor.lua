-- The work of the game's map editor chords (code/map_editor.lua), with each
-- WM_SYSKEYDOWN case's own guard. Operands come from that case.
local A=require('code/addresses')
local ffi=require('ffi')
local M={}
local function i(address) return tonumber(ffi.cast('int32_t *',address)[0]) end
local function write(address,value) ffi.cast('int32_t *',address)[0]=value end
function M.new(scene)
  local setDisplay=ffi.cast('void (__cdecl *)(int,int)',A.setDisplayElement)
  local eraseAnimals=A.eraseLandAnimals and ffi.cast('void (__thiscall *)(void *)',A.eraseLandAnimals)
  local actions={
    ['editor.time-halt']=function(s)
      if s.mode~=1 then return false end
      local halted=i(A.editorHalt)==0 and 1 or 0
      write(A.editorHalt,halted);write(A.halted,halted)
      return true
    end,
    ['editor.connections']=function(s)
      if s.screen~=12 and not (s.screen==14 and s.mode==1) then return false end
      local view=i(A.connectionView)+1
      if view>2 then view=0 end
      write(A.connectionView,view);setDisplay(2,view)
      return true
    end,
    ['editor.erase-animals']=function(s)
      if s.screen~=17 and s.screen~=12 and not (s.screen==14 and s.mode==1) then return false end
      eraseAnimals(ffi.cast('void *',A.units))
      return true
    end,
    -- Clears the lord's ID and serial, marks the matching unit for removal and
    -- resets the lord-killer field, as the native case does.
    ['editor.respawn-lord']=function(s)
      if s.mode~=1 then return false end
      local player=i(A.localPlayer)*0x39f4
      local lord=i(A.playerLord+player)
      if lord~=0 then
        local unit=lord*0x490
        local same=i(A.playerLordSerial+player)==i(A.unitSerial+unit)
        write(A.playerLord+player,0);write(A.playerLordSerial+player,0)
        if same then ffi.cast('int16_t *',A.unitState+unit)[0]=3 end
      end
      write(A.playerLordKiller+player,0)
      return true
    end,
    ['editor.map-settings']=function(s)
      if s.screen~=17 or (s.modal~=31 and s.modal~=-1) then return false end
      game.UI.activateModalMenu(game.UI.MenuModalComposition1,s.modal==31 and -1 or 31,false)
      return true
    end,
    ['editor.initial-levels']=function(s)
      if s.screen~=1002 then return false end
      local levels=ffi.cast('uint16_t *',A.initialLevels)
      local value=levels[0]
      levels[0]=value%2==1 and value-1 or value+1
      return true
    end,
  }
  return function(id) return actions[id](scene:snapshot()) end
end
return M
