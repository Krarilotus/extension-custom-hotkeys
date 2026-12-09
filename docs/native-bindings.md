# Native bindings and button activation

The 0.1.5 refactor removes the executable SHA256 allowlist and all absolute
runtime game addresses. `address_bindings.lua` resolves named functions and data
through UCP's cached `core.AOBScan` and `utils.AOBExtract` during preparation,
before enable-time hooks. The UI dependency supplies its existing mouse state,
hit-test function and button surface. The dedicated LuaJIT state receives one
copy of these bindings; input dispatch performs no scans or per-binding remote
lookups. Active menu lookup still uses the UI manager's live API.

Native structure fields retain their ABI offsets. The viewport rectangle offset
is extracted from the original setup function; menu arrays are extracted from
their constructor calls. No address is inferred from a whole-image relocation
delta, and no reference-address fallback is used when a signature is absent.
The obsolete filename, working-directory and whole-file hash checks are removed.

Building/category/Grid shortcuts queue the active enabled control's existing
cdecl callback and parameter. At the input frame, ownership and control identity
are checked again. The pending action is cleared before entering game code, so
callback re-entry cannot submit it twice. No placement ID is written and no
mouse gesture is generated for simple buttons. The original toolbar handler
retains tutorial, player and game-state validation; actual placement still uses
the normal native validated command path.

Focused sliders use their registered handler and native MenuItem slider state.
Event1 reads bounds/current value, event7 supplies the owner's increment, and
event2 submits one bounded change. The handler is queried again to reflect native
rejection or normalization. The field at +0x20 is thumb width, not step size;
using separate value buffers leaves the native thumb/label stale. This was traced
in MenuItem::handleMenuElementsCallbacks (reference0x4F45E1..0x4F48E8) and the
Gameplay Options handler, then reproduced in native PID30536. Research addresses
are evidence only; production uses the UI ABI and registered callback.

Explicit keyboard world targeting uses the native mouse-input adapter.
Traversal navigation can move the pointer to show focus;
direct building and Grid selection do not. Recorder input ownership notifications
and the shared winProcHandler chain remain in use. Legacy source is unchanged.

## Verification

The 0.1.7 editor follow-up uses the native display-element getter/setter for
world-hover element21. UI1.0.1's actual `ui/game.lua`, header and manager, and
Automarket's callers expose no display-element visibility API. The native
getter/setter bodies and Build-menu preparation calls were inspected: element21
uses enable values0/1, is local rendering state, and submits no game command.
UCP discovers both functions once; their full semantic patterns match uniquely
in both local fixtures. No render hook, copied display registry or polling is
added. Opening the editor remembers enabled visibility and hides only this
banner; closing/restoring ownership restores it only on the same screen and
Recorder input generation. A new world/view retains its own initialized state.
Native SHC PID7116 opened the editor with the banner hidden. Held-camera and
Save-name isolation checks are recorded in [the 0.1.7 evidence](features-0.1.7.md).
Native visibility restoration and the broader modal/focus matrix remain to be
verified; component checks cover same-screen restore and changed-world ownership.

The actual UCP AOBExtract utility resolved all 171 bindings against both local
Crusader 1.41 (`3bb0a8c1…`) and Extreme (`55648e6b…`) images. Each of the 155
scanned patterns had exactly one match in each mapped image; all reference
results equal the previously audited addresses. Three bindings reuse UI exports;
the remaining fields derive from their structure owners. Group stride, unit
capacity, tribe stride/capacity and selection-bitset length are extracted from
the original group-clear, tribe-clear and tribe-selection routines. Extreme uses
10,000 unit entries, 80,000 bytes per group, a 1,672-byte tribe stride and a
1,250-byte selection bitset; the corresponding Crusader values are 2,500,
20,000, 820 and 400. Both use 1,250 tribe slots. This is offline
resolution evidence, not complete native or multiplayer acceptance.

Component tests cover a relocated input hook, cursor-free activation exactly
once, callback re-entry, hidden/replaced controls, focus/text/modal changes,
physical mouse takeover and cancellation.

Native Crusader PID23876: F12 opened the Grid editor. A selected a keep without
moving the cursor (801,172); a normal click placed it. After placing a granary,
W changed category10 to20 and S selected woodcutter placement51; cursor(564,281)
and camera(2772,1864) were unchanged. Normal woodcutter placement reduced wood
45 to42. No mouse-button debt remained. Closed normally; desktop released.

