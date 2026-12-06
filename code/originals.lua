-- Audited reference keyboard branches. Remaining native shortcuts must be
-- inventoried before distributing the complete catalog/profile schema.
local entries={}
local function add(action,scan,mods,extended,retain)
  entries[#entries+1]={action=action,binding={scan=scan,extended=extended or false,mods=mods},retain=retain}
end
for group=0,9 do
  local scan=group==0 and 11 or group+1
  for _,mods in ipairs({1,3}) do add('unit.group.assign.'..group,scan,mods) end
  -- Plain numbers select/focus groups or operate the active building panel.
  -- Preserve that context-dependent native path until its replacement is ready.
  for _,mods in ipairs({0,2}) do
    entries[#entries+1]={action='unit.group.recall.'..group,forward=true,
      binding={scan=scan,extended=false,mods=mods}}
  end
end
-- Enter without a selected control stays the game's chat key.
entries[#entries+1]={action='game.menu.activate',forward=true,retain=true,
  binding={scan=28,extended=false,mods=0}}
for _,dialog in ipairs({{'save',59},{'load',60}}) do
  for _,mods in ipairs({2,3}) do add('game.'..dialog[1]..'.open',dialog[2],mods) end
end
for _,building in ipairs(require('code/building_actions')) do
  if building.scan then
    add('menu.focus.'..building.name,building.scan,0)
    add('menu.open.'..building.name,building.scan,1)
    add('camera.return.'..building.name,building.scan,2)
    add('camera.return.'..building.name,building.scan,3)
  end
end
for mods=0,3 do
  add(mods>=2 and 'camera.cycle.lords' or 'camera.focus.lord',38,mods)
  add('view.toggle-interface',15,mods)
  add('camera.cycle.signposts',31,mods)
  add('unit.stance.stand-ground',16,mods)
  add('unit.stance.defensive',17,mods)
  add('unit.stance.aggressive',18,mods)
  add('view.rotate-left',45,mods)
  add('view.rotate-right',46,mods)
  add('view.toggle-zoom',44,mods)
  add('view.lower-buildings',47,mods,false,true)
  for direction,scan in pairs({up=72,down=80,left=75,right=77}) do
    -- Arrow input remains a familiar native alternative unless assigned to
    -- another action. A collision still requires an assigned pan replacement.
    if mods==0 or mods==2 then add('camera.pan.'..direction,scan,mods,true,true)
    elseif direction=='down' then
      add('view.lower-buildings',scan,mods,true,true)
    else
      local action=direction=='up' and 'view.toggle-zoom' or 'view.rotate-'..direction
      add(action,scan,mods,true,true)
    end
  end
end
-- Windows sends Alt and Shift+Alt chords as WM_SYSKEYDOWN; Ctrl+Alt is WM_KEYDOWN.
local A=require('code/addresses')
-- Taunts on their own keys stay with the game's key handler.
if A.sendTaunt then
  for taunt=1,20 do
    entries[#entries+1]={action='game.taunt.'..taunt,forward=true,
      binding={scan=58+(taunt-1)%10+1,extended=false,mods=taunt>10 and 1 or 0}}
  end
end
for _,chord in ipairs(require('code/map_editor')) do
  if not chord.binding or A[chord.binding] then
    for _,scan in ipairs(chord.scans) do
      for _,mods in ipairs({4,6}) do add(chord.id,scan,mods) end
    end
  end
end
return entries
