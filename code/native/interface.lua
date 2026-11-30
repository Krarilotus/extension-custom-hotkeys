local M = {}

-- Host UCP Lua state only. Resolve the documented owner exports through UCP's
-- library service; do not load another DLL through the Windows loader or call
-- luaopen again. The returned handle must remain pinned by the module owner.
function M.open(core)
  local library, err=core.openLibraryHandle('ucp/modules/winProcHandler/winProcHandler.dll')
  assert(library,err or 'chain.library-unavailable')
  local interface={RegisterProc=library:getProcAddress('_RegisterProc@8'),
    CallNextProc=library:getProcAddress('_CallNextProc@20')}
  for _,address in pairs(interface) do
    assert(type(address)=='number' and address>0 and address<4294967296
      and address==math.floor(address), 'chain.export-unavailable')
  end
  assert(interface.RegisterProc and interface.CallNextProc, 'chain.export-unavailable')
  return interface,library
end

-- WM_MOUSEMOVE to `window` skips the Lua callback while the byte at `flag` is 0:
-- the stub stores lparam at seen+4, sets the byte at seen and tail-calls
-- CallNextProc with the original stdcall arguments. Other messages enter `callback`.
function M.moveFilter(core,interface,callback,window,flag,seen)
  local itob=utils.itob
  local function jump(target)
    return function(address) return itob(core.getRelativeAddress(address,target,-4)) end
  end
  local code={
    0x81,0x7C,0x24,0x0C,0x00,0x02,0x00,0x00, -- cmp dword [esp+0C],WM_MOUSEMOVE
    0x75,0x28,                               -- jne lua
    0x80,0x3D,itob(flag),0x00,               -- cmp byte [flag],0
    0x75,0x1F,                               -- jne lua
    0x81,0x7C,0x24,0x08,itob(window),        -- cmp dword [esp+08],window
    0x75,0x15,                               -- jne lua
    0x8B,0x44,0x24,0x14,                     -- mov eax,[esp+14]
    0xA3,itob(seen+4),                       -- mov [seen+4],eax
    0xC6,0x05,itob(seen),0x01,               -- mov byte [seen],1
    0xE9,jump(interface.CallNextProc),       -- jmp CallNextProc
    0xE9,jump(callback),                     -- lua: jmp callback
  }
  local stub=core.allocateCode(core.calculateCodeSize(code))
  core.writeCode(stub,code)
  return stub
end

return M
