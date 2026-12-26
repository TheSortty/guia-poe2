-- Servidor MCP (stdio) para Path of Building PoE 2, sin interfaz.
-- Se ejecuta con LuaJIT:  luajit server.lua
-- Estructura esperada junto a este archivo:
--   pob/      -> carpeta "src" del repo PathOfBuilding-PoE2 (Launch.lua, Modules, Data, ...)
--   lua/      -> librerías Lua de runtime/lua del repo (dkjson, xml, base64, sha1)
--   (Windows) lua51.dll, lua-utf8.dll, z.dll junto a luajit.exe

local ffi = require("ffi")
local isWin = ffi.os == "Windows"

-- Carpeta de este script
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local sep = isWin and "\\" or "/"
local pobDir = os.getenv("POB_SRC") or (here .. sep .. "pob-test-combo")

package.path = here .. sep .. "lua" .. sep .. "?.lua;" .. here .. sep .. "lua" .. sep .. "?" .. sep .. "init.lua;" .. package.path
package.cpath = here .. sep .. "?.dll;" .. package.cpath

-- stdout es del protocolo: todo lo que imprima PoB va a stderr
local stdout, stderr = io.stdout, io.stderr
print = function(...)
	local t = {}
	for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
	stderr:write(table.concat(t, "\t"), "\n")
end

-- zlib por FFI (Inflate/Deflate que PoB usa para los códigos de build)
ffi.cdef[[
int uncompress(uint8_t *dest, unsigned long *destLen, const uint8_t *source, unsigned long sourceLen);
int compress2(uint8_t *dest, unsigned long *destLen, const uint8_t *source, unsigned long sourceLen, int level);
unsigned long compressBound(unsigned long sourceLen);
int SetCurrentDirectoryA(const char *path);
int chdir(const char *path);
]]
local zlib
for _, name in ipairs(isWin and { here .. sep .. "z.dll", "z", "zlib1" } or { "z", "libz.so.1" }) do
	local ok, lib = pcall(ffi.load, name)
	if ok then zlib = lib break end
end

