--	Frontier Reach - the carrier, its fighters and player-ship setup
--
--	The crew flies one Benedict-class carrier. Up to two player-flown fighters
--	live in its internal hangar (internally docked ships are hidden and get
--	repaired, recharged and rearmed by the carrier).
--	Fighters are bought at shipyards, earned from the story, or salvaged from wrecks.
--	A "destroyed" fighter ejects: the pilot is moved back to the carrier.

FR.CARRIER_TEMPLATE = "Benedict"
FR.CARRIER_NAME = "Sundowner"
FR.CARRIER_CARGO = 12
FR.FIGHTER_TYPES = {
	["MP52 Hornet"] =	{price = 260,	label = "MP52 Hornet interceptor",				cargo = 1},
	["ZX-Lindworm"] =	{price = 330,	label = "ZX-Lindworm bomber",					cargo = 1},
	["Striker"] =		{price = 420,	label = "Striker heavy fighter (jump drive)",	cargo = 2},
}
FR.FIGHTER_NAMES = {"Mustang", "Colt", "Bronco", "Pinto", "Appaloosa", "Palomino", "Stallion", "Mesteno"}
--	There are deliberately no buttons for moving between the carrier and fighters:
--	EE can only move everyone at a position at once, so they'd drag other crew
--	along. Players pick their ship on EE's ship selection screen instead.
--	Short-range radar (what Helm, Weapons, Tactical and Single Pilot see).
--	The upgrade path's own values (4-5U) are shorter than enemy missile range
--	and only rise on a couple of sensor levels, so instead every sensor level
--	adds range: base + per_level x level, or the path value x mult if larger.
FR.SHORT_RADAR_BASE = 5500		--level 1 = 6U; ships start at level 2 = 6.5U
FR.SHORT_RADAR_PER_LEVEL = 500	--each sensor upgrade adds 0.5U
FR.SHORT_RADAR_MULT = 1.5
function FR.shortRadarRange(p, level)
	local up = upgrade_path ~= nil and upgrade_path[p:getTypeName()] or nil
	local sen = up ~= nil and up.sensors ~= nil and up.sensors[level] or nil
	local short = FR.SHORT_RADAR_BASE + FR.SHORT_RADAR_PER_LEVEL * level
	if sen ~= nil then
		short = math.max(short, sen.short * FR.SHORT_RADAR_MULT)
		if sen.long ~= nil then
			short = math.min(short, sen.long)
		end
	end
	return short
end
function FR.applyShortRadar(p)
	local level = p.upgrade_path ~= nil and p.upgrade_path.sensors or nil
	if level ~= nil then
		p:setShortRangeRadarRange(FR.shortRadarRange(p, level))
	end
end
--	Station sensor upgrades go through the utility, which sets its own short
--	range; re-apply ours afterwards.
if upgradePlayerShip ~= nil and FR.utility_upgradePlayerShip == nil then
	FR.utility_upgradePlayerShip = upgradePlayerShip
	function upgradePlayerShip(p, u_type, ...)
		local r = FR.utility_upgradePlayerShip(p, u_type, ...)
		if u_type == "sensors" then
			FR.applyShortRadar(p)
		elseif u_type == "beam" or u_type == "missiles" then
			FR.applyMounts(p)
		end
		return r
	end
end
if downgradePlayerShip ~= nil and FR.utility_downgradePlayerShip == nil then
	FR.utility_downgradePlayerShip = downgradePlayerShip
	function downgradePlayerShip(p, u_type, ...)
		local r = FR.utility_downgradePlayerShip(p, u_type, ...)
		if u_type == "sensors" then
			FR.applyShortRadar(p)
		elseif u_type == "beam" or u_type == "missiles" then
			FR.applyMounts(p)
		end
		return r
	end
end
FR.UPGRADE_SYSTEMS = {"beam", "missiles", "shield", "hull", "impulse", "ftl", "sensors"}
FR.hangar = {capacity = 2, fighters = {}}