First Extreme run PID27628: module initialization and F12 editor passed. F12
did not interrupt the native initial title field. Construction exposed a context
bug: modal130 is Extreme's nonblocking tactical-powers bar, not a modal dialog.
The shared background-layer predicate now recognizes that HUD only on world
screens; text fields and actual dialogs still retain input ownership.

Extreme retest PID33956, source `f4f56ec`: F12 opened the editor in gameplay.
With the tactical-powers HUD active, W changed category10 to20 and S selected
woodcutter placement51. Cursor(929,540), camera(224,2024) and all sampled mouse
button flags stayed unchanged. A normal click placed the woodcutter, reducing
wood100 to97. An earlier W during the AI message overlay (secondary modal19)
was rejected. The error log contained only its header. Both Recorder0.50.4 and
Automarket1.1.0 were loaded. Normal exit/PID absence verified; desktop released
15:10:11 CEST and configuration/profile baselines restored byte-for-byte.

The initial Crusader check used `0970e02`; the Extreme correction additionally
extracts layout sizes instead of assuming Crusader's smaller arrays. The exact
Extreme-tested ZIP is 94,158 bytes, SHA256
`5fabd7777d246aaf61ee99bc92a9b949e992a87723073fa23c6cef972258fe40`.
The corrected component suite passed 515 tests on Lua5.4/LuaJIT.
These checks do not establish full multiplayer, command-count, replay,
high-speed simulation or complete keyboard-only acceptance.

![Extreme gameplay editor](images/hotkeys-015-extreme-ingame.png)

## Reuse and remaining ownership boundaries

Inspected framework `02a7a6b`, UI1.0.1 `d3a807c` and winProcHandler1.0.0
`5f85672`. The tested installation uses UCP3.0.7-77c6a; its actual utilities
were used by offline verification. Separately owned branches were not edited.

| Capability | Existing implementation used / demonstrated boundary |
|---|---|
| Discovery/patches | Framework core.AOBScan/insertCode and utils.AOBExtract; data/cache.lua owns caching. No extension scanner or fixed-RVA fallback. |
| Windows input | winProcHandler RegisterProc/CallNextProc via core.openLibraryHandle; framework proxy limitation tracked in UCP3#147. |
| UI | ui/menu.lua, ui/modalmenu.lua, ui/game.lua, manager.lookupMenu; Automarket ui/automarket.lua demonstrates the same rendering and hit-test exports. |
| Button activation | UI MenuItem callback union/parameter; current enabled row invokes the original native handler. UI has no higher-level keyboard activation API. |
| Input frame/mouse | UI mouseState/isMouseInsideBox reused. UI1.0.1 has no before-input subscription or mouse-update/reset API. The single existing Hotkeys insertion uses UCP insertCode and preserves displaced instructions. A shared callback API remains an owner integration point. |
| Skin/text | Existing UI button/text/border exports. Table-cell rendering and text measurement are not exported; named native bindings supply those primitives. |
| Gameplay | UI has no save/load/camera/selection service; native handlers retain these responsibilities. No copied command executor. |
| Profiles | Framework normal-file io.open; two-slot recovery because it exposes no atomic replace. Separate userdata proposal: UCP3#142/#131. |
| Language | Framework data.version.getGameLanguage after native game initialization. |
| Replay | Optional Recorder observer/read contract in its separate owner PR; no copied loader, tick or restore implementation. Tester-mode input stays unrestricted. |

Final-diff review removed obsolete executable/identity adapters and production
reference-address literals. Simple building/category/Grid actions no longer use
positional click transport. Sliders use their native handler/state; traversal
focus and explicit world targeting use the native cursor adapter. Bindings resolve once before enable-time
patches and copy once into LuaJIT, with no input-frame scans or per-binding
remote lookups.

## Compatibility limits

Additional read-only verification used the official Firefly EFIGS and Polish
1.41 update executables already available in the workspace. The production
resolver and actual UCP AOBExtract resolved all 171 bindings; each of 155 patterns
matched exactly once in each mapped executable. Their code sections equal the
corresponding local Crusader/Extreme fixtures.

| Official fixture | Executable SHA256 |
|---|---|
| EFIGS Crusader | `0d3d0d0be90a41d0c07d02cb41e6edc3e399288d16039db5b666392660fbda34` |
| EFIGS Extreme | `70f083211e4260d877979e29bf5f5420aaa1c69fc5ee47057be458a84b5e6d0d` |
| Polish Crusader | `2aab6b3da99148b0796bd00a92b4b19db7548d1e2c50fa4372035f716fd33cab` |
| Polish Extreme | `e7e82625a39d3840bf44a84456967eeecafe7ec9d716afa67f1856ad59a9d460` |

