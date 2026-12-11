--	Frontier Reach - fighter workshop
--
--	Upgrades and weapon refits for player-flown fighters, at any station with a
--	workshop. Fighters in the hangar can be worked on while the carrier is docked;
--	a fighter docked at the station by itself can use the workshop too.
--	Upgrades use the same per-station caps as the carrier (FR.STATION_DEFS caps).
--	Refits turn a weapon mount to face another way. They're kept in the fighter's
--	hangar entry (entry.mounts: "t0" = tube 0, "b0" = beam 0 -> direction) and laid
--	over the upgrade path by FR.applyMounts, so they survive upgrades and saves.

FR.REFIT_COST = 25
FR.FACINGS = {
	{name = "forward", dir = 0},
	{name = "left", dir = -90},
	{name = "right", dir = 90},
	{name = "rear", dir = 180},
}
FR.SYSTEM_LABELS = {beam = "Beams", missiles = "Missiles", shield = "Shields", hull = "Hull", impulse = "Engines", ftl = "Jump/warp drive", sensors = "Sensors"}
local SIZE_NAMES = {S = "small", M = "medium", L = "large"}
local LOAD_NAMES = {{"hom", "homing"}, {"hvl", "HVLI"}, {"emp", "EMP"}, {"nuk", "nuke"}, {"min", "mine"}}

--	-180..180, with straight back always 180
local function normalDir(dir)
	dir = dir % 360
	if dir > 180 then
		dir = dir - 360
	end
	return dir
end
local function facingName(dir)
	local best, best_d = FR.FACINGS[1], math.huge
	for i, f in ipairs(FR.FACINGS) do
		local d = math.abs(normalDir(dir - f.dir))
		if d < best_d then
			best, best_d = f, d
		end
	end
	return best.name
end

--------------------------------------------------------------------------
--	Weapon mounts
--------------------------------------------------------------------------
--	Every mount the fighter has at its current upgrade levels
function FR.fighterMounts(f)
	local out = {}
	local up = upgrade_path ~= nil and upgrade_path[f:getTypeName()] or nil
	local L = f.upgrade_path
	if up == nil or L == nil then
		return out
	end
	local set = f.fr_entry ~= nil and f.fr_entry.mounts or {}
	for i, t in ipairs(up.tube[up.missiles[L.missiles].tube] or {}) do
		if t.idx ~= nil and t.idx >= 0 then
			local loads = {}
			for j, l in ipairs(LOAD_NAMES) do
				if t[l[1]] then
					table.insert(loads, l[2])
				end
			end
			local key = "t" .. t.idx
			table.insert(out, {key = key, kind = "tube", idx = t.idx, def = t, stock = t.dir, dir = set[key] or t.dir,
				--	Mine tubes stay put: a mine laid ahead is a mine you fly into
				refit = t.hom or t.hvl or t.emp or t.nuk,
				label = string.format("Tube %d (%s, %s)", t.idx + 1, SIZE_NAMES[t.siz] or "medium", table.concat(loads, "/"))})
		end
	end
	for i, b in ipairs(up.beam[L.beam] or {}) do
		if b.idx ~= nil and b.idx >= 0 then
			local key = "b" .. b.idx
			table.insert(out, {key = key, kind = "beam", idx = b.idx, def = b, stock = b.dir, dir = set[key] or b.dir,
				--	Main guns already point forward; only side and rear ones can be turned
				refit = set[key] ~= nil or math.abs(normalDir(b.dir)) > 45,
				label = string.format("Beam %d (%s)", b.idx + 1, b.tar ~= nil and "turret" or "fixed")})
		end
	end
	return out
end
--	Lay the fighter's refits over its stock mounts
function FR.applyMounts(p)
	local set = p.fr_entry ~= nil and p.fr_entry.mounts or nil
	if set == nil then
		return
	end
	for i, m in ipairs(FR.fighterMounts(p)) do
		if set[m.key] ~= nil then
			if m.kind == "tube" then
				p:setWeaponTubeDirection(m.idx, m.dir)
			else
				local b = m.def
				p:setBeamWeapon(b.idx, b.arc, m.dir, b.rng, b.cyc, b.dmg)
				if b.tar ~= nil then
					p:setBeamWeaponTurret(b.idx, b.tar, m.dir, b.trt)
				end
			end
		end
	end
end
function FR.refitMount(f, key, dir)
	local entry = f.fr_entry
	if entry == nil then
		return
	end
	entry.mounts = entry.mounts or {}
	for i, m in ipairs(FR.fighterMounts(f)) do
		if m.key == key then
			entry.mounts[key] = normalDir(m.stock) ~= normalDir(dir) and dir or nil
		end
	end
	FR.applyLevels(f, FR.copyLevels(f), false)
end

--------------------------------------------------------------------------
--	Upgrades
--------------------------------------------------------------------------
function FR.fighterUpgradeCost(st, level)
	return math.floor((20 + (level + 1) * 3) * FR.priceMult(st.fr_faction))
