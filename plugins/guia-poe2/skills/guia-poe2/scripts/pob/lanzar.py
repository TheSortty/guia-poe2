"""Arranca el MCP: carga el lua51.dll oficial de Path of Building y corre server.lua."""
import ctypes, os, sys

aqui = os.path.dirname(os.path.abspath(__file__))
# server.lua llama a "python" para la cuenta, el trade y el crafteo: que sea este mismo
os.environ["PATH"] = os.pathsep.join([os.path.dirname(sys.executable), aqui, os.environ.get("PATH", "")])
os.add_dll_directory(aqui)

lua = ctypes.CDLL(os.path.join(aqui, "lua51.dll"))
lua.luaL_newstate.restype = ctypes.c_void_p
L = ctypes.c_void_p(lua.luaL_newstate())
lua.luaL_openlibs(L)
servidor = os.path.join(aqui, "server.lua").replace("\\", "/")
codigo = f"arg={{[0]=[==[{servidor}]==]}} dofile(arg[0])".encode("mbcs")
if lua.luaL_loadstring(L, codigo) or lua.lua_pcall(L, 0, 0, 0):
    lua.lua_tolstring.restype = ctypes.c_char_p
    sys.exit(lua.lua_tolstring(L, -1, None).decode("mbcs", "replace"))