Patch provenance and per-pattern results are retained in task evidence. No
installer was run and no other worker's installation was changed. Native
Hotkeys acceptance on these official executables remains outstanding.

Framework data/version.lua detects native version and Extreme markers; the module
declares SHC1.41 and SHCE1.41 rather than an exact file identity. The two local
PEs have bounded native evidence; the four official variants have offline binding
evidence. Other variants still need fixtures and native acceptance;
AOB matches alone do not prove compatibility.

Version 0.1.8 uses stock `core.AOBScan` and `utils.AOBExtract` for all
155 patterns, including derived menu/stride bindings. The existing UCP cache,
scanner and operand decoder retain ownership. All addresses are resolved before
publication and extension hook registration. UI exports remain owned by UI.

The proposed runtime uniqueness APIs were withdrawn from the module following
the user's scope correction. Neither UCP PR149 nor RPS PR16 is a dependency.
No custom framework files, private scanner, runtime duplicate scan, cache or
activation gate is shipped. The stock first-match semantics remain unchanged;
uniqueness is checked offline against the six available executable fixtures,
not claimed as a runtime guarantee on unknown images. Any new framework API
requires prior user agreement.

Correction to the earlier fixture audit: its non-overlapping regex missed a
second overlapping `playerLord` signature. In Crusader, starts 0x40FCE7 and
0x40FD18 captured different player fields; Extreme has the same instruction
sequence shifted by 0x10. The signature now includes the next short conditional
branch, distinguishing the intended lord field from the following reset block,
with relocatable operands still wildcarded. The read-only verifier now includes
overlapping matches. Historical 0.1.7 uniqueness claims are superseded by this
finding; previously recorded native gameplay observations remain separate.

[0.1.8 validation and native startup evidence](features-0.1.8.md).


## 0.1.9 panel scope reuse

Reuse: `Scene:resolve` already supplies native tab:subtab identity;
`MenuTraversal.active` and `MenuReader:read` already select active native controls;
`Navigation:activateMatching` / `beforeFrame` retain final button identity and
eligibility checks. `Catalog.validate`, `Context.overlap/allows` and `Router:apply`
now share tab restrictions rather than treating all screen14 controls as global.
Panel IDs are game enum data, not executable addresses or replacement hooks.
The read-only original menu inventory (SHC SHA3bb0a8c1) supplies control membership;
unit stance61/62 comes from the existing verified `WorldActions:dispatch` guard.
No owner API addition is needed. The existing runtime AOB APIs are unchanged.

## 0.3.4 map editor chords

Reuse: the WM_SYSKEYDOWN chords go through the existing winProcHandler chain,
`Router` original-key masking and `Scene:resolve`, which adds the owners
`editor.properties` (screen 17), `editor.settings` (its Map Settings modal 31)
and `editor.scenario` (screen 1002) beside `editor.map`, all in game mode 1.
Map Settings uses the UI owner's `game.UI.activateModalMenu` with
`MenuModalComposition1`, the same function and object as the native case.
Connection layers call the existing `setDisplayElement` binding.

`address_bindings.editor` reads each remaining case once during preparation and
compares its operands with bindings resolved above. A missing or different case
logs an ERROR naming the chord and leaves both its action and its original key
out of the catalog, so the game keeps the chord. Patterns are unique in the
original 1.41 executables (SHA-256 3bb0a8c1 / 55648e6b):

| Chord | Case (Crusader / Extreme) | Checked against | New binding (Crusader / Extreme) |
| --- | --- | --- | --- |
| Alt+H | 0x4B4849 / 0x4B49B9 | gameMode, halted | editorHalt 0x1FE7DE8 / 0x2A7B2E8 |
| Alt+D | 0x4B489D / 0x4B4A0D | screen, gameMode, setDisplayElement | connectionView 0x21AEC94 / 0x2C42194 |
| Alt+E | 0x4B490A / 0x4B4A7A | screen, gameMode, units | eraseLandAnimals 0x5302B0 / 0x5306D0 |
| Alt+V | 0x4B4A23 / 0x4B4B93 | gameMode, localPlayer, playerLord, unitSerial, unitState | playerLordSerial 0x115DFF4 / 0x11F0C34, playerLordKiller 0x115E008 / 0x11F0C48 |
| Alt+` / Alt+' | 0x4B4AC0 / 0x4B4C30 | screen | initialLevels 0x117D576 / 0x12101B6 |

These addresses are evidence only; runtime uses the scanned values.