end
--	Top level of a system this station can fit on this type of fighter (0 = can't)
local function stationCap(st, template, sys)
	local caps = st.comms_data ~= nil and st.comms_data.upgrade_path or nil
	return caps ~= nil and caps[template] ~= nil and caps[template][sys] or 0
end
function FR.upgradeFighter(f, sys)
	local levels = FR.copyLevels(f)
	levels[sys] = levels[sys] + 1
	FR.applyLevels(f, levels, false)
	if f.fr_entry ~= nil then
		f.fr_entry.levels = FR.copyLevels(f)
	end
end
--	Where else a system can go higher than it can here
local function elsewhere(st, template, sys, level)
	local names = {}
	for i, s in ipairs(FR.station_list) do
		if s ~= st and FR.valid(s) and stationCap(s, template, sys) > level then
			table.insert(names, s:getCallSign())
		end
	end
	return names
end

--------------------------------------------------------------------------
--	Comms screens
--------------------------------------------------------------------------
function FR.hasWorkshop(st)
	return st.comms_data ~= nil and st.comms_data.upgrade_path ~= nil and next(st.comms_data.upgrade_path) ~= nil
end
--	Can this fighter be worked on at st right now?
function FR.inWorkshop(f, st)
	if not FR.valid(f) or not FR.valid(st) then
		return false
	end
	local c = FR.carrier
	return f:isDocked(st) or (FR.valid(c) and c:isDocked(st) and f:isDocked(c))
end
--	Should the docked ship p see the workshop option?
function FR.workshopOffered(st, p)
	if not FR.hasWorkshop(st) then
		return false
	end
	return p.fr_is_fighter == true or (p == FR.carrier and #FR.hangar.fighters > 0)
end

local function stillHere(f, st)
	if FR.inWorkshop(f, st) then
		return true
	end
	setCommsMessage("The fighter has to be docked here, or in the docked carrier's hangar, to be worked on.")
	addCommsReply("Back", commsStation)
	return false
end

function FR.workshopComms()
	local st, p = comms_target, comms_source
	if p.fr_is_fighter then
		FR.workshopFighterComms(p, st)
		return
	end
	local lines = {st:getCallSign() .. " fighter workshop. Which one are we working on?"}
	for i, e in ipairs(FR.hangar.fighters) do
		if FR.inWorkshop(e.ship, st) then
			addCommsReply(string.format("%s (%s)", e.name, e.template), function()
				FR.workshopFighterComms(e.ship, st)
			end)
		else
			table.insert(lines, string.format("%s is out flying. Bring it back to the hangar first.", e.name))
		end
	end
	setCommsMessage(table.concat(lines, "\n"))
	addCommsReply("Back", commsStation)
end

function FR.workshopFighterComms(f, st, note)
	if not stillHere(f, st) then
		return
	end
	local entry = f.fr_entry
	local template = f:getTypeName()
	local up = upgrade_path ~= nil and upgrade_path[template] or nil
	if entry == nil or up == nil or f.upgrade_path == nil then
		setCommsMessage("We don't have the parts for that ship.")
		addCommsReply("Back", commsStation)
		return
	end
	local lines = {}
	if note ~= nil then
		table.insert(lines, note .. "\n")
	end
	table.insert(lines, string.format("%s (%s). Credits: %d.", entry.name, template, FR.credits()))
	for i, sys in ipairs(FR.UPGRADE_SYSTEMS) do
		local path = up[sys]
		if path ~= nil then
			local level = f.upgrade_path[sys]
			local line = string.format("  %s: level %d of %d", FR.SYSTEM_LABELS[sys], level, #path)
			if level < #path and stationCap(st, template, sys) <= level then
				local names = elsewhere(st, template, sys, level)
				if #names > 0 then
					line = line .. " (upgrade at " .. table.concat(names, ", ") .. ")"
				end
			end
			table.insert(lines, line)
			if level < #path and stationCap(st, template, sys) > level then
				local cost = FR.fighterUpgradeCost(st, level)
				local desc = path[level + 1].desc or "improve"
				addCommsReply(string.format("%s: %s (%d credits)", FR.SYSTEM_LABELS[sys], desc, cost), function()
					if not stillHere(f, st) then
						return
					end
					if f.upgrade_path[sys] ~= level then
						FR.workshopFighterComms(f, st)
					elseif FR.spend(cost) then
						FR.upgradeFighter(f, sys)
						FR.saveGame("auto")
						FR.workshopFighterComms(f, st, string.format("Done: %s, %s.", FR.SYSTEM_LABELS[sys], desc))
					else
						FR.workshopFighterComms(f, st, FR.sayQ("st_broke", "Come back when you can afford it."))
					end
				end)
			end
		end
	end
	for i, m in ipairs(FR.fighterMounts(f)) do
		if m.refit then
			addCommsReply(string.format("Refit %s, facing %s", m.label, facingName(m.dir)), function()
				FR.workshopRefitComms(f, st, m)
			end)
		end
	end
	setCommsMessage(table.concat(lines, "\n"))
	addCommsReply("Back", comms_source.fr_is_fighter and commsStation or FR.workshopComms)
end

function FR.workshopRefitComms(f, st, m)
	if not stillHere(f, st) then
		return
	end
	local cost = math.floor(FR.REFIT_COST * FR.priceMult(st.fr_faction))
	setCommsMessage(string.format("%s faces %s. We can turn the mount for %d credits. Where do you want it?", m.label, facingName(m.dir), cost))
	for i, face in ipairs(FR.FACINGS) do
		if face.name ~= facingName(m.dir) then
			addCommsReply("Face it " .. face.name, function()
				if not stillHere(f, st) then
					return
				end
				if FR.spend(cost) then
					FR.refitMount(f, m.key, face.dir)
					FR.saveGame("auto")
					FR.workshopFighterComms(f, st, string.format("Done: %s now faces %s.", m.label, face.name))
				else
					FR.workshopFighterComms(f, st, FR.sayQ("st_broke", "Come back when you can afford it."))
				end
			end)
		end
	end
	addCommsReply("Back", function() FR.workshopFighterComms(f, st) end)
end
