-- Built-in actions. Each one is implemented by a native action owner.
local parents,all={},{}
for _,screen in ipairs(require('code/menu_screens')) do
  local owner='menu.'..screen[2];parents[#parents+1]=owner;all[#all+1]=owner
end
all[#all+1]='game.build';all[#all+1]='game.status'
local world={'game.build','game.status'}
local worldCameraStates={'live-sp','live-mp','replay'}
local cameraContexts={'game.build','game.status','editor.map'}
local panContexts={'game.build','game.build.slide','game.switch','game.status','editor.map'}
local cameraStates={'editor',(table.unpack or unpack)(require('code/context').worldViewStates)}
parents[#parents+1]='menu.options';parents[#parents+1]='menu.load'
local navigation={'game.build','game.status','game.options','game.load'}
for _,owner in ipairs(parents) do navigation[#navigation+1]=owner end
local entries={{id='view.lower-buildings',contexts=world,states=worldCameraStates,command=false,
  behavior='hold-local',default={scan=47,extended=false,mods=0}},
  {id='game.quickload',contexts=world,states={'live-sp'},command=false,
  default={scan=38,extended=false,mods=1}},
  {id='game.quicksave',contexts=world,states={'live-sp'},command=false,
  default={scan=31,extended=false,mods=1}},
  {id='view.toggle-interface',contexts={'game.build','editor.map'},states=cameraStates,command=false,
  default={scan=15,extended=false,mods=1}},
  {id='hotkeys.open',contexts=all,
  states={'menu','live-sp','live-mp','replay'},command=false,default={scan=88,extended=false,mods=0}},
  {id='menu.next',contexts=navigation,states={'menu','live-sp','live-mp','replay'},command=false,
    default={scan=15,extended=false,mods=0}},
  {id='menu.previous',contexts=navigation,states={'menu','live-sp','live-mp','replay'},command=false,
    default={scan=15,extended=false,mods=2}},
  {id='menu.activate',contexts=parents,states={'menu'},command=false,
    default={scan=28,extended=false,mods=0}},
  {id='game.menu.activate',contexts={'game.build','game.status','game.options','game.load'},
    states={'live-sp','live-mp','replay'},command=true,replayOptions=true,
    default={scan=28,extended=false,mods=0}}}
for _,adjust in ipairs({{'decrease',75},{'increase',77}}) do
  entries[#entries+1]={id='menu.'..adjust[1],contexts={'menu.options','game.options'},
    states={'menu','live-sp','live-mp','replay'},command=false,replayOptions=true,
    default={scan=adjust[2],extended=true,mods=0}}
end
for _,id in ipairs({'primary','secondary','select','order','select-add','order-queued'}) do
  entries[#entries+1]={id='pointer.'..id,contexts=world,states={'live-sp','live-mp'},
    command=true,default=(id=='primary' or id=='secondary')
      and {button=id=='primary' and 'left' or 'right',mods=0} or false}
end
for group=0,9 do
  entries[#entries+1]={id='unit.group.assign.'..group,contexts=world,states={'live-sp','live-mp'},
    command=false,default={scan=group==0 and 11 or group+1,extended=false,mods=1}}
  entries[#entries+1]={id='unit.group.recall.'..group,contexts=world,states={'live-sp','live-mp'},
    command=true,default={scan=group==0 and 11 or group+1,extended=false,mods=0}}
  entries[#entries+1]={id='camera.group.'..group,contexts=world,states=worldCameraStates,
    command=false,default={scan=group==0 and 11 or group+1,extended=false,mods=4}}
end
for slot=0,9 do
  for _,verb in ipairs({'assign','recall'}) do
    entries[#entries+1]={id='camera.bookmark.'..verb..'.'..slot,contexts=world,
      states=worldCameraStates,command=false,
      default={scan=slot==0 and 11 or slot+1,extended=false,mods=verb=='assign' and 6 or 5}}
  end
end
for _,direction in ipairs({'next','previous'}) do
  entries[#entries+1]={id='unit.group.'..direction,contexts=world,states={'live-sp','live-mp'},
    command=true,default=false}
end
for _,dialog in ipairs({{'save',59,{'live-sp','live-mp'}},{'load',60,{'live-sp'}}}) do
  entries[#entries+1]={id='game.'..dialog[1]..'.open',contexts=world,states=dialog[3],
    command=false,default={scan=dialog[2],extended=false,mods=2}}
end
for _,view in ipairs({{'rotate-left',45},{'rotate-right',46},{'toggle-zoom',44}}) do
  entries[#entries+1]={id='view.'..view[1],contexts=cameraContexts,states=cameraStates,
    command=false,default={scan=view[2],extended=false,mods=0}}
end
for _,id in ipairs({'target.up','target.down','target.left','target.right',
    'target.fine.up','target.fine.down','target.fine.left','target.fine.right','target.center',
    'target.confirm','target.cancel'}) do
  local click=id=='target.confirm' or id=='target.cancel'
  entries[#entries+1]={id=id,contexts=world,states=click and {'live-sp','live-mp'} or worldCameraStates,
    command=id=='target.confirm',default=false}
end
for _,pan in ipairs({{'up',17},{'left',30},{'down',31},{'right',32}}) do
  entries[#entries+1]={id='camera.pan.'..pan[1],contexts=panContexts,states=cameraStates,
    command=false,behavior='hold-local',default={scan=pan[2],extended=false,mods=0}}
end
for _,action in ipairs({{'camera.cycle.signposts',31,4},
    {'camera.focus.lord',38,0},{'camera.cycle.lords',38,2},
    {'unit.stance.stand-ground',16,0},{'unit.stance.defensive',17,4},
    {'unit.stance.aggressive',18,0}}) do
  local stance=action[1]:sub(1,12)=='unit.stance.'
  entries[#entries+1]={id=action[1],contexts=world,panels=stance and {'61','62'} or nil,
    states=stance and {'live-sp','live-mp'} or worldCameraStates,command=stance,
    default={scan=action[2],extended=false,mods=action[3]}}
end
for _,building in ipairs(require('code/building_actions')) do
  for _,verb in ipairs(building.bookmark and {'menu.focus.','menu.open.','camera.return.'} or {'menu.open.'}) do
    local mods=verb=='menu.focus.' and (building.focusMods or 0) or (verb=='menu.open.' and 1 or 2)
    entries[#entries+1]={id=verb..building.name,contexts=world,states=worldCameraStates,command=false,
      default=building.scan and {scan=building.scan,extended=false,mods=mods} or false}
  end
end
for _,control in ipairs(require('code/controls')) do
  entries[#entries+1]={id=control.id,contexts={'game.build','game.build.slide'},panels=control.panels,
    states=control.replay and worldCameraStates or {'live-sp','live-mp'},command=not control.replay,default=false}
end
for slot=1,12 do
  entries[#entries+1]={id='grid.slot.'..slot,contexts={'game.build','game.build.slide','game.status'},states={'live-sp','live-mp'},
    command=true,default=false}
end
local A=require('code/addresses')
-- The game's taunts: F1-F10 send 1-10, Ctrl+F1-F10 send 11-20.
if A.sendTaunt then
  for taunt=1,20 do
    entries[#entries+1]={id='game.taunt.'..taunt,contexts=world,states={'live-sp','live-mp'},command=true,
      default={scan=58+(taunt-1)%10+1,extended=false,mods=taunt>10 and 1 or 0}}
  end
end
for _,chord in ipairs(require('code/map_editor')) do
  if not chord.binding or A[chord.binding] then
    entries[#entries+1]={id=chord.id,contexts=chord.contexts,states={'editor'},command=false,
      default={scan=chord.scans[1],extended=false,mods=4}}
  end
end
return entries
