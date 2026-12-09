-- The game's dedicated map editor chords, Alt (or Shift+Alt) plus a key in its
-- WM_SYSKEYDOWN handler. `binding` names the address that address_bindings.editor
-- reads from that chord's own case; without it the chord stays with the game.
local everywhere={'editor.map','editor.properties','editor.settings','editor.scenario'}
return {
  {id='editor.time-halt',scans={35},contexts=everywhere,binding='editorHalt'},
  {id='editor.connections',scans={32},contexts={'editor.map'},binding='connectionView'},
  {id='editor.erase-animals',scans={18},contexts={'editor.map','editor.properties'},binding='eraseLandAnimals'},
  {id='editor.respawn-lord',scans={47},contexts=everywhere,binding='playerLordKiller'},
  {id='editor.map-settings',scans={51},contexts={'editor.properties','editor.settings'}},
  -- Grave and apostrophe reach the same native case.
  {id='editor.initial-levels',scans={41,40},contexts={'editor.scenario'},binding='initialLevels'},
}