--------------------------------------------------------------------------
--	Carrier weapons path
--------------------------------------------------------------------------
--	The stock Benedict is a near-unarmed transport. The Sundowner gets its own
--	beam and missile progression so the carrier can hold its own without fighters.
--	Beam fields: idx, arc, dir, rng (range), cyc (cycle s), dmg, tar/tdr/trt (turret arc/dir/speed)
local function beam(idx, dir, rng, cyc, dmg, tar, trt)
	return {idx = idx, arc = 10, dir = dir, rng = rng, cyc = cyc, dmg = dmg, tar = tar, tdr = dir, trt = trt}
end
function FR.tuneCarrierPath()
	local up = upgrade_path ~= nil and upgrade_path["Benedict"] or nil
	if up == nil then
		return
	end
	up.beam = {
		{beam(0, 0, 1000, 7, 4, 60, 4), beam(1, 180, 1000, 7, 4, 60, 4),
			downgrade = "removed forward turret"},
		{beam(0, 0, 1200, 6, 5, 90, 5), beam(1, 180, 1200, 6, 5, 90, 5),
			desc = "longer range, faster cycle", downgrade = "removed forward turret"},
		{beam(0, 0, 1200, 6, 5, 90, 5), beam(1, 180, 1200, 6, 5, 90, 5), beam(2, 0, 1200, 6, 5, 120, 5),
			desc = "add forward turret", downgrade = "reduced damage"},
		{beam(0, 0, 1200, 6, 6, 90, 5), beam(1, 180, 1200, 6, 6, 90, 5), beam(2, 0, 1200, 6, 6, 120, 5),
			desc = "increase damage by 20%", downgrade = "reduced range"},
		{beam(0, 0, 1400, 6, 6, 100, 6), beam(1, 180, 1400, 6, 6, 100, 6), beam(2, 0, 1400, 6, 6, 120, 6),
			desc = "increase range and turret speed", downgrade = "removed broadside turrets"},
		{beam(0, 0, 1400, 6, 6, 100, 6), beam(1, 180, 1400, 6, 6, 100, 6), beam(2, 0, 1400, 6, 6, 120, 6),
			beam(3, -90, 1400, 6, 6, 100, 6), beam(4, 90, 1400, 6, 6, 100, 6),
			desc = "add broadside turrets", downgrade = "slower cycle time"},
		{beam(0, 0, 1400, 5, 6, 100, 6), beam(1, 180, 1400, 5, 6, 100, 6), beam(2, 0, 1400, 5, 6, 120, 6),
			beam(3, -90, 1400, 5, 6, 100, 6), beam(4, 90, 1400, 5, 6, 100, 6),
			desc = "reduce cycle time by 1/6", downgrade = "reduced damage"},
		{beam(0, 0, 1400, 5, 7, 120, 6), beam(1, 180, 1400, 5, 7, 120, 6), beam(2, 0, 1400, 5, 7, 140, 6),
			beam(3, -90, 1400, 5, 7, 120, 6), beam(4, 90, 1400, 5, 7, 120, 6),
			desc = "more damage, overlapping arcs", downgrade = "removed rear turret"},
		{beam(0, 0, 1600, 5, 7, 120, 7), beam(1, 180, 1600, 5, 7, 120, 7), beam(2, 0, 1600, 5, 7, 140, 7),
			beam(3, -90, 1600, 5, 7, 120, 7), beam(4, 90, 1600, 5, 7, 120, 7), beam(5, 180, 1600, 5, 7, 140, 7),
			desc = "add rear turret, longer range", downgrade = "reduced damage"},
		{beam(0, 0, 1600, 5, 8, 120, 7), beam(1, 180, 1600, 5, 8, 120, 7), beam(2, 0, 1600, 5, 8, 140, 7),
			beam(3, -90, 1600, 5, 8, 120, 7), beam(4, 90, 1600, 5, 8, 120, 7), beam(5, 180, 1600, 5, 8, 140, 7),
			desc = "increase damage by 1/7"},
		start = 3,
	}
	local function tube(idx, dir, siz, spd, kinds)
		local t = {idx = idx, dir = dir, siz = siz, spd = spd, hom = false, nuk = false, emp = false, min = false, hvl = false}
		for i, k in ipairs(kinds) do
			t[k] = true
		end
		return t
	end
	up.tube = {
		{tube(0, 0, "M", 15, {"hom", "hvl"})},
		{tube(0, 0, "M", 12, {"hom", "hvl"}), tube(1, 180, "M", 15, {"min"})},
		{tube(0, 0, "M", 12, {"hom", "hvl"}), tube(1, 0, "M", 12, {"hom", "hvl"}), tube(2, 180, "M", 15, {"min"})},
		{tube(0, 0, "M", 10, {"hom", "hvl", "emp"}), tube(1, 0, "M", 10, {"hom", "hvl", "emp"}), tube(2, 180, "M", 12, {"min"})},
		{tube(0, 0, "L", 10, {"hom", "hvl", "emp"}), tube(1, 0, "M", 10, {"hom", "hvl", "emp"}), tube(2, 180, "M", 12, {"min"})},
		{tube(0, 0, "L", 10, {"hom", "hvl", "emp", "nuk"}), tube(1, 0, "M", 10, {"hom", "hvl", "emp"}),
			tube(2, -90, "M", 12, {"hom", "hvl", "emp"}), tube(3, 90, "M", 12, {"hom", "hvl", "emp"}), tube(4, 180, "M", 12, {"min"})},
		{tube(0, 0, "L", 8, {"hom", "hvl", "emp", "nuk"}), tube(1, 0, "M", 8, {"hom", "hvl", "emp", "nuk"}),
			tube(2, -90, "M", 10, {"hom", "hvl", "emp"}), tube(3, 90, "M", 10, {"hom", "hvl", "emp"}), tube(4, 180, "M", 10, {"min"})},
	}
	up.ordnance = {
		{hom = 6,	nuk = 0, emp = 0, min = 0, hvl = 8},
		{hom = 8,	nuk = 0, emp = 0, min = 4, hvl = 10},
		{hom = 10,	nuk = 0, emp = 2, min = 4, hvl = 12},
		{hom = 12,	nuk = 1, emp = 3, min = 6, hvl = 14},
		{hom = 16,	nuk = 2, emp = 4, min = 6, hvl = 18},
		{hom = 20,	nuk = 3, emp = 6, min = 8, hvl = 20},
	}
	up.missiles = {
		{tube = 1, ord = 1, downgrade = "removed mine tube"},
		{tube = 2, ord = 2, desc = "add rear mine tube", downgrade = "removed second forward tube"},
		{tube = 3, ord = 2, desc = "add second forward tube", downgrade = "reduced magazine"},
		{tube = 3, ord = 3, desc = "bigger magazine, EMP stock", downgrade = "slower loading, no EMP tubes"},
		{tube = 4, ord = 3, desc = "faster loading, EMP-capable tubes", downgrade = "reduced magazine"},
		{tube = 4, ord = 4, desc = "bigger magazine, nuclear stock", downgrade = "smaller main tube"},
		{tube = 5, ord = 4, desc = "large main tube", downgrade = "reduced magazine"},
		{tube = 5, ord = 5, desc = "bigger magazine", downgrade = "removed broadside tubes"},
		{tube = 6, ord = 5, desc = "add broadside tubes", downgrade = "reduced magazine"},
		{tube = 6, ord = 6, desc = "bigger magazine", downgrade = "slower loading"},
		{tube = 7, ord = 6, desc = "faster loading, nuke-capable second tube"},
		start = 3,
	}
	up.score = 30