local function inflate(data)
	if not zlib then return nil end
	local size = math.max(#data * 8, 65536)
	for _ = 1, 8 do
		local buf = ffi.new("uint8_t[?]", size)
		local len = ffi.new("unsigned long[1]", size)
		local rc = zlib.uncompress(buf, len, data, #data)
		if rc == 0 then return ffi.string(buf, len[0]) end
		if rc ~= -5 then return nil end -- -5 = buffer chico
		size = size * 4
	end
end

local function deflate(data)
	local size = zlib.compressBound(#data)
	local buf = ffi.new("uint8_t[?]", size)
	local len = ffi.new("unsigned long[1]", size)
	if zlib.compress2(buf, len, data, #data, 9) ~= 0 then return nil end
	return ffi.string(buf, len[0])
end

-- Arrancar PoB
if isWin then ffi.C.SetCurrentDirectoryA(pobDir) else ffi.C.chdir(pobDir) end
dofile("HeadlessWrapper.lua")
Inflate = inflate
Deflate = deflate
local dkjson = require("dkjson")
local b64 = require("base64")

--------------------------------------------------------------------------
-- Lógica de builds
--------------------------------------------------------------------------
local KEYS = {
	"Life", "EnergyShield", "Mana", "Spirit", "Evasion", "Armour", "Ward",
	"FireResist", "ColdResist", "LightningResist", "ChaosResist",
	"Str", "Dex", "Int",
	"TotalDPS", "CombinedDPS", "FullDPS", "AverageHit", "AverageDamage", "Speed",
	"CritChance", "CritMultiplier", "HitChance", "ImpaleDPS", "BleedDPS", "PoisonDPS", "IgniteDPS",
	"TotalEHP", "PhysicalMaximumHitTaken", "FireMaximumHitTaken", "ColdMaximumHitTaken",
	"LightningMaximumHitTaken", "ChaosMaximumHitTaken",
	"EffectiveMovementSpeedMod", "LifeRegenRecovery", "ManaRegenRecovery", "ManaUnreserved",
	"EvadeChance", "BlockChance",
}

local loaded = false
local lastLeague

local function round(v) return math.floor(v * 100 + 0.5) / 100 end

local function pick(out, all)
	local r = {}
	if all then
		for k, v in pairs(out) do if type(v) == "number" and v ~= 0 then r[k] = round(v) end end
	else
		for _, k in ipairs(KEYS) do
			local v = out[k]
			if type(v) == "number" and v ~= 0 then r[k] = round(v) end
		end
	end
	return r
end

local function decodeCode(code)
	if code:match("^%s*<") then return code end
	code = code:gsub("%s", "")
	local data = code:gsub("-", "+"):gsub("_", "/")
	data = data .. string.rep("=", (4 - #data % 4) % 4)
	local xml = inflate(b64.decode(data))
	if not xml or xml == "" then error("No pude decodificar el código de PoB") end
	return xml
end

local function requireBuild()
	if not loaded then error("Primero cargá un build con load_build") end
end

local function summary(all)
	local mainSkill
	pcall(function() mainSkill = build.calcsTab.mainEnv.player.mainSkill.activeEffect.grantedEffect.name end)
	local skills = {}
	for i, g in ipairs(build.skillsTab.socketGroupList) do
		local gems = {}
		for _, gem in ipairs(g.gemList) do
			table.insert(gems, (gem.nameSpec or "?") .. " " .. tostring(gem.level or "") .. (gem.enabled == false and " (off)" or ""))
		end
		table.insert(skills, { index = i, label = g.label, slot = g.slot, enabled = g.enabled, gems = gems })
	end
	local items = {}
	for name, slot in pairs(build.itemsTab.slots) do
		local id = slot.selItemId
		local it = id and id ~= 0 and build.itemsTab.items[id]
		if it then items[name] = it.name end
	end
	return {
		class = build.spec.curClassName,
		ascendancy = build.spec.curAscendClassName,
		level = build.characterLevel,
		mainSkill = mainSkill,
		mainSocketGroup = build.mainSocketGroup,
		stats = pick(build.calcsTab.mainOutput, all),
		skills = skills,
		items = items,
	}
end

local function recalc()
	build.buildFlag = true
	runCallback("OnFrame")
end

-- PoB no marca los cuchillos de Whirling Blades como proyectil y pierde esos bonos (corregido 2026-12-23)
local function fixData()
	local wb = data.skills.WhirlingBladesPlayer
	if wb then wb.statSets[1].baseFlags.projectile = true end
end

local function parseItem(text)
	local item = new("Item"):Item(text)
	if not item.base then error("No pude leer el ítem (¿base desconocida?). Pegá el texto completo copiado con Ctrl+C.") end
	item:BuildModList()
	return item
end

local function diffOutputs(base, new)
	local b, n = pick(base), pick(new)
	local diff = {}
	for _, k in ipairs(KEYS) do
		local bv, nv = b[k] or 0, n[k] or 0
		if math.abs(nv - bv) > 0.005 then diff[k] = { antes = bv, despues = nv, cambio = round(nv - bv) } end
	end
	return diff
end

local tools = {}
local toolList = {}
local function tool(name, description, props, required, fn)
	tools[name] = fn
	table.insert(toolList, { name = name, description = description,
		inputSchema = { type = "object", properties = setmetatable(props, { __jsontype = "object" }), required = (#required > 0) and required or nil } })
end

tool("load_build",
	"Carga un build de Path of Building (PoE 2) desde el código de Export (texto base64) o XML, y devuelve clase, nivel, skills, ítems y stats calculadas (vida, resistencias, DPS, EHP...). Queda cargado para las otras herramientas.",
	{ code = { type = "string", description = "Código de exportación de PoB o XML del build" } },
	{ "code" },
	function(a)
		fixData()
		loadBuildFromXML(decodeCode(a.code), "build")
		runCallback("OnFrame")
		loaded = true
		return summary(false)
	end)

tool("get_stats",
	"Devuelve las stats calculadas del build cargado. all=true devuelve todas las salidas numéricas de PoB.",
	{ all = { type = "boolean" } }, {},
	function(a) requireBuild(); return summary(a.all) end)

tool("compare_item",
	"Calcula qué cambia (DPS, vida, resistencias, EHP...) si se equipa un ítem, sin modificar el build. El ítem es el texto copiado con Ctrl+C del juego o del sitio de trade.",
	{ item = { type = "string", description = "Texto del ítem" },
	  slot = { type = "string", description = "Opcional: 'Weapon 1', 'Weapon 2', 'Helmet', 'Body Armour', 'Gloves', 'Boots', 'Amulet', 'Ring 1', 'Ring 2', 'Belt'..." } },
	{ "item" },
	function(a)
		requireBuild()
		local item = parseItem(a.item)
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		local slot = (a.slot and a.slot ~= "") and a.slot or item:GetPrimarySlot()
		local out = calcFunc({ repSlotName = slot, repItem = item })
		return { item = item.name, slot = slot, cambios = diffOutputs(base, out) }
	end)

tool("equip_item",
	"Equipa un ítem en el build cargado (queda equipado) y devuelve las stats nuevas y la diferencia.",
	{ item = { type = "string" }, slot = { type = "string" } },
	{ "item" },
	function(a)
		requireBuild()
		local before = copyTable(build.calcsTab.mainOutput, true)
		local item = parseItem(a.item)
		local slot = (a.slot and a.slot ~= "") and a.slot or item:GetPrimarySlot()
		build.itemsTab:AddItem(item, true)
		build.itemsTab.slots[slot]:SetSelItemId(item.id)
		build.itemsTab:PopulateSlots()
		build.itemsTab:AddUndoState()
		recalc()
		return { item = item.name, slot = slot, cambios = diffOutputs(before, build.calcsTab.mainOutput) }
	end)

tool("set_main_skill",
	"Elige qué grupo de skills es el principal para el cálculo de DPS (índice de la lista 'skills').",
	{ index = { type = "integer" }, name = { type = "string", description = "O el nombre de la gema activa (ej. 'Viper Strike')" } }, {},
	function(a)
		requireBuild()
		local idx = a.index
		if a.name then
			for i, g in ipairs(build.skillsTab.socketGroupList) do
				if g.gemList[1] and g.gemList[1].nameSpec == a.name then idx = i end
			end
			if not idx then error("No encontré el grupo de " .. a.name) end
		end
		build.mainSocketGroup = idx
		recalc()
		return summary(false)
	end)

tool("set_config",
	"Cambia opciones de la pestaña Configuration (ej. {\"enemyIsBoss\":\"Pinnacle\"}, {\"conditionFullLife\":true}). Usa los nombres internos de var de PoB. Devuelve las stats nuevas.",
	{ values = { type = "object", description = "var -> valor" } }, { "values" },
	function(a)
		requireBuild()
		for k, v in pairs(a.values) do build.configTab.input[k] = v end
		-- impaleSource también acepta el nombre de una gema ("Whirling Blades"): se resuelve como lo hace la UI
		local src = a.values.impaleSource
		if type(src) == "string" and src ~= "" and not src:find("|", 1, true) and getImpaleSourceId then
			build.configTab:BuildModList(); recalc()
			local found
			for _, g in ipairs(build.skillsTab.socketGroupList) do
				for _, gem in ipairs(g.gemList) do
					if gem.nameSpec == src and g.displaySkillList and g.displaySkillList[1] then found = g.displaySkillList[1] end
				end
			end
			if not found then error("No encontré la gema " .. src .. " para impaleSource") end
			build.configTab.input.impaleSource = getImpaleSourceId(found, build.calcsTab.mainEnv)
		end
		build.configTab:BuildModList()
		recalc()
		return summary(false)
	end)

tool("combo",
	"Simula segundo a segundo el combo de dagas del build cargado (Eclipse, Shroud, Whirling Blades, Viper Strike con cargas de Impale, veneno, Withered y Darkness). Devuelve daño por segundo a 5 y 20 s y cuánto tarda en matar a un jefe con cada vida pedida.",
	{ enemy = { type = "string", description = "None, Boss (por defecto) o Pinnacle" }, vidas = { type = "array", items = { type = "number" }, description = "Vidas del jefe, ej. [1500000]" },
		cuchillos = { type = "number", description = "Porcentaje de cuchillos de Whirling Blades que pega en el jefe (por defecto 40)" },
		vs_por_carga = { type = "integer", description = "Viper Strikes por cada carga de Impales (por defecto 2)" },
		segundos = { type = "number", description = "Duración simulada (por defecto 20)" } }, {},
	function(a)
		requireBuild()
		return assert(loadfile(here .. sep .. "herramientas" .. sep .. "combo.lua"))()(build, recalc, a)
	end)

tool("export_build",
	"Devuelve el código de exportación de PoB del build cargado (con los cambios hechos), para importarlo en Path of Building.",
	{}, {},
	function()
		requireBuild()
		local xml = build:SaveDB("build")
		local code = b64.encode(deflate(xml)):gsub("+", "-"):gsub("/", "_")
		return { code = code }
	end)

--------------------------------------------------------------------------
-- Árbol de pasivos
--------------------------------------------------------------------------
local ATTR = { strength = 1, str = 1, dexterity = 2, dex = 2, intelligence = 3, int = 3 }

local function ownNode(n)
	return n.dn and n.type ~= "ClassStart" and n.type ~= "AscendClassStart"
		and (not n.ascendancyName or n.ascendancyName == build.spec.curAscendClassName)
end

local function nodeInfo(n)
	return { id = n.id, name = n.dn, type = (n.ascendancyName and "Ascendancy " or "") .. tostring(n.type),
		stats = n.sd, asignado = n.alloc or nil, puntos = (not n.alloc and n.path) and #n.path or nil }
end

-- acepta id numérico o nombre exacto; con nombre repetido prefiere el asignado y si no el más barato
local function findNode(ref)
	local spec = build.spec
	local id = tonumber(ref)
	if id then return spec.nodes[id] or error("No existe el nodo " .. ref) end
	local q, best, bestScore = tostring(ref):lower()
	for _, n in pairs(spec.nodes) do
		if ownNode(n) and n.dn:lower() == q then
			local score = n.alloc and -1 or (n.path and #n.path or 1e9)
			if not best or score < bestScore then best, bestScore = n, score end
		end
	end
	return best or error("No encontré el nodo '" .. tostring(ref) .. "' (buscalo con find_nodes)")
end

local function allocSet()
	local s = {}
	for id, n in pairs(build.spec.allocNodes) do s[id] = n.dn or tostring(id) end
	return s
end

local function points()
	local used, asc = build.spec:CountAllocNodes()
	return { pasivos = used, ascendencia = asc, nivel = build.characterLevel }
end

-- saca primero (así se puede cambiar ascendencia) y después agrega con el camino más corto
local function applyTree(a)
	local spec = build.spec
	local attr
	if a.attribute and a.attribute ~= "" then
		attr = ATTR[a.attribute:lower()] or error("attribute: Strength, Dexterity o Intelligence")
		spec.attributeIndex = attr
	end
	for _, ref in ipairs(a.remove or {}) do
		local n = findNode(ref)
		if not n.alloc then error((n.dn or ref) .. " no está asignado") end
		spec:DeallocNode(n)
	end
	for _, ref in ipairs(a.add or {}) do
		local n = findNode(ref)
		if n.alloc then
			if attr and n.isAttribute then spec:SwitchAttributeNode(n.id, attr); spec:BuildAllDependsAndPaths() end
		else
			if not n.path then error("No hay camino hasta " .. n.dn .. " (¿otra ascendencia?)") end
			spec:AllocNode(n)
			if not spec.allocNodes[n.id] then error("PoB no pudo asignar " .. n.dn) end
		end
	end
end

local function treeChange(before)
	local after, added, removed = allocSet(), {}, {}
	for id, name in pairs(after) do if not before[id] then table.insert(added, name) end end
	for id, name in pairs(before) do if not after[id] then table.insert(removed, name) end end
	table.sort(added); table.sort(removed)
	return added, removed
end

tool("find_nodes",
	"Busca nodos del árbol de pasivos (y de la ascendencia actual) por nombre o texto de sus stats. Devuelve id, nombre, tipo, stats, si está asignado y cuántos puntos cuesta llegar.",
	{ query = { type = "string" }, limit = { type = "integer", description = "Máximo de resultados (15)" } },
	{ "query" },
	function(a)
		requireBuild()
		local q, r = a.query:lower(), {}
		for _, n in pairs(build.spec.nodes) do
			if ownNode(n) and (n.alloc or n.path) then
				local hit = n.dn:lower():find(q, 1, true)
				for _, s in ipairs(n.sd or {}) do hit = hit or s:lower():find(q, 1, true) end
				if hit then table.insert(r, n) end
			end
		end
		local rank = { Keystone = 0, Notable = 1 }
		table.sort(r, function(x, y)
			local rx, ry = rank[x.type] or 2, rank[y.type] or 2
			if rx ~= ry then return rx < ry end
			return (x.alloc and 0 or #x.path) < (y.alloc and 0 or #y.path)
		end)
		local out = {}
		for i = 1, math.min(#r, a.limit or 15) do out[i] = nodeInfo(r[i]) end
		return { total = #r, nodos = out }
	end)

local treeArgs = {
	add = { type = "array", items = { type = "string" }, description = "Nodos a asignar (id o nombre exacto); se toma el camino más corto" },
	remove = { type = "array", items = { type = "string" }, description = "Nodos a sacar (id o nombre); también se van los que dependen de ellos" },
	attribute = { type = "string", description = "Para los nodos de atributo del camino: Strength, Dexterity o Intelligence (por defecto Strength)" },
}

tool("preview_tree",
	"Prueba un cambio en el árbol (asignar y/o sacar nodos) y devuelve qué cambia en DPS, vida, resistencias, etc., sin modificar el build.",
	treeArgs, {},
	function(a)
		requireBuild()
		local spec = build.spec
		local state, before, baseOut = spec:CreateUndoState(), allocSet(), copyTable(build.calcsTab.mainOutput, true)
		local ok, err = pcall(applyTree, a)
		local added, removed = treeChange(before)
		local pts = points()
		if ok then recalc() end
		local cambios = ok and diffOutputs(baseOut, build.calcsTab.mainOutput)
		spec:RestoreUndoState(state)
		recalc()
		if not ok then error(err) end
		return { agrega = added, saca = removed, puntos_despues = pts, cambios = cambios }
	end)

tool("edit_tree",
	"Aplica un cambio en el árbol (asignar y/o sacar nodos) y lo deja en el build. Devuelve los nodos que entraron y salieron y la diferencia de stats.",
	treeArgs, {},
	function(a)
		requireBuild()
		local spec = build.spec
		local state, before, baseOut = spec:CreateUndoState(), allocSet(), copyTable(build.calcsTab.mainOutput, true)
		local ok, err = pcall(applyTree, a)
		if not ok then spec:RestoreUndoState(state); recalc(); error(err) end
		spec:AddUndoState()
		recalc()
		local added, removed = treeChange(before)
		return { agrega = added, saca = removed, puntos = points(), cambios = diffOutputs(baseOut, build.calcsTab.mainOutput) }
	end)

--------------------------------------------------------------------------
-- Cuenta de PoE (login oficial con OAuth) vía poe_account.py
--------------------------------------------------------------------------
-- ya estamos parados en pob/: si "here" es relativo, el script está un nivel arriba
local accountScript = (here:match("^%a:") or here:match("^/")) and (here .. sep .. "poe_account.py") or (".." .. sep .. "poe_account.py")

local function account(args, script)
	local p = io.popen('python "' .. (script or accountScript) .. '" ' .. args .. ' 2>&1')
	local out = p:read("*a")
	p:close()
	local data = dkjson.decode(out)
	if type(data) ~= "table" then error((out:gsub("%s+$", ""))) end
	return data
end

local CATEGORY_SLOT = { ["armour.boots"] = "Boots", ["armour.helmet"] = "Helmet", ["armour.gloves"] = "Gloves",
	["armour.chest"] = "Body Armour", ["accessory.amulet"] = "Amulet", ["accessory.ring"] = "Ring 1",
	["accessory.belt"] = "Belt", ["weapon.dagger"] = "Weapon 1" }

tool("tree_picture",
	"Dibuja el árbol del build cargado en un SVG (no modifica el build): dorado = ya lo tiene, rojo = sacar, verde = poner. Usala cada vez que le digas a la persona qué cambiar y pasale el archivo.",
	treeArgs, {},
	function(a)
		requireBuild()
		local spec = build.spec
		local state, before = spec:CreateUndoState(), allocSet()
		local ok, err = pcall(applyTree, a)
		local after = allocSet()
		spec:RestoreUndoState(state)
		recalc()
		if not ok then error(err) end
		local changed, box, all = {}, {}, {}
		local function grow(b, n) b[1] = math.min(b[1] or n.x, n.x); b[2] = math.min(b[2] or n.y, n.y); b[3] = math.max(b[3] or n.x, n.x); b[4] = math.max(b[4] or n.y, n.y) end
		for id, n in pairs(spec.nodes) do
			if n.x then
				if (before[id] == nil) ~= (after[id] == nil) then changed[id] = after[id] and "#4ccd6e" or "#eb4848"; grow(box, n) end
				if before[id] and not n.ascendancyName then grow(all, n) end
			end
		end
		if not box[1] then box = all end
		if not box[1] then error("No hay nada asignado para dibujar") end
		local x0, y0, w, h = box[1] - 1500, box[2] - 1500, box[3] - box[1] + 3000, box[4] - box[2] + 3000
		local function inside(n) return n and n.x and n.x > x0 and n.x < x0 + w and n.y > y0 and n.y < y0 + h end
		local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
		local px = w / 1600 -- unidades del árbol por píxel
		local lines, dots, texts = {}, {}, {}
		for id, n in pairs(spec.nodes) do
			if inside(n) then
				for _, m in ipairs(n.linked or {}) do
					if m.id > id and inside(m) and n.ascendancyName == m.ascendancyName then
						local c = (before[id] or changed[id]) and (before[m.id] or changed[m.id]) and (changed[id] or changed[m.id] or "#deb254") or "#3a404a"
						table.insert(lines, string.format('<line x1="%.0f" y1="%.0f" x2="%.0f" y2="%.0f" stroke="%s" stroke-width="%.0f"/>', n.x, n.y, m.x, m.y, c, px * (c == "#3a404a" and 2 or 4)))
					end
				end
				local r = px * (n.type == "Keystone" and 13 or n.type == "Notable" and 10 or 6) * (changed[id] and 1.5 or 1)
				table.insert(dots, string.format('<circle cx="%.0f" cy="%.0f" r="%.0f" fill="%s"><title>%s: %s</title></circle>', n.x, n.y, r,
					changed[id] or before[id] and "#deb254" or "#2c3038", esc(n.dn), esc(table.concat(n.sd or {}, " / "))))
				if changed[id] or (before[id] and (n.type == "Notable" or n.type == "Keystone")) then
					table.insert(texts, string.format('<text x="%.0f" y="%.0f" fill="%s" font-size="%.0f">%s</text>', n.x, n.y - r - px * 4, changed[id] or "#ebebeb", px * (changed[id] and 17 or 13), esc(n.dn)))
				end
			end
		end
		local path = accountScript:gsub("poe_account%.py$", "") .. "arbol.svg"
		local f = assert(io.open(path, "w"))
		f:write(string.format('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%.0f %.0f %.0f %.0f" width="100%%" style="background:#0e1014;font-family:sans-serif;text-anchor:middle">', x0, y0, w, h),
			table.concat(lines), table.concat(dots), table.concat(texts), "</svg>")
		f:close()
		local added, removed = {}, {}
		for id, name in pairs(after) do if not before[id] then table.insert(added, name) end end
		for id, name in pairs(before) do if not after[id] then table.insert(removed, name) end end
		return { archivo = path, poner = added, sacar = removed, colores = "dorado = ya está, verde = poner, rojo = sacar" }
	end)

tool("trade_search",
	"Busca en el trade oficial de PoE 2 (ordenado por precio) y calcula, para cada resultado, qué cambia en el build cargado si se equipa (DPS, vida, resistencias...). Por defecto solo trae ítems que el personaje puede usar (nivel y atributos).",
	{ league = { type = "string", description = "Liga; por defecto la del último personaje importado" },
	  type = { type = "string", description = "Base exacta, ej. 'Stone Greaves'" },
	  name = { type = "string", description = "Nombre de un único, ej. 'Blood Price' (junto con type)" },
	  category = { type = "string", description = "armour.boots, armour.helmet, armour.gloves, armour.chest, accessory.amulet, accessory.ring, accessory.belt, weapon.dagger..." },
	  stats = { type = "array", description = "Mods mínimos: [{text:'+# to maximum Life', min:50}]. type: explicit|pseudo|implicit (pseudo suma todas las fuentes, ej. '+#% total to Cold Resistance', '+# total maximum Life')",
		items = { type = "object" } },
	  max_price = { type = "number" },
	  currency = { type = "string", description = "Moneda de max_price: exalted (por defecto), chaos, divine, alch..." },
	  limit = { type = "integer", description = "Resultados a traer y comparar (máx. 10)" },
	  slot = { type = "string", description = "Casillero a comparar (por defecto según la categoría); ej. 'Ring 2'" },
	  status = { type = "string", description = "online (por defecto), any, securable" },
	  any_req = { type = "boolean", description = "true = no filtrar por nivel ni atributos del personaje" } },
	{},
	function(a)
		requireBuild()
		local out = build.calcsTab.mainOutput
		local q = { league = a.league or lastLeague or error("Pasá league (o importá el personaje primero)"),
			name = a.name, type = a.type, category = a.category, stats = a.stats, max_price = a.max_price, currency = a.currency,
			limit = a.limit, status = a.status }
		if not a.any_req then q.max_req = { lvl = build.characterLevel, str = out.Str, dex = out.Dex, int = out.Int } end
		local path = accountScript:gsub("poe_account%.py$", "") .. "trade_query.json"
		local f = assert(io.open(path, "w"))
		f:write(dkjson.encode(q))
		f:close()
		local res = account('trade "' .. path .. '"')
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		local items = {}
		for _, it in ipairs(res.items or {}) do
			local entry = { precio = tostring(it.price) .. " " .. tostring(it.currency), vendedor = it.seller, whisper = it.whisper, item = it.item_string }
			local ok, item = pcall(parseItem, it.item_string)
			if ok then
				local slot = a.slot or CATEGORY_SLOT[a.category or ""] or item:GetPrimarySlot()
				entry.slot = slot
				entry.cambios = diffOutputs(base, calcFunc({ repSlotName = slot, repItem = item }))
			else
				entry.error = tostring(item)
			end
			table.insert(items, entry)
		end
		return { total = res.total, link = res.url, items = items }
	end)

--------------------------------------------------------------------------
-- Crafteo y precios (craft_data.py: datos de Craft of Exile y poe.ninja en data\)
--------------------------------------------------------------------------
local craftScript = accountScript:gsub("poe_account%.py$", "craft_data.py")
local function craft(args) return account(args, craftScript) end
local function q(s) return '"' .. tostring(s or ""):gsub('"', "") .. '"' end
local function writeJson(name, t)
	local path = accountScript:gsub("poe_account%.py$", "") .. name
	local f = assert(io.open(path, "w"))
	f:write(dkjson.encode(t))
	f:close()
	return path
end

tool("mod_pool",
	"Mods que pueden salir en una base a cierto item level (datos de Craft of Exile): prefijos y sufijos con sus tiers (rango, ilvl pedido, peso) y la chance de cada mod en una tirada al azar (peso / peso total de prefijos o sufijos). min_mod_level simula orbes Greater/Perfect.",
	{ base = { type = "string", description = "Base exacta, ej. 'Heavy Belt'" },
	  ilvl = { type = "integer" },
	  filter = { type = "string", description = "Texto para filtrar mods, ej. 'Resistance'" },
	  min_mod_level = { type = "integer", description = "Nivel mínimo de mod (ej. 35 Greater Exalted, 44 Greater Transmutation, 70 Perfect Augmentation)" } },
	{ "base", "ilvl" },
	function(a)
		return craft("pool " .. q(a.base) .. " " .. math.floor(a.ilvl) .. " " .. q(a.filter) .. " " .. math.floor(a.min_mod_level or 0))
	end)

tool("currency_rates",
	"Cotizaciones de poe.ninja (se renuevan cada 1 h como mucho). Con amount y currency convierte, ej. 6 chaos -> exalted y divine.",
	{ amount = { type = "number" }, currency = { type = "string", description = "chaos, exalted, divine, alch, vaal, 'Perfect Exalted Orb'..." } },
	{},
	function(a)
		local r = craft("rates" .. (a.amount and (" " .. a.amount .. " " .. q(a.currency or "chaos")) or ""))
		if r.monedas then -- lista compacta: nombre -> valor en exalted
			local m = {}
			for _, v in pairs(r.monedas) do m[v.name] = v.ex end
			r.monedas_en_ex = m
			r.monedas = nil
		end
		return r
	end)

tool("make_item",
	"Arma un ítem a mano (base + mods) validando con los datos de Craft of Exile que cada mod y valor pueda salir a ese item level (máx. 3 prefijos + 3 sufijos en raro, 1+1 en mágico) y devuelve el texto para PoB. Con compare=true dice qué cambia en el build cargado si se equipa.",
	{ base = { type = "string", description = "Base exacta, ej. 'Plate Belt'" },
	  ilvl = { type = "integer" },
	  rarity = { type = "string", description = "rare (por defecto), magic, normal" },
	  mods = { type = "array", description = "[{text:'maximum Life', value:170}, {text:'Fire Resistance', value:'max'}]; value puede ser número, lista (mods con dos números) o 'max'", items = { type = "object" } },
	  charm_slots = { type = "integer", description = "Cinturones: cantidad de casilleros de charm del implícito (por defecto 1)" },
	  implicits = { type = "array", description = "Reemplaza los implícitos de la base (líneas de texto)", items = { type = "string" } },
	  compare = { type = "boolean" },
	  slot = { type = "string", description = "Casillero para comparar (por defecto el de la base), ej. 'Ring 2'" } },
	{ "base", "ilvl" },
	function(a)
		local bases = data.itemBasesByName[a.base]
		if not bases then error("PoB no conoce la base '" .. tostring(a.base) .. "'") end
		local res = craft('make ' .. q(writeJson("make_query.json", { base = a.base, ilvl = a.ilvl, rarity = a.rarity, mods = a.mods or {} })))
		if not res.ok then return res end
		local imp = {}
		for _, line in ipairs(a.implicits or bases[1].implicitLines) do
			if not a.implicits then
				if line:match("Charm Slot") then line = "Has " .. (a.charm_slots or 1) .. " Charm Slot" .. ((a.charm_slots or 1) > 1 and "s" or "")
				else line = line:gsub("%(([%d%.]+)%-([%d%.]+)%)", "%2") end -- rangos del implícito al máximo
			end
			table.insert(imp, line)
		end
		local rarity = (a.rarity or "rare"):upper()
		local text = table.concat({ "Rarity: " .. rarity, rarity == "RARE" and "Crafted Item\n" .. a.base or a.base,
			"Item Level: " .. a.ilvl, "Implicits: " .. #imp, table.concat(imp, "\n"), table.concat(res.lines, "\n") }, "\n")
		local item = parseItem(text)
		local out = { item = text, detalle = res.detalle, prefixes = res.prefixes, suffixes = res.suffixes }
		if a.compare then
			requireBuild()
			local calcFunc, base = build.calcsTab:GetMiscCalculator()
			out.slot = a.slot or item:GetPrimarySlot()
			out.cambios = diffOutputs(base, calcFunc({ repSlotName = out.slot, repItem = item }))
		end
		return out
	end)

tool("price_check",
	"Precio real de un ítem: busca en el trade solo publicaciones de compra instantánea (status securable; las offline o de whisper baratas son carnada) y pasa cada precio a exalted con las cotizaciones de poe.ninja.",
	{ league = { type = "string" }, type = { type = "string", description = "Base exacta" }, name = { type = "string" },
	  category = { type = "string", description = "accessory.belt, armour.boots, weapon.dagger..." },
	  rarity = { type = "string" },
	  stats = { type = "array", description = "Como en trade_search: [{text:'+# to maximum Life', min:150}]", items = { type = "object" } },
	  limit = { type = "integer", description = "Cuántos de los más baratos (por defecto 5, máx. 10)" } },
	{},
	function(a)
		local res = account('trade "' .. writeJson("trade_query.json", { league = a.league or lastLeague or error("Pasá league (o importá el personaje primero)"),
			type = a.type, name = a.name, category = a.category, rarity = a.rarity, stats = a.stats, limit = a.limit or 5, status = "securable" }) .. '"')
		local r = craft("rates")
		local items = {}
		for _, it in ipairs(res.items or {}) do
			local c = r.monedas[it.currency or ""] -- el trade y poe.ninja usan los mismos ids (exalted, chaos, divine, alch...)
			table.insert(items, { precio = tostring(it.price) .. " " .. tostring(it.currency), en_ex = c and it.price and round(it.price * c.ex) or nil, item = it.item_string })
		end
		table.sort(items, function(x, y) return (x.en_ex or math.huge) < (y.en_ex or math.huge) end) -- el trade ordena con sus propias tasas
		return { total = res.total, link = res.url, cotizacion = { div_en_ex = r.div_en_ex, chaos_en_ex = r.chaos_en_ex, fecha = r.actualizado }, items = items }
	end)

tool("config_options",
	"Valores posibles de una opción de configuración de tipo lista (por ejemplo impaleSource), para usarlos con set_config.",
	{ var = { type = "string" } }, { "var" },
	function(a)
		requireBuild()
		if a.var == "impaleSource" and build.configTab.UpdateImpaleSourceList then build.configTab:UpdateImpaleSourceList(true) end
		local c = build.configTab.varControls[a.var]
		if not (c and c.list) then error("No hay una opción de lista llamada " .. a.var) end
		local out = {}
		for _, v in ipairs(c.list) do
			local label = type(v) == "table" and (v.label or "") or tostring(v)
			out[#out + 1] = { val = type(v) == "table" and v.val or v, label = label:gsub("%^x%x%x%x%x%x%x", ""):gsub("%^%d", "") }
		end
		return out
	end)

--------------------------------------------------------------------------
-- Cobertura: lo que PoB no calcula (las líneas que muestra en rojo)
--------------------------------------------------------------------------
-- efectos de una gema que tienen texto pero ningún cálculo detrás (mismo criterio que GemTooltip.lua)
local function unsupportedGemLines(grantedEffect, level, quality)
	local out = {}
	for _, set in ipairs(grantedEffect.statSets or {}) do
		local stats = calcLib.buildSkillInstanceStats({ level = level, quality = quality or 0 }, grantedEffect, set)
		local lines, lineMap = data.describeStats(stats, set.statDescriptionScope)
		for _, line in ipairs(lines) do
			local stat = lineMap[line]
			if stat and not (set.statMap[stat] or data.skillStatMap[stat]) then table.insert(out, line) end
		end
	end
	return out
end

tool("coverage",
	"Qué no calcula PoB: en el build cargado (mods de ítems equipados, nodos asignados y efectos de gemas sin cálculo) y el total de gemas del juego con efectos sin implementar.",
	{}, {},
	function()
		local res = { build = nil, juego = {} }
		if loaded then
			local b = { items = {}, nodos = {}, gemas = {} }
			for name, slot in pairs(build.itemsTab.slots) do
				local item = build.itemsTab.items[slot.selItemId]
				if item and slot.shown and slot:IsShown() ~= false then
					for _, key in ipairs({ "enchantModLines", "runeModLines", "implicitModLines", "explicitModLines" }) do
						for _, ml in ipairs(item[key] or {}) do
							if ml.extra or not ml.modList or (#ml.modList == 0 and not ml.combined) then
								table.insert(b.items, name .. " (" .. tostring(item.title or item.name) .. "): " .. ml.line)
							end
						end
					end
				end
			end
			for _, node in pairs(build.spec.allocNodes) do
				for i, m in ipairs(node.mods or {}) do
					if (not m.list or m.extra) and node.sd[i] then table.insert(b.nodos, node.dn .. ": " .. node.sd[i]) end
				end
			end
			for _, group in ipairs(build.skillsTab.socketGroupList) do
				for _, gem in ipairs(group.gemList or {}) do
					local ge = gem.gemData and gem.gemData.grantedEffect
					if ge and gem.enabled ~= false then
						local lines = unsupportedGemLines(ge, gem.level or 1, gem.quality)
						if #lines > 0 then b.gemas[gem.gemData.name] = lines end
					end
				end
			end
			table.sort(b.items); table.sort(b.nodos)
			res.build = b
		end
		local total, with, list = 0, 0, {}
		for _, gem in pairs(data.gems) do
			local ge = gem.grantedEffect
			if ge and not ge.hidden and not gem.uniqueTriggered then
				total = total + 1
				local lines = unsupportedGemLines(ge, math.min(20, #ge.levels > 0 and #ge.levels or 1), 0)
				if #lines > 0 then
					with = with + 1
					table.insert(list, { gema = gem.name, lineas = #lines, tipo = ge.support and "soporte" or "activa" })
				end
			end
		end
		table.sort(list, function(x, y) return x.lineas > y.lineas end)
		res.juego = { gemas = total, con_efectos_sin_calcular = with, peores = { unpack(list, 1, 25) } }
		return res
	end)

tool("poe_login",
	"Abre el navegador en el login oficial de pathofexile.com para autorizar la lectura de los personajes (como Mobalytics o PoB). Vuelve enseguida: el usuario autoriza en el navegador y después se usa poe_characters.",
	{}, {},
	function()
		os.execute('start "PoE login" /min python "' .. accountScript .. '" login')
		return { ok = true, mensaje = "Se abrió el navegador. Iniciá sesión y aceptá; después usá poe_characters." }
	end)

tool("poe_characters",
	"Lista los personajes de PoE 2 de la cuenta conectada (nombre, clase, nivel, liga).",
	{}, {},
	function()
		local r = {}
		for _, c in ipairs(account("list").characters or {}) do
			table.insert(r, { name = c.name, class = c.class, level = c.level, league = c.league })
		end
		return r
	end)

tool("import_character",
	"Importa un personaje de la cuenta conectada (ítems, gemas y árbol) y lo deja cargado como build para las otras herramientas.",
	{ name = { type = "string", description = "Nombre del personaje" } }, { "name" },
	function(a)
		local data = account('get "' .. a.name:gsub('"', '') .. '"')
		if not data.character then error("La API no devolvió el personaje") end
		lastLeague = data.character.league
		fixData()
		loadBuildFromJSON(dkjson.encode(data.character))
		-- La API no manda las recompensas permanentes de la campaña y PoB las apaga (faltaban 10 % de cada
		-- resistencia, 20 de vida, 5 % de vida y 100 de espíritu).
		-- ponytail: desde nivel 65 se da la campaña por terminada; las recompensas "a elección" salen de recompensas.json.
		if (data.character.level or 0) >= 65 then
			for _, q in ipairs(build.data.questRewards) do
				if q.useConfig and q.Stat then
					build.configTab.input["quest" .. q.Description .. q.Area .. q.Info] = true
				end
			end
			-- Recompensas a elección (recompensas.json, al lado de este archivo): { "Personaje": { "clave de PoB": "opción" } }
			local f = io.open(accountScript:gsub("poe_account%.py$", "") .. "recompensas.json", "r")
			if f then
				for k, v in pairs((dkjson.decode(f:read("*a")) or {})[data.character.name] or {}) do
					build.configTab.input[k] = v
				end
				f:close()
			end
			build.configTab:BuildModList()
			build.buildFlag = true
		end
		recalc()
		loaded = true
		return summary(false)
	end)

--------------------------------------------------------------------------
-- Protocolo MCP (JSON-RPC por líneas)
--------------------------------------------------------------------------
local function send(msg)
	stdout:write(dkjson.encode(msg), "\n")
	stdout:flush()
end

local function handle(req)
	local m, id = req.method, req.id
	if m == "initialize" then
		return { protocolVersion = (req.params and req.params.protocolVersion) or "2025-06-18",
			capabilities = { tools = setmetatable({}, { __jsontype = "object" }) },
			serverInfo = { name = "path-of-building-poe2", version = "0.1.0" } }
	elseif m == "tools/list" then
		return { tools = toolList }
	elseif m == "tools/call" then
		local fn = tools[req.params.name]
		if not fn then error("Herramienta desconocida: " .. tostring(req.params.name)) end
		local ok, res = pcall(fn, req.params.arguments or {})
		if not ok then
			return { isError = true, content = { { type = "text", text = "Error: " .. tostring(res) } } }
		end
		return { content = { { type = "text", text = dkjson.encode(res, { indent = true }) } } }
	elseif m == "ping" then
		return setmetatable({}, { __jsontype = "object" })
	end
	if id ~= nil then error({ code = -32601, message = "Method not found" }) end
end

for line in io.stdin:lines() do
	if line:match("%S") then
		local req = dkjson.decode(line)
		if type(req) == "table" then
			local ok, res = pcall(handle, req)
			if req.id ~= nil then
				if ok then
					send({ jsonrpc = "2.0", id = req.id, result = res or setmetatable({}, { __jsontype = "object" }) })
				else
					local e = type(res) == "table" and res or { code = -32603, message = tostring(res) }
					send({ jsonrpc = "2.0", id = req.id, error = e })
				end
			end
		end
	end
end
