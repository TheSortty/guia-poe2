-- Simula el combo de dagas (Eclipse, Shroud, Whirling Blades, Viper Strike) segundo a segundo.
-- PoB calcula cada golpe en régimen permanente; acá se cuentan las cargas de Impale, los venenos, el Darkness y el Withered.
-- Reglas (texto del juego en Data/): Viper Strike pega por separado con cada daga; en Eclipse cada ataque cuenta como Ambush
-- con el Darkness máximo sin gastarlo, 3 s sin drenaje y después 7,6/s que se duplica, triplica...; el Impale guarda el daño de Whirling Blades.
-- Supuestos que se ajustan: cuchillos (parte de los cuchillos que pega en el jefe), dash (segundos que cuesta Shroud).
return function(build, recalc, a)
	local cfg = build.configTab
	local saved, savedGroup = {}, build.mainSocketGroup
	for k, v in pairs(cfg.input) do saved[k] = v end
	local groups = {}
	for i, g in ipairs(build.skillsTab.socketGroupList) do
		local n = g.gemList[1] and g.gemList[1].nameSpec
		if n and g.enabled ~= false and not groups[n] then groups[n] = i end
	end
	for _, n in ipairs { "Whirling Blades", "Viper Strike", "Shroud" } do if not groups[n] then error("Falta la gema " .. n) end end
	local savedActive = {}
	for _, i in pairs(groups) do savedActive[i] = build.skillsTab.socketGroupList[i].mainActiveSkill end
	local function set(t) for k, v in pairs(t) do cfg.input[k] = v end cfg:BuildModList() recalc() end
	local function out(name, idx)
		build.mainSocketGroup = groups[name]
		build.skillsTab.socketGroupList[groups[name]].mainActiveSkill = idx or 1
		recalc()
		return build.calcsTab.mainOutput
	end
	local function impale(on)
		cfg.input.impaleSource = nil; cfg:BuildModList(); recalc()
		if on then cfg.input.impaleSource = getImpaleSourceId(build.skillsTab.socketGroupList[groups["Whirling Blades"]].displaySkillList[1], build.calcsTab.mainEnv); cfg:BuildModList(); recalc() end
	end

	local function measure()
		set { enemyIsBoss = a.enemy or "Boss", impaleUptime = 100, conditionCritRecently = true, multiplierRage = 0, multiplierWitheredStackCount = 0, multiplierPoisonOnEnemy = 5, multiplierPoisonAppliedRecently = 10, multiplierImpalesOnEnemy = 11 }
		local P = {}
		for name, st in pairs { N = { false, 0 }, A0 = { true, 0 }, A30 = { true, 30 } } do
			set { conditionAmbushing = st[1], multiplierDarkness = st[2] }
			local r = {}; P[name] = r
			impale(false)
			r.wb = out("Whirling Blades").AverageDamage
			local v = out("Viper Strike"); r.vs, r.vp = v.AverageDamage, v.PoisonDPS / v.PoisonStacksMax
			local n = out("Viper Strike", 2); r.nv, r.np = n.AverageDamage, n.PoisonDPS / n.PoisonStacksMax
			impale(true)
			local w = out("Whirling Blades"); r.S, P.wbTime, P.proj = w.ImpaleSourceMagnitude, 1 / w.Speed, w.ProjectileCount
			if r.S <= 0 then error("PoB no tomó Whirling Blades como fuente de Impale") end
			v = out("Viper Strike"); r.vsI, r.vpI = v.AverageDamage, v.PoisonDPS / v.PoisonStacksMax
			P.vsTime, P.ext, P.cap, P.maxPoison, P.dur = 1 / v.Speed, v.ImpalesAtFullUptime, v.ImpaleStacksMax, v.PoisonStacksMax, v.PoisonDuration
			P.regen, P.maxDark = v.DarknessRegen or 0, math.max(v.MaximumDarkness or 30, 1)
			n = out("Viper Strike", 2); r.nvI, r.npI = n.AverageDamage, n.PoisonDPS / n.PoisonStacksMax
		end
		-- Low Tolerance: bono solo para el veneno que cae sobre un objetivo sin veneno
		set { multiplierPoisonOnEnemy = 0 }; out("Viper Strike")
		P.first = 1
		local mods = build.calcsTab.mainEnv.player.mainSkill.skillModList
		local inc = 0
		for _, m in ipairs(mods:Tabulate("INC", { keywordFlags = KeywordFlag.Poison }, "AilmentMagnitude")) do
			for _, t in ipairs(m.mod) do if t.var == "PoisonStacks" and t.upper then inc = inc + m.value end end
		end
		if inc > 0 then
			local before = out("Viper Strike").PoisonDPS
			set { multiplierPoisonOnEnemy = 5 }; local base = out("Viper Strike").PoisonDPS
			set { customMods = (cfg.input.customMods or "") .. "\n" .. inc .. "% increased Magnitude of Poison you inflict" }
			P.first = out("Viper Strike").PoisonDPS / base
			set { customMods = saved.customMods or "" }
		end
		P.cd = out("Shroud").Cooldown
		return P
	end
	-- a.set(1|2): deja activos solo los nodos de ese set de armas (Whirling Blades en el 1, Viper Strike en el 2)
	local ok, P = pcall(function()
		if not a.set then return measure() end
		a.set(1); local one = measure(); a.set(2); local P = measure(); a.set(0)
		P.S2 = { N = P.N.S, A0 = P.A0.S, A30 = P.A30.S }
		for _, s in ipairs { "N", "A0", "A30" } do P[s].wb, P[s].S1 = one[s].wb, one[s].S end
		P.wbTime, P.proj, P.cap = one.wbTime, one.proj, one.cap
		return P
	end)
	for k in pairs(cfg.input) do if saved[k] == nil then cfg.input[k] = nil end end
	for k, v in pairs(saved) do cfg.input[k] = v end
	for i, v in pairs(savedActive) do build.skillsTab.socketGroupList[i].mainActiveSkill = v end
	build.mainSocketGroup = savedGroup; cfg:BuildModList(); recalc()
	if not ok then error(P) end

	-- daño por unidad de Impale extraída (lineal: se comprueba con los tres estados)
	local k = { vs = (P.N.vsI - P.N.vs) / P.N.S, vp = (P.N.vpI - P.N.vp) / P.N.S, nv = (P.N.nvI - P.N.nv) / P.N.S, np = (P.N.npI - P.N.np) / P.N.S }
	for _, s in ipairs { "A0", "A30" } do
		for _, f in ipairs { "vs", "vp", "nv", "np" } do
			local e = (P[s][f] + k[f] * P[s].S) / P[s][f .. "I"] - 1
			if math.abs(e) > 0.03 then error(string.format("La fórmula no coincide con PoB en %s %s: %.1f %%", s, f, e * 100)) end
		end
	end
	if P.S2 then for _, s in ipairs { "N", "A0", "A30" } do P[s].S = P[s].S1 end end
	local function val(f, amb, d) if not amb then return P.N[f] end return P.A0[f] + (P.A30[f] - P.A0[f]) * d / 30 end

	local share, dash, T, dt = (a.cuchillos or 40) / 100, a.dash or 0.3, a.segundos or 20, 0.01
	local function sim(o)
		local r = { log = {} }
		local t, imp, poisons, wither, dmg, hitDmg = 0, {}, {}, {}, 0, 0
		local DM = P.maxDark
		local dark, shrouds, cdEnd, stealth, ecl, nova, busy, action = DM, 2, nil, false, nil, 0, 0, nil
		local gloryReady, glory, nextWP, done = o.eclipse, 0, 0, 0
		o.loading = true
		local last
		local function log(s) if #r.log < 14 then r.log[#r.log + 1] = string.format("%.1fs %s", t, s) end end
		local function witherHit(n) for _ = 1, math.floor(n + 0.5) do wither[#wither + 1] = t + 4.4 end end
		local function strike(own, kd, pois, kp, amb, d)
			local got, sum, need = 0, 0, P.ext
			while need > 0.001 and imp[1] do
				local take = math.min(need, imp[1][2]); sum = sum + imp[1][1] * take; need = need - take; got = got + take
				imp[1][2] = imp[1][2] - take; if imp[1][2] < 0.001 then table.remove(imp, 1) end
			end
			local S = sum / P.ext
			local h = val(own, amb, d) + k[kd] * S; dmg, hitDmg = dmg + h, hitDmg + h
			local fresh = true; for _, p in ipairs(poisons) do if p[2] > t then fresh = false end end
			poisons[#poisons + 1] = { (val(pois, amb, d) + k[kp] * S) * (fresh and P.first or 1), t + P.dur }
		end
		local function count() local n = 0; for _, x in ipairs(imp) do n = n + x[2] end return n end
		while t < T do
			-- Withered y Darkness
			if o.wither and t >= nextWP then wither[#wither + 1] = t + 6.6; nextWP = t + (a.wpCada or 1.58) end
			local gain = P.regen * dt
			if ecl then
				local s = t - ecl; dark = dark + gain * 0.2
				if s > 3 then dark = dark - 7.6 * math.floor(s - 2) * dt end
				dark = math.min(dark, DM)
				if dark <= 0 then dark, ecl = 0, nil; r.eclipseDura = r.eclipseDura or s; log("termina Eclipse") end
			elseif dark < DM then dark = math.min(DM, dark + gain); glory = glory + gain end
			if glory >= 100 and o.eclipse then gloryReady = true end
			if cdEnd and t >= cdEnd then shrouds, cdEnd = 2, nil end
			-- acciones
			if t >= busy then
				if action then
					local amb, d = ecl ~= nil or stealth, ecl and DM or dark
					if action == "eclipse" then ecl = t
					elseif action == "wb" then
						-- cuchillos: 20 base + 1 por Darkness gastado (Grim Bargain 15 % más), 35 % más con dos dagas
						local n = P.proj * (amb and (20 + d * 1.15) / 20 or 1) * share
						local h = val("wb", amb, d) * n; dmg, hitDmg = dmg + h, hitDmg + h
						local room = P.cap - count(); if room > 0 then imp[#imp + 1] = { val("S", amb, d), math.min(room, n * (a.impx or 1)) } end
						if amb then witherHit(n * 0.5) end
						log(string.format("Whirling Blades%s: %d Impales", amb and " (Stealth)" or "", count()))
					elseif action == "vs" then
						strike("vs", "vs", "vp", "vp", amb, d); strike("vs", "vs", "vp", "vp", amb, d)
						if nova > 0 then nova = nova - 1; strike("nv", "nv", "np", "np", amb, d) end
						if amb then nova = 4; witherHit(1) end
						log(string.format("Viper Strike: quedan %d Impales", count()))
					end
					if action ~= "eclipse" and stealth and not ecl then stealth = false; dark = 0 end
				end
				local cost
				if gloryReady and not ecl and dark >= 25 and action ~= "eclipse" then action, cost, gloryReady, glory = "eclipse", 0.65, false, 0; log("Eclipse")
				elseif count() < (o.loading and P.cap - 2 or 0.5) or (not o.loading and done >= (a.vs_por_carga or 2)) then
					if not o.loading then done = 0 end
					o.loading = true; action, cost = "wb", P.wbTime
					if o.shroud and shrouds > 0 and not ecl and not stealth then
						shrouds = shrouds - 1; cdEnd = cdEnd or t + P.cd; stealth = true; cost = cost + dash
						local g = math.min(10, DM - dark); dark = dark + g; glory = glory + g; log("Shroud")
					end
				else o.loading = false; done = done + 1; action, cost = "vs", P.vsTime end
				-- a.cambio: segundos que se pierden al pasar de un set de armas al otro
				if action ~= "eclipse" and last ~= action then cost = cost + (last and a.cambio or 0); last = action end
				busy = t + cost
			end
			-- veneno: cuentan los más fuertes
			local act = {}; for i = #poisons, 1, -1 do if poisons[i][2] <= t then table.remove(poisons, i) else act[#act + 1] = poisons[i][1] end end
			table.sort(act, function(x, y) return x > y end)
			local w = 0; for i = #wither, 1, -1 do if wither[i] <= t then table.remove(wither, i) else w = w + 1 end end
			w = math.min(w, 10); r.w = (r.w or 0) + w * dt / T
			for i = 1, math.min(#act, P.maxPoison) do dmg = dmg + act[i] * (1 + 0.05 * w) * dt end
			t = t + dt
			for _, l in ipairs(a.vidas or { 1500000 }) do r["muere_" .. l] = r["muere_" .. l] or (dmg >= l and math.floor(t * 10 + 0.5) / 10 or nil) end
			if not r.dps5 and t >= 5 then r.dps5 = math.floor(dmg / t) end
		end
		r.dps = math.floor(dmg / T); r.golpes = math.floor(hitDmg / T); r.w = math.floor(r.w * 10 + 0.5) / 10
		return r
	end
	local res = { medido = P, casos = {
		sin_nada = sim {}, con_shroud = sim { shroud = true }, con_shroud_y_withering = sim { shroud = true, wither = true },
		todo_con_eclipse = sim { shroud = true, wither = true, eclipse = true } } }
	assert(res.casos.todo_con_eclipse.dps > res.casos.sin_nada.dps, "Eclipse no puede bajar el daño")
	return res
end