end

--------------------------------------------------------------------------
--	Upgrade levels (uses the upgrade_path table from the Xansta utility)
--------------------------------------------------------------------------
function FR.startLevels(template)
	local levels = {}
	local up = upgrade_path ~= nil and upgrade_path[template] or nil
	for i, sys in ipairs(FR.UPGRADE_SYSTEMS) do
		levels[sys] = 1
		if up ~= nil and up[sys] ~= nil then
			levels[sys] = up[sys].start or 1
		end
	end
	return levels
end
function FR.copyLevels(p)
	local out = {}
	if p.upgrade_path ~= nil then
		for i, sys in ipairs(FR.UPGRADE_SYSTEMS) do
			out[sys] = p.upgrade_path[sys]
		end
	end
	return out
end

local MISSILE_TRANS = {
	{typ = "Homing", short_type = "hom"},
	{typ = "Nuke", short_type = "nuk"},
	{typ = "EMP", short_type = "emp"},
	{typ = "Mine", short_type = "min"},
	{typ = "HVLI", short_type = "hvl"},
}
local SIZE_TRANS = {S = "small", M = "medium", L = "large"}

--	Set a player ship to exact upgrade levels (used at spawn and on load)
function FR.applyLevels(p, levels, refill)
	local tmpl = p:getTypeName()
	local up = upgrade_path ~= nil and upgrade_path[tmpl] or nil
	if up == nil then
		return
	end
	p.upgrade_path = {}
	local score = up.score or 20
	for i, sys in ipairs(FR.UPGRADE_SYSTEMS) do
		local path = up[sys]
		local lvl = 1
		if path ~= nil then
			lvl = FR.clamp(math.floor(levels[sys] or path.start or 1), 1, #path)
			score = score + (lvl - (path.start or 1))
		end
		p.upgrade_path[sys] = lvl
	end
	p.shipScore = score
	local L = p.upgrade_path
	--	Beams
	for i = 0, 15 do
		p:setBeamWeapon(i, 0, 0, 0, 0, 0)
	end
	for i, b in ipairs(up.beam[L.beam]) do
		if b.idx ~= nil and b.idx >= 0 then
			p:setBeamWeapon(b.idx, b.arc, b.dir, b.rng, b.cyc, b.dmg)
			p:setBeamWeaponTurret(b.idx, 0, 0, 0)
			if b.tar ~= nil then
				p:setBeamWeaponTurret(b.idx, b.tar, b.tdr, b.trt)
			end
		end
	end
	--	Tubes and ordnance
	local mis = up.missiles[L.missiles]
	local tubes = up.tube[mis.tube]
	if tubes ~= nil and tubes[1] ~= nil and tubes[1].idx >= 0 then
		p:setWeaponTubeCount(#tubes)
		for i, m in ipairs(tubes) do
			p:setWeaponTubeDirection(m.idx, m.dir)
			p:setTubeSize(m.idx, SIZE_TRANS[m.siz] or "medium")
			p:setTubeLoadTime(m.idx, m.spd)
			local exclusive = false
			for j, lm in ipairs(MISSILE_TRANS) do
				if m[lm.short_type] then
					if exclusive then
						p:weaponTubeAllowMissle(m.idx, lm.typ)
					else
						p:setWeaponTubeExclusiveFor(m.idx, lm.typ)
						exclusive = true
					end
				end
			end
		end
		local letters = {small = "S", medium = "M", large = "L"}
		p.tube_size = ""
		for i = 1, p:getWeaponTubeCount() do
			p.tube_size = p.tube_size .. (letters[p:getTubeSize(i - 1)] or "M")
		end
	else
		p:setWeaponTubeCount(0)
	end
	local ord = up.ordnance[mis.ord]
	for i, o in ipairs(MISSILE_TRANS) do
		local amount = ord ~= nil and ord[o.short_type] or 0
		p:setWeaponStorageMax(o.typ, amount)
		if refill or p:getWeaponStorage(o.typ) > amount then
			p:setWeaponStorage(o.typ, amount)
		end
	end
	--	Shields and hull
	local sh = up.shield[L.shield]
	if #sh > 1 then
		p:setShieldsMax(sh[1].max, sh[2].max)
		if refill then
			p:setShields(sh[1].max, sh[2].max)
		end
	else
		p:setShieldsMax(sh[1].max)
		if refill then
			p:setShields(sh[1].max)
		end
	end
	p:setHullMax(up.hull[L.hull].max)
	if refill or p:getHull() > up.hull[L.hull].max then
		p:setHull(up.hull[L.hull].max)
	end
	--	Impulse
	local imp = up.impulse[L.impulse]
	p:setImpulseMaxSpeed(imp.max_front, imp.max_back)
	p:setAcceleration(imp.accel_front, imp.accel_back)
	p:setRotationMaxSpeed(imp.turn)
	if (imp.boost or 0) > 0 or (imp.strafe or 0) > 0 then
		p:setCanCombatManeuver(true)
		p:setCombatManeuver(imp.boost or 0, imp.strafe or 0)
		p.combat_maneuver_capable = true
	else
		p:setCanCombatManeuver(false)
		p.combat_maneuver_capable = false
	end
	--	FTL
	local ftl = up.ftl[L.ftl]
	if (ftl.jump_long or 0) > 0 then
		p:setJumpDrive(true)
		p.max_jump_range = ftl.jump_long
		p.min_jump_range = ftl.jump_short
		p:setJumpDriveRange(ftl.jump_short, ftl.jump_long)
		if refill then
			p:setJumpDriveCharge(ftl.jump_long)
		end
	else
		p:setJumpDrive(false)
	end
	if (ftl.warp or 0) > 0 then
		p:setWarpDrive(true)
		p:setWarpSpeed(ftl.warp)
	else
		p:setWarpDrive(false)
	end
	--	Sensors
	local sen = up.sensors[L.sensors]
	p:setLongRangeRadarRange(sen.long)
	p.normal_long_range_radar = sen.long
	p:setShortRangeRadarRange(FR.shortRadarRange(p, L.sensors))
	p.prox_scan = sen.prox_scan
	--	Weapon mounts turned at a fighter workshop
	FR.applyMounts(p)
end

--------------------------------------------------------------------------
--	Player ship setup
--------------------------------------------------------------------------
--	Common setup for any ship on the player side
function FR.initPlayerShip(p, levels, cargo)
	if p.fr_initialized then
		return
	end
	p.fr_initialized = true
	p:setFaction(FR.F.player.name)
	p.goods = p.goods or {}
	p.maxCargo = cargo or 4
	p.cargo = p.maxCargo
	FR.applyLevels(p, levels or FR.startLevels(p:getTypeName()), true)
	if p.shipScore == nil then
		p.shipScore = 20
	end
	p:setCanBeDestroyed(false)
	p.fr_buttons = {}
	FR.addInfoButtons(p)
end
--	Recalculate free cargo space after goods change
function FR.recountCargo(p)
	local used = 0
	for good, qty in pairs(p.goods or {}) do
		used = used + qty
	end
	p.cargo = math.max(0, (p.maxCargo or 0) - used)
end
function FR.addGoods(p, good, qty)
	p.goods = p.goods or {}
	p.goods[good] = (p.goods[good] or 0) + qty
	if p.goods[good] <= 0 then
		p.goods[good] = nil
	end
	FR.recountCargo(p)
end
function FR.goodsCount(p, good)
	if p == nil or p.goods == nil then
		return 0
	end
	return p.goods[good] or 0
end

function FR.spawnCarrier(x, y, levels)
	local p = PlayerSpaceship():setTemplate(FR.CARRIER_TEMPLATE):setFaction(FR.F.player.name)
	p:setCallSign(FR.CARRIER_NAME):setPosition(x, y)
	p.fr_is_carrier = true
	FR.carrier = p
	FR.initPlayerShip(p, levels, FR.CARRIER_CARGO)
	p:setSharesEnergyWithDocked(true)
	p:setRepairDocked(true)
	p:setRestocksMissilesDocked(true)
	p:setRestocksScanProbes(true)
	return p
end

--------------------------------------------------------------------------
--	Fighters
--------------------------------------------------------------------------
function FR.nextFighterName()
	local used = {}
	for i, e in ipairs(FR.hangar.fighters) do
		used[e.name] = true
	end
	for i, n in ipairs(FR.FIGHTER_NAMES) do
		if not used[n] then
			return n
		end
	end
	return "Fighter " .. math.random(10, 99)
end
function FR.hangarSpace()
	return FR.hangar.capacity - #FR.hangar.fighters
end
--	Add a fighter to the hangar and spawn it. hull_frac < 1 for salvaged wrecks.
function FR.addFighter(template, levels, hull_frac, name)
	if FR.hangarSpace() <= 0 then
		return nil
	end
	local entry = {name = name or FR.nextFighterName(), template = template, levels = levels or FR.startLevels(template)}
	table.insert(FR.hangar.fighters, entry)
	FR.spawnFighter(entry, hull_frac)
	return entry
end
function FR.spawnFighter(entry, hull_frac)
	local c = FR.carrier
	if not FR.valid(c) then
		return nil
	end
	local x, y = c:getPosition()
	local dx, dy = vectorFromAngle(random(0, 360), 450)
	local f = PlayerSpaceship():setTemplate(entry.template):setFaction(FR.F.player.name)
	f:setCallSign(FR.CARRIER_NAME .. " " .. entry.name):setPosition(x + dx, y + dy)
	f.fr_is_fighter = true
	f.fr_entry = entry
	entry.ship = f
	local info = FR.FIGHTER_TYPES[entry.template]
	FR.initPlayerShip(f, entry.levels, info ~= nil and info.cargo or 1)
	if hull_frac ~= nil and hull_frac < 1 then
		f:setHull(math.max(1, f:getHullMax() * hull_frac))
	end
	f:commandDock(c)
	return f
end
function FR.removeFighter(entry)
	for i, e in ipairs(FR.hangar.fighters) do
		if e == entry then
			table.remove(FR.hangar.fighters, i)
			break
		end
	end
end
function FR.ejectFighter(f)
	local entry = f.fr_entry
	local x, y = f:getPosition()
	ExplosionEffect():setPosition(x, y):setSize(400)
	if FR.valid(FR.carrier) then
		f:transferPlayersToShip(FR.carrier)
	end
	if entry ~= nil then
		FR.removeFighter(entry)
	end
	f:destroy()
	FR.popup(string.format("Crew: %s\n%s has been destroyed! The pilot ejected and the escape pod was recovered by the %s.",
		FR.sayQ("fighter_lost", "Fighter down! Pilot's ejected.", {ambient = true}), entry ~= nil and entry.name or "A fighter", FR.CARRIER_NAME), "Red")
	FR.stats.fighters_lost = (FR.stats.fighters_lost or 0) + 1
	if FR.saveGame ~= nil then
		FR.saveGame("auto")
	end
end
function FR.buyFighter(template, station)
	local info = FR.FIGHTER_TYPES[template]
	if info == nil then
		return false, "Unknown fighter type."
	end
	if FR.hangarSpace() <= 0 then
		return false, "Your hangar is full."
	end
	local price = math.floor(info.price * FR.priceMult(station.fr_faction))
	if not FR.spend(price) then
		return false, string.format("That'll be %d credits, and you don't have it.", price)
	end
	local entry = FR.addFighter(template)
	FR.stats.fighters_bought = (FR.stats.fighters_bought or 0) + 1
	if FR.saveGame ~= nil then
		FR.saveGame("auto")
	end
	return true, string.format("%s\nThe %s '%s' is being loaded into your hangar. To fly it, leave your station (Esc) and pick %s on the ship selection screen.",
		FR.sayQ("shipyard_sale", "Sold! She's being loaded into your hangar now."), info.label, entry.name, FR.CARRIER_NAME .. " " .. entry.name)
end

--	Per-second checks: ejection, carrier disable, hangar buttons
function FR.updateHangar()
	for i = #FR.hangar.fighters, 1, -1 do
		local e = FR.hangar.fighters[i]
		local f = e.ship
		if FR.valid(f) then
			e.levels = FR.copyLevels(f)
			if f:getHull() <= math.max(1, f:getHullMax() * 0.04) then
				FR.ejectFighter(f)
			end
		elseif f ~= nil then
			--	Destroyed some other way (e.g. collision with a planet)
			FR.removeFighter(e)
		end
	end
	local c = FR.carrier
	if FR.valid(c) and c:getHull() <= math.max(1, c:getHullMax() * 0.03) and FR.carrierDisabled ~= nil then
		FR.carrierDisabled()
	end
	FR.updateHangarButtons()
end

local function setButton(p, key, pos, caption, fn, order)
	p.fr_buttons = p.fr_buttons or {}
	local name = key .. "_" .. pos
	if p.fr_buttons[name] ~= caption then
		p:addCustomButton(pos, name, caption, fn, order)
		p.fr_buttons[name] = caption
	end
end
local function clearButton(p, key, pos)
	p.fr_buttons = p.fr_buttons or {}
	local name = key .. "_" .. pos
	if p.fr_buttons[name] ~= nil then
		p:removeCustom(name)
		p.fr_buttons[name] = nil
	end
end

function FR.updateHangarButtons()
	local c = FR.carrier
	if not FR.valid(c) then
		return
	end
	local docked_names = {}
	for i, e in ipairs(FR.hangar.fighters) do
		local f = e.ship
		local docked = FR.valid(f) and f:isDocked(c)
		for j, pos in ipairs(FR.COMMS_POSITIONS) do
			if docked then
				setButton(c, "fr_launch_" .. e.name, pos, "Launch " .. e.name, function()
					if FR.valid(f) then
						f:commandUndock()
					end
				end, 70 + i)
			else
				clearButton(c, "fr_launch_" .. e.name, pos)
			end
		end
		docked_names[#docked_names + 1] = string.format("%s (%s)%s", e.name, e.template, docked and "" or " - flying")
	end
	local summary = string.format("Hangar %d/%d", #FR.hangar.fighters, FR.hangar.capacity)
	if c.fr_hangar_info ~= summary then
		c.fr_hangar_info = summary
		for j, pos in ipairs(FR.COMMS_POSITIONS) do
			c:addCustomInfo(pos, "fr_hangar_info_" .. pos, summary, 59)
		end
	end
end

--------------------------------------------------------------------------
--	Information buttons on every player ship
--------------------------------------------------------------------------
function FR.addInfoButtons(p)
	for i, pos in ipairs(FR.COMMS_POSITIONS) do
		p:addCustomButton(pos, "fr_info_contracts_" .. pos, "Contracts", function()
			p:addCustomMessage(pos, "fr_contracts_msg_" .. pos, FR.contractSummary ~= nil and FR.contractSummary() or "No contracts.")
		end, 50)
		p:addCustomButton(pos, "fr_info_standing_" .. pos, "Standings", function()
			p:addCustomMessage(pos, "fr_standing_msg_" .. pos, FR.standingSummary())
		end, 51)
		if FR.addSaveButtons ~= nil then
			FR.addSaveButtons(p, pos)
		end
	end
end
function FR.standingSummary()
	local lines = {string.format("Credits: %d", FR.credits())}
	for i, k in ipairs(FR.STANDING_KEYS) do
		table.insert(lines, FR.standingText(k))
	end
	table.insert(lines, string.format("Hangar: %d/%d fighters", #FR.hangar.fighters, FR.hangar.capacity))
	if FR.bountyText ~= nil then
		table.insert(lines, FR.bountyText())
		local done = 0
		for k, v in pairs(FR.most_wanted_done or {}) do
			if v then
				done = done + 1
			end
		end
		table.insert(lines, string.format("Most Wanted claimed: %d/%d", done, #FR.MOST_WANTED))
	end
	return table.concat(lines, "\n")
end
