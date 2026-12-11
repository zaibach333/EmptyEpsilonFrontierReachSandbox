--	Frontier Reach - contracts (sandbox jobs)
--
--	Each station has a job board that refreshes every few minutes. Which jobs
--	appear depends on the station's faction. Accepting needs at least Neutral
--	standing with that faction (Unfriendly factions only offer menial work).
--
--	Kinds: delivery, smuggling, escort, mining (protect the drill), bounty,
--	rescue (sometimes salvage), patrol, raid (outlaw work against the Combine).

FR.contracts = {}		--active contracts
FR.boards = {}			--station key -> {generated = time, offers = {}}
FR.MAX_ACTIVE = 3
FR.contract_id = 0
FR.CT = {}				--handlers by kind
FR.perks = FR.perks or {}

FR.BOARD_KINDS = {
	free =		{"delivery", "delivery", "escort", "rescue"},
	homestead =	{"delivery", "escort", "mining", "mining", "rescue"},
	combine =	{"delivery", "escort", "mining", "bounty"},
	marshals =	{"bounty", "bounty", "patrol", "rescue", "delivery"},
	devils =	{"smuggling", "smuggling", "raid", "delivery"},
	redjacks =	{"raid", "smuggling"},
}
FR.SHADY_STATIONS = {gasworks = true, whistle = true, lastchance = true}
FR.CARGO_NAMES = {"medical supplies", "machine parts", "seed stock", "mail sacks", "water filters", "drill bits", "hydroponic gel", "reactor coolant"}
FR.WANTED_NAMES = {"'Snake-Eye' Carver", "Dutch Morrow", "'Gentleman' Ike Pell", "Mad Annie Coyle", "Black Bart Szabo", "Rattler Vance", "Kid Halloran", "'Two-Gun' Teo Ruiz"}

--------------------------------------------------------------------------
--	Lifecycle
--------------------------------------------------------------------------
local function newContract(kind, giver, fields)
	FR.contract_id = FR.contract_id + 1
	fields.id = FR.contract_id
	fields.kind = kind
	fields.giver = giver
	fields.faction = giver.fr_faction
	fields.state = "offered"
	fields.offered_at = FR.now()
	fields.rep = fields.rep or {}
	if fields.rep[giver.fr_faction] == nil and FR.standing[giver.fr_faction] ~= nil then
		fields.rep[giver.fr_faction] = 5
	end
	return fields
end
local function addRep(c, key, amount)
	if FR.standing[key] ~= nil then
		c.rep[key] = (c.rep[key] or 0) + amount
	end
end
function FR.distU(a, b)
	return distance(a, b) / 1000
end

function FR.boardFor(station)
	local key = station.fr_key or station:getCallSign()
	local b = FR.boards[key]
	local now = FR.now()
	if b == nil or now - b.generated > 420 then
		b = {generated = now, offers = {}}
		FR.boards[key] = b
		local kinds = {}
		for i, k in ipairs(FR.BOARD_KINDS[station.fr_faction] or FR.BOARD_KINDS.free) do
			table.insert(kinds, k)
		end
		if FR.SHADY_STATIONS[key] then
			table.insert(kinds, "smuggling")
		end
		local count = math.random(2, 3)
		for i = 1, count do
			local kind = FR.pick(kinds)
			local ok, c = pcall(FR.CT[kind].gen, station)
			if ok and c ~= nil then
				table.insert(b.offers, c)
			elseif not ok then
				print("[Frontier] contract generation error (" .. kind .. "): " .. tostring(c))
			end
		end
	end
	--	Drop offers that have been taken
	for i = #b.offers, 1, -1 do
		if b.offers[i].state ~= "offered" then
			table.remove(b.offers, i)
		end
	end
	return b.offers
end

function FR.activeOfKind(kind)
	for i, c in ipairs(FR.contracts) do
		if c.kind == kind then
			return c
		end
	end
	return nil
end

--	Returns ok, message
function FR.acceptContract(c, p)
	if c.state ~= "offered" then
		return false, "That job has already been taken."
	end
	if #FR.contracts >= FR.MAX_ACTIVE then
		return false, string.format("You already have %d contracts. Finish or abandon one first.", FR.MAX_ACTIVE)
	end
	p = FR.carrier or p
	local ok, msg = FR.CT[c.kind].accept(c, p)
	if not ok then
		return false, msg
	end
	c.state = "active"
	c.accepted_at = FR.now()
	if c.duration ~= nil then
		c.deadline = FR.now() + c.duration * FR.timer.mult
	end
	table.insert(FR.contracts, c)
	FR.log("Contract accepted: " .. c.title, "Green")
	return true, msg or c.brief
end
local function removeActive(c)
	for i, a in ipairs(FR.contracts) do
		if a == c then
			table.remove(FR.contracts, i)
			return
		end
	end
end
function FR.completeContract(c, text, reward_mult)
	if c.state ~= "active" then
		return
	end
	c.state = "done"
	local reward = math.floor(c.reward * (reward_mult or 1))
	FR.addCredits(reward, c.title)
	for k, v in pairs(c.rep) do
		FR.changeStanding(k, v, "contract completed")
	end
	FR.stats.contracts_done = (FR.stats.contracts_done or 0) + 1
	local said = FR.sayQ("contract_paid", "Job's done and the credits are yours.", {faction = c.faction, ambient = true})
	FR.popup(string.format("Contract complete: %s\n%s: %s\n%s\nPaid %d credits.", c.title,
		FR.valid(c.giver) and c.giver:getCallSign() or "Dispatch", said, text or "", reward), "Green")
	if FR.CT[c.kind].cleanup ~= nil then
		FR.safe(FR.CT[c.kind].cleanup, c, true)
	end
	removeActive(c)
	if c.on_complete ~= nil then
		FR.safe(c.on_complete, c)
	end
	FR.saveGame("auto")
end
function FR.failContract(c, reason, silent)
	if c.state ~= "active" then
		return
	end
	c.state = "failed"
	if not silent then
		local penalty = c.fail_penalty or 4
		if FR.standing[c.faction] ~= nil then
			FR.changeStanding(c.faction, -penalty, "contract failed")
		end
		FR.stats.contracts_failed = (FR.stats.contracts_failed or 0) + 1
		local said = FR.sayQ("contract_failed", "That job's a bust.", {faction = c.faction, ambient = true})
		FR.popup(string.format("Contract failed: %s\n%s: %s\n%s", c.title,
			FR.valid(c.giver) and c.giver:getCallSign() or "Dispatch", said, reason or ""), "Red")
	end
	if FR.CT[c.kind].cleanup ~= nil then
		FR.safe(FR.CT[c.kind].cleanup, c, false)
	end
	removeActive(c)
	if c.on_fail ~= nil then
		FR.safe(c.on_fail, c, reason)
	end
end
function FR.abortAllContracts(silent)
	local list = {}
	for i, c in ipairs(FR.contracts) do
		table.insert(list, c)
	end
	for i, c in ipairs(list) do
		FR.failContract(c, "cancelled", silent)
	end
end
function FR.updateContracts()
	local list = {}
	for i, c in ipairs(FR.contracts) do
		table.insert(list, c)
	end
	local now = FR.now()
	for i, c in ipairs(list) do
		if c.state == "active" then
			if c.deadline ~= nil and now > c.deadline then
				FR.failContract(c, "You missed the deadline.")
			else
				local ok, err = pcall(FR.CT[c.kind].update, c, now)
				if not ok then
					print("[Frontier] contract update error: " .. tostring(err))
				end
			end
		end
	end
end
function FR.contractStatus(c)
	local s = c.title
	if FR.CT[c.kind].status ~= nil then
		local ok, extra = pcall(FR.CT[c.kind].status, c)
		if ok and extra ~= nil then
			s = s .. " - " .. extra
		end
	end
	if c.deadline ~= nil then
		s = s .. string.format(" [%s left]", FR.fmtTime(c.deadline - FR.now()))
	end
	return s
end
function FR.contractSummary()
	local lines = {}
	if FR.storyStatusLine ~= nil then
		local story = FR.storyStatusLine()
		if story ~= nil then
			table.insert(lines, "STORY: " .. story)
		end
	end
	if #FR.contracts == 0 then
		table.insert(lines, "No active contracts. Check a station's dispatch office or job board.")
	end
	for i, c in ipairs(FR.contracts) do
		table.insert(lines, string.format("%d. %s", i, FR.contractStatus(c)))
	end
	for i, text in ipairs(FR.openCalls ~= nil and FR.openCalls() or {}) do
		table.insert(lines, text)
	end
	return table.concat(lines, "\n")
end
--	Waypoints placed by the script (missions/contracts) are remembered so saves
--	skip them: those missions don't survive a load, so their markers would be stale.
FR.script_waypoints = FR.script_waypoints or {}
function FR.waypointKey(x, y)
	return string.format("%d:%d", math.floor(x + 0.5), math.floor(y + 0.5))
end
function FR.setWaypoint(x, y)
	local p = FR.carrier
	if FR.valid(p) then
		FR.script_waypoints[FR.waypointKey(x, y)] = true
		pcall(function() p:commandAddWaypoint(x, y) end)
	end
end
--	Hand an escorted/hired ship back to normal traffic so it despawns later
local function releaseShip(ship, dest)
	if FR.valid(ship) then
		ship.fr_comms = nil
		ship.fr_contract = nil
		if FR.valid(dest) then
			ship:orderDock(dest)
			ship.fr_dest = dest
			table.insert(FR.traffic, ship)
		else
			ship:destroy()
		end
	end
end
local INFO_POSITIONS = {"Relay", "Operations", "Single", "CommsOnly", "AltRelay", "Helms"}
local function clearInfo(c, name)
	for i, p in ipairs(FR.players()) do
		for j, pos in ipairs(INFO_POSITIONS) do
			p:removeCustom(name .. "_" .. pos)
		end
	end
end
local function showInfo(name, text)
	for i, p in ipairs(FR.players()) do
		for j, pos in ipairs(INFO_POSITIONS) do
			p:addCustomInfo(pos, name .. "_" .. pos, text, 40)
		end
	end
end
FR.showInfo = showInfo
FR.clearInfo = clearInfo

--	Register a display name for a custom cargo key
function FR.registerGood(key, label)
	if good_desc == nil and initializeGoodDescription ~= nil then
		initializeGoodDescription()
	end
	if good_desc ~= nil then
		good_desc[key] = label
	end
end

--------------------------------------------------------------------------
--	Customs: docking at a Marshal station with contraband
--------------------------------------------------------------------------
function FR.customsCheck(p, station)
	if FR.contrabandCount(p) <= 0 then
		return
	end
	if station.fr_faction ~= "marshals" then
		return
	end
	if p.fr_customs_station == station and FR.now() - (p.fr_customs_time or 0) < 600 then
		return
	end
	p.fr_customs_station = station
	p.fr_customs_time = FR.now()
	local smuggle = FR.activeOfKind("smuggling")
	if smuggle ~= nil and smuggle.dest == station then
		return	--the contact on the inside waves you through
	end
	local search = FR.sayQ("customs_search", "Customs. Stand by for a look at your hold.")
	local find_chance = FR.perks.hidden_hold and 25 or 60
	if FR.chance(find_chance) then
		FR.log(station:getCallSign() .. " customs: " .. search, "Orange")
		FR.seizeContraband(p, station:getCallSign() .. " customs")
	else
		FR.log(string.format("%s customs: %s ... %s (They gave your hold a quick look and waved you through.)", station:getCallSign(),
			search, FR.sayQ("customs_clear", "Customs is satisfied. You're waved through.")), "Cyan")
	end
end
--	Returns what the officer says, in quotes
function FR.seizeContraband(p, who)
	local qty = FR.contrabandCount(p)
	FR.addGoods(p, "contraband", -qty)
	local fine = math.min(FR.credits(), 25 * qty)
	if fine > 0 then
		FR.addCredits(-fine, "smuggling fine")
	end
	FR.changeStanding("marshals", -6, "caught with contraband")
	local said = FR.sayQ("marshal_caught", "Well, well. Contraband. You'll be paying a fine.", {faction = "marshals"})
	if FR.crimeBounty ~= nil then
		FR.crimeBounty(25, "smuggling", 40)
	end
	FR.popup(string.format("%s: %s\nThey found %d crates of contraband and confiscated them. Fine: %d credits.", who, said, qty, fine), "Red")
	return said
end

--------------------------------------------------------------------------
--	DELIVERY
--------------------------------------------------------------------------
FR.CT.delivery = {
	gen = function(station)
		local dest = FR.randomStationExcept(FR.lawfulStations(), station)
		local p = FR.mainShip()
		if dest == nil or (p ~= nil and dest:isEnemy(p)) then
			return nil
		end
		local d = FR.distU(station, dest)
		local qty = math.random(2, 4)
		local cargo = FR.pick(FR.CARGO_NAMES)
		local c = newContract("delivery", station, {
			title = string.format("Haul %s to %s", cargo, dest:getCallSign()),
			dest = dest, qty = qty, cargo = cargo,
			reward = math.floor(25 + d * 1.1 + qty * 6),
			duration = 300 + d * 8,
			ambush = FR.chance(35),
		})
		addRep(c, dest.fr_faction, 2)
		c.brief = string.format("Haul %d crates of %s to %s in %s. Needs %d cargo space. Pays %d credits.", qty, cargo, dest:getCallSign(), FR.sector(dest), qty, c.reward)
		return c
	end,
	accept = function(c, p)
		FR.recountCargo(p)
		if p.cargo < c.qty then
			return false, string.format("You need %d free cargo space; you have %d.", c.qty, p.cargo)
		end
		c.good = "crates_" .. c.id
		FR.registerGood(c.good, c.cargo .. " (for " .. c.dest:getCallSign() .. ")")
		FR.addGoods(p, c.good, c.qty)
		local x, y = c.dest:getPosition()
		FR.setWaypoint(x, y)
		return true, c.brief .. " Crates are loaded."
	end,
	update = function(c, now)
		local p = FR.carrier
		if not FR.valid(c.dest) then
			FR.failContract(c, "The destination is gone.", true)
			return
		end
		if FR.goodsCount(p, c.good) < c.qty then
			FR.failContract(c, "The cargo was sold, dumped or lost.")
			return
		end
		if p:isDocked(c.dest) then
			FR.addGoods(p, c.good, -c.qty)
			FR.completeContract(c, "Delivered to " .. c.dest:getCallSign() .. ".")
			return
		end
		if c.ambush and not c.ambushed then
			local total = distance(c.giver, c.dest)
			local _st, near = FR.nearestStation(p)
			if distance(p, c.dest) < total * 0.65 and near > 9000 then
				c.ambushed = true
				FR.spawnTollGroup(FR.chance(50) and "outlaws" or "redjacks", p, 0.7)
			end
		end
	end,
	cleanup = function(c, success)
		if c.good ~= nil and FR.valid(FR.carrier) then
			local left = FR.goodsCount(FR.carrier, c.good)
			if left > 0 then
				FR.addGoods(FR.carrier, c.good, -left)
			end
		end
	end,
	status = function(c)
		return "dock at " .. c.dest:getCallSign() .. " (" .. FR.sector(c.dest) .. ")"
	end,
}

--------------------------------------------------------------------------
--	SMUGGLING
--------------------------------------------------------------------------
FR.CT.smuggling = {
	gen = function(station)
		local options = FR.lawfulStations()
		local dest = FR.randomStationExcept(options, station)
		if dest == nil then
			return nil
		end
		local d = FR.distU(station, dest)
		local qty = math.random(2, 3)
		local goods = {"unregistered rifles", "Kraylor spice", "stolen ore permits", "untaxed whiskey", "black-box data cores"}
		local what = FR.pick(goods)
		local c = newContract("smuggling", station, {
			title = string.format("Run %s to %s", what, dest:getCallSign()),
			dest = dest, qty = qty, what = what,
			reward = math.floor(70 + d * 1.6 + (dest.fr_faction == "marshals" and 60 or 0)),
			duration = 360 + d * 8,
			fail_penalty = 6,
		})
		if station.fr_faction ~= "devils" then
			addRep(c, "devils", 4)
		end
		c.brief = string.format("Quiet job. Carry %d crates of %s to my contact at %s (%s). Marshal patrols inspect ships near their routes, and customs at Marshal stations can search your hold. Pays %d credits, no questions.", qty, what, dest:getCallSign(), FR.sector(dest), c.reward)
		return c
	end,
	accept = function(c, p)
		if FR.activeOfKind("smuggling") ~= nil then
			return false, "One load of hot cargo at a time, friend."
		end
		FR.recountCargo(p)
		if p.cargo < c.qty then
			return false, string.format("You need %d free cargo space; you have %d.", c.qty, p.cargo)
		end
		FR.registerGood("contraband", "sealed crates (contraband)")
		FR.addGoods(p, "contraband", c.qty)
		local x, y = c.dest:getPosition()
		FR.setWaypoint(x, y)
		return true, c.brief .. " The crates are aboard. Try not to get scanned."
	end,
	update = function(c, now)
		local p = FR.carrier
		if FR.contrabandCount(p) < c.qty then
			FR.failContract(c, "The contraband was seized or lost.")
			return
		end
		if FR.valid(c.dest) and p:isDocked(c.dest) then
			FR.addGoods(p, "contraband", -c.qty)
			FR.stats.smuggling_runs = (FR.stats.smuggling_runs or 0) + 1
			FR.completeContract(c, "The contact unloads the crates without a word.")
		end
	end,
	cleanup = function(c, success)
		if not success and FR.valid(FR.carrier) then
			local left = math.min(c.qty, FR.contrabandCount(FR.carrier))
			if left > 0 then
				FR.addGoods(FR.carrier, "contraband", -left)
			end
		end
	end,
	status = function(c)
		return "deliver to " .. c.dest:getCallSign() .. " (" .. FR.sector(c.dest) .. ")"
	end,
}

--------------------------------------------------------------------------
--	ESCORT
--------------------------------------------------------------------------
FR.CT.escort = {
	gen = function(station)
		local dest = FR.randomStationExcept(FR.lawfulStations(), station)
		if dest == nil then
			return nil
		end
		local d = FR.distU(station, dest)
		local c = newContract("escort", station, {
			title = string.format("Escort a freighter to %s", dest:getCallSign()),
			dest = dest,
			reward = math.floor(60 + d * 1.0),
			duration = 600 + d * 12,
		})
		c.brief = string.format("A freighter at %s needs an escort to %s (%s). It'll wait for you to come within 5U. Expect trouble on the way. Pays %d credits.", station:getCallSign(), dest:getCallSign(), FR.sector(dest), c.reward)
		return c
	end,
	accept = function(c, p)
		local faction = c.giver.fr_faction
		if faction == "marshals" or faction == "devils" or faction == "redjacks" then
			faction = "free"
		end
		local x, y = c.giver:getPosition()
		x, y = FR.pointAround(x, y, 2000, 2600)
		local f = FR.spawnShip(faction, FR.pick(FR.FREIGHTERS), x, y, "escort", 4)
		f:setCallSign("Freighter " .. math.random(10, 99))
		f:orderFlyTowardsBlind(x, y)
		f.fr_contract = c
		f.fr_comms = function() return FR.escortComms(c) end
		c.freighter = f
		c.phase = "waiting"
		c.total = distance(c.giver, c.dest)
		c.ambush_points = {random(0.25, 0.4)}
		if FR.chance(40 + 20 * FR.enemy.util) then
			table.insert(c.ambush_points, random(0.6, 0.8))
		end
		c.ambush_done = {}
		FR.setWaypoint(x, y)
		return true, c.brief .. " Freighter " .. f:getCallSign() .. " is standing by."
	end,
	update = function(c, now)
		local f = c.freighter
		local p = FR.carrier
		if not FR.valid(f) then
			FR.failContract(c, "The freighter was destroyed.")
			return
		end
		if c.phase == "waiting" then
			for i, ps in ipairs(FR.players()) do
				if distance(ps, f) < 5000 then
					c.phase = "moving"
					f:orderDock(c.dest)
					FR.log(f:getCallSign() .. ": " .. FR.sayQ("escort_depart", "Good to see you. Heading out now. Stick close.", {ambient = true}), "Cyan")
					local x, y = c.dest:getPosition()
					FR.setWaypoint(x, y)
					break
				end
			end
		elseif c.phase ~= "waiting" and FR.arrivedAt(f, c.dest) then
			FR.completeContract(c, string.format("%s: %s\nThey made it safely to %s.", f:getCallSign(),
				FR.sayQ("escort_arrive", "We made it! Thank you, Captain!", {ambient = true}), c.dest:getCallSign()))
			return
		elseif c.phase == "moving" then
			FR.matchCarrierSpeed(f)
			local progress = 1 - distance(f, c.dest) / math.max(1, c.total)
			--	one ambush at a time, even if a jump carried you past several points
			if now >= (c.next_ambush_at or 0) then
				for i, point in ipairs(c.ambush_points) do
					if not c.ambush_done[i] and progress >= point then
						c.ambush_done[i] = true
						c.next_ambush_at = now + 60
						FR.spawnEscortAmbush(c, f)
						break
					end
				end
			end
		end
	end,
	followers = function(c)
		if c.phase ~= "moving" and c.phase ~= "holding" then
			return nil
		end
		return {{ship = c.freighter, after = function(f)
			if c.phase == "holding" then
				f:orderFlyTowardsBlind(f:getPosition())
			else
				f:orderDock(c.dest)
			end
		end}}
	end,
	cleanup = function(c, success)
		releaseShip(c.freighter, c.dest)
	end,
	status = function(c)
		if not FR.valid(c.freighter) then
			return nil
		end
		local hull = math.floor(100 * c.freighter:getHull() / math.max(1, c.freighter:getHullMax()))
		if c.phase == "waiting" then
			return string.format("meet %s near %s", c.freighter:getCallSign(), c.giver:getCallSign())
		end
		return string.format("%s hull %d%%, %s to go", c.freighter:getCallSign(), hull, string.format("%.0fU", FR.distU(c.freighter, c.dest)))
	end,
}
--------------------------------------------------------------------------
--	Tandem jumps: ships you're escorting follow the carrier's jumps.
--	A contract type (or story chapter) can define followers(c) returning
--	{{ship = s, after = function(s) ... end}, ...}; after() re-issues orders.
--------------------------------------------------------------------------
--	Escorted ships fly at (most of) the carrier's top impulse speed, so a fast
--	carrier isn't stuck crawling beside a slow freighter. Never slows them down.
FR.ESCORT_SPEED = 0.9
function FR.matchCarrierSpeed(ship)
	if not FR.valid(ship) or not FR.valid(FR.carrier) then
		return
	end
	local ok, spd = pcall(function() return FR.carrier:getImpulseMaxSpeed() end)
	if not ok or type(spd) ~= "number" then
		return
	end
	ship.fr_base_speed = ship.fr_base_speed or ship:getImpulseMaxSpeed()
	if type(ship.fr_base_speed) == "number" then
		ship:setImpulseMaxSpeed(math.max(ship.fr_base_speed, spd * FR.ESCORT_SPEED))
	end
end
FR.TANDEM_RANGE = 8000		--how close an escort must be to the carrier to follow it
FR.TANDEM_MIN_JUMP = 4000	--carrier displacement in one tick that counts as a jump
function FR.jumpFollowers()
	local out = {}
	for i, c in ipairs(FR.contracts) do
		local ct = FR.CT[c.kind]
		if c.state == "active" and ct ~= nil and ct.followers ~= nil then
			local ok, list = pcall(ct.followers, c)
			if ok and list ~= nil then
				for j, e in ipairs(list) do
					table.insert(out, e)
				end
			end
		end
	end
	if FR.mercFollowers ~= nil then
		for j, e in ipairs(FR.mercFollowers()) do
			table.insert(out, e)
		end
	end
	local a = FR.story ~= nil and FR.story.active or nil
	if a ~= nil and a.def.followers ~= nil then
		local ok, list = pcall(a.def.followers, a)
		if ok and list ~= nil then
			for j, e in ipairs(list) do
				table.insert(out, e)
			end
		end
	end
	return out
end
function FR.updateTandemJumps()
	local p = FR.carrier
	if not FR.valid(p) then
		FR.tandem_last = nil
		return
	end
	local x, y = p:getPosition()
	local last = FR.tandem_last
	FR.tandem_last = {x = x, y = y}
	if last == nil or distance(last.x, last.y, x, y) < FR.TANDEM_MIN_JUMP then
		return
	end
	local n = 0
	for i, e in ipairs(FR.jumpFollowers()) do
		local s = e.ship
		if FR.valid(s) and distance(s, last.x, last.y) <= FR.TANDEM_RANGE then
			local sx, sy = s:getPosition()
			ElectricExplosionEffect():setPosition(sx, sy):setSize(300)
			local nx, ny = FR.pointAround(x, y, 1500 + n * 400, 2500 + n * 400)
			s:setPosition(nx, ny)
			ElectricExplosionEffect():setPosition(nx, ny):setSize(300)
			if e.after ~= nil then
				FR.safe(e.after, s)
			end
			FR.log(s:getCallSign() .. " jumped in behind you.", "Cyan")
			n = n + 1
		end
	end
end

function FR.spawnEscortAmbush(c, anchor)
	local ax, ay = anchor:getPosition()
	local dx, dy = c.dest:getPosition()
	local heading = math.deg(math.atan(dy - ay, dx - ax))
	local sx, sy = vectorFromAngle(heading + random(-50, 50), random(10000, 12000))
	local faction = FR.chance(60) and "redjacks" or "outlaws"
	local ships = FR.spawnFleet(faction, ax + sx, ay + sy, FR.encounterBudget(random(0.6, 0.9)), "raider")
	local g = FR.newGroup(faction, ships, {purpose = "claim", target = FR.carrier, anchor = anchor})
	g.anchor = anchor
	g.claim_kind = "freighter"
	g.claim_text = "That freighter's ours. Pay up and it flies on. Otherwise we take it apart."
	FR.popup(string.format("%s: %s\n(Raiders closing from %s.)", anchor:getCallSign(),
		FR.sayQ("freighter_ambush", "Contacts closing on us! Help!", {ambient = true}), FR.sector(ax + sx, ay + sy)), "Orange")
	return g
end

--------------------------------------------------------------------------
--	MINING PROTECTION
--------------------------------------------------------------------------
FR.CT.mining = {
	gen = function(station)
		local best, best_d = nil, math.huge
		for i, site in ipairs(FR.mining_sites) do
			local d = distance(station, site.x, site.y)
			if d < best_d and d > 4000 then
				best, best_d = site, d
			end
		end
		if best == nil or best_d > 45000 then
			best = FR.pick(FR.mining_sites)
		end
		if best == nil then
			return nil
		end
		local waves = 3 + (FR.enemy.util >= 2 and 1 or 0)
		local raider = station.fr_faction == "combine" and "outlaws" or "redjacks"
		local c = newContract("mining", station, {
			title = string.format("Guard a drill rig at %s", FR.sector(best.x, best.y)),
			site = best, waves = waves, raider = raider,
			reward = math.floor(90 + waves * 22),
			duration = 1200,
			drill_time = 240,
		})
		c.brief = string.format("Our Prospector drill rig is headed to a rock in %s. It needs about 4 minutes of uninterrupted drilling, and the drill stops whenever raiders get close. %s have been jumping claims out there. Keep the rig alive. Pays %d credits plus a share of the ore.", FR.sector(best.x, best.y), FR.F[raider].label, c.reward)
		return c
	end,
	accept = function(c, p)
		local faction = c.giver.fr_faction
		if faction ~= "combine" and faction ~= "homestead" then
			faction = "homestead"
		end
		local x, y = c.giver:getPosition()
		x, y = FR.pointAround(x, y, 1800, 2400)
		local m = FR.spawnShip(faction, "Equipment Freighter 2", x, y, "miner", 4)
		m:setCallSign("Drill Rig " .. math.random(10, 99))
		m:setTypeName("Prospector Drill Rig")
		m:orderFlyTowardsBlind(c.site.x, c.site.y)
		m.fr_contract = c
		m.fr_comms = function() return FR.minerComms(c) end
		c.miner = m
		c.phase = "transit"
		c.progress = 0
		c.waves_sent = 0
		c.last_tick = FR.now()
		FR.setWaypoint(c.site.x, c.site.y)
		return true, c.brief .. " " .. m:getCallSign() .. " is under way."
	end,
	followers = function(c)
		if c.phase ~= "transit" then
			return nil
		end
		return {{ship = c.miner, after = function(m)
			m:orderFlyTowardsBlind(c.site.x, c.site.y)
		end}}
	end,
	update = function(c, now)
		local m = c.miner
		local dt = now - (c.last_tick or now)
		c.last_tick = now
		if not FR.valid(m) then
			FR.failContract(c, "The drill rig was destroyed.")
			return
		end
		if c.phase == "transit" then
			FR.matchCarrierSpeed(m)
			if distance(m, c.site.x, c.site.y) < 1500 then
				c.phase = "drilling"
				c.next_wave = now + 25 * FR.timer.mult
				m:orderFlyTowardsBlind(m:getPosition())
				FR.popup(m:getCallSign() .. ": " .. FR.sayQ("drill_start", "Drill's biting rock. Keep them off us.", {ambient = true}), "Cyan")
			end
		elseif c.phase == "drilling" then
			local paused = m:areEnemiesInRange(3500)
			if not paused then
				c.progress = math.min(100, c.progress + dt / c.drill_time * 100)
			end
			showInfo("fr_drill_" .. c.id, string.format("Drill: %d%%%s", math.floor(c.progress), paused and " PAUSED" or ""))
			if c.waves_sent < c.waves and now >= c.next_wave then
				c.waves_sent = c.waves_sent + 1
				c.next_wave = now + 70 * FR.timer.mult
				local mx, my = m:getPosition()
				local sx, sy = FR.pointAround(mx, my, 12000, 14000)
				local scale = 0.45 + 0.12 * c.waves_sent
				local ships = FR.spawnFleet(c.raider, sx, sy, FR.encounterBudget(scale), "raider")
				local g = FR.newGroup(c.raider, ships, {purpose = "claim", target = FR.carrier, anchor = m})
				g.anchor = m
				g.claim_kind = "rig"
				g.claim_text = "Nice rock you're drilling. Pay up and it stays yours. Otherwise it's ours."
				FR.popup(string.format("%s: %s\n(Wave %d inbound from %s.)", m:getCallSign(),
					FR.sayQ("drill_wave", "Sensors show ships inbound!", {ambient = true}), c.waves_sent, FR.sector(sx, sy)), "Orange")
			end
			if c.progress >= 100 then
				m:orderDock(c.giver)
				local ore = c.giver.fr_faction == "combine" and "tritanium" or "dilithium"
				local p = FR.carrier
				FR.recountCargo(p)
				local share = math.min(2, p.cargo)
				local extra = ""
				if share > 0 then
					FR.addGoods(p, ore, share)
					extra = string.format(" %d units of %s transferred to your hold as your share.", share, ore)
				end
				FR.stats.drills_protected = (FR.stats.drills_protected or 0) + 1
				FR.completeContract(c, string.format("%s: %s\nThe drill hit pay dirt.%s", m:getCallSign(),
					FR.sayQ("drill_done", "We hit pay dirt! Heading home.", {ambient = true}), extra))
			end
		end
	end,
	cleanup = function(c, success)
		clearInfo(c, "fr_drill_" .. c.id)
		releaseShip(c.miner, c.giver)
	end,
	status = function(c)
		if c.phase == "transit" then
			return "rig travelling to " .. FR.sector(c.site.x, c.site.y)
		end
		return string.format("drilling %d%%", math.floor(c.progress or 0))
	end,
}

--------------------------------------------------------------------------
--	BOUNTY
--------------------------------------------------------------------------
FR.CT.bounty = {
	gen = function(station)
		local spot = FR.pick(FR.wild_spots)
		local faction = FR.chance(60) and "redjacks" or "outlaws"
		local name = FR.pick(FR.WANTED_NAMES)
		local est = FR.encounterBudget(0.9)
		local c = newContract("bounty", station, {
			title = "Wanted: " .. name,
			spot = spot, wanted = name, target_faction = faction,
			reward = math.floor(60 + est * 1.6),
			duration = 1500,
		})
		if station.fr_faction ~= "marshals" then
			addRep(c, "marshals", 4)
		end
		c.brief = string.format("WANTED, dead or alive: %s, %s. Last seen holed up around %s (%s) with a few guns. Dead pays %d credits; alive pays half again.", name, FR.F[faction].label, spot.name, FR.sector(spot.x, spot.y), c.reward)
		return c
	end,
	accept = function(c, p)
		local ships = FR.spawnFleet(c.target_faction, c.spot.x, c.spot.y, FR.encounterBudget(0.9), "bounty")
		local leader = ships[1]
		leader:setCallSign(c.wanted)
		leader.fr_wanted = c
		leader.fr_on_destroyed = function(s, instigator)
			FR.completeContract(c, c.wanted .. " is dead. The Marshals pay the bounty.")
		end
		local g = FR.newGroup(c.target_faction, ships, {purpose = "bounty", state = "guard", target = FR.carrier})
		g.demand = math.floor(c.reward * 0.8)
		c.group = g
		c.target = leader
		FR.setWaypoint(c.spot.x, c.spot.y)
		return true, c.brief
	end,
	update = function(c, now)
		if not FR.valid(c.target) and c.state == "active" then
			--	Removed without dying in combat (captured is handled elsewhere)
			if not c.captured then
				FR.completeContract(c, "Confirmed: " .. c.wanted .. " won't trouble anyone again.")
			end
		end
	end,
	status = function(c)
		local t = c.target
		if FR.valid(t) and t.fr_prisoner ~= nil then
			local dest = t.fr_prisoner.dest
			return "in custody, take them to " .. (FR.valid(dest) and (dest:getCallSign() .. " (" .. FR.sector(dest) .. ")") or "the Marshals")
		elseif FR.valid(t) and t.fr_surrendered then
			return "surrendered in " .. FR.sector(t) .. ", hail them to take them in"
		end
		return "last seen near " .. c.spot.name .. " (" .. FR.sector(c.spot.x, c.spot.y) .. ")"
	end,
}

--------------------------------------------------------------------------
--	RESCUE (and salvage)
--------------------------------------------------------------------------
FR.SALVAGE_VISUAL = {["MP52 Hornet"] = "MU52 Hornet", ["ZX-Lindworm"] = "WX-Lindworm", ["Striker"] = "Adv. Striker"}
FR.CT.rescue = {
	gen = function(station)
		local x, y
		if FR.chance(50) then
			local spot = FR.pick(FR.wild_spots)
			x, y = FR.pointAround(spot.x, spot.y, 2000, 6000)
		else
			local sx, sy = station:getPosition()
			repeat
				x, y = FR.pointAround(sx, sy, 18000, 32000)
			until distance(x, y, 0, 0) > 14000
		end
		local d = distance(station, x, y) / 1000
		local c = newContract("rescue", station, {
			title = "Distress call in " .. FR.sector(x, y),
			x = x, y = y,
			reward = math.floor(70 + d * 0.9),
			duration = 1000,
			trap = FR.chance(25 + 5 * FR.enemy.util),
			salvage = FR.chance(40),
		})
		c.brief = string.format("We picked up a distress beacon in %s. A passenger hauler lost power out there. Get within 1.5U so they can shuttle survivors across (it takes about 25 seconds), then bring them back here. Pays %d credits.", FR.sector(x, y), c.reward)
		return c
	end,
	accept = function(c, p)
		local d = FR.spawnShip("free", "Personnel Freighter 2", c.x, c.y, "derelict", 2)
		d:setCallSign("Lifeboat " .. math.random(10, 99))
		d:setHull(d:getHullMax() * 0.3)
		d:setSystemHealth("impulse", -0.8)
		d:setSystemHealth("warp", -1)
		d:setSystemHealth("jumpdrive", -1)
		d:orderIdle()
		d.fr_comms = function() return FR.derelictComms(c) end
		c.derelict = d
		c.phase = "travel"
		c.transfer = 0
		c.last_tick = FR.now()
		if c.salvage then
			local tmpl = FR.pick({"MP52 Hornet", "MP52 Hornet", "ZX-Lindworm", "Striker"})
			local wx, wy = FR.pointAround(c.x, c.y, 1200, 2200)
			local w = FR.spawnShip("free", FR.SALVAGE_VISUAL[tmpl], wx, wy, "wreck", 0)
			w:setCallSign("Derelict fighter")
			w:setHull(w:getHullMax() * 0.15)
			w:setSystemHealth("impulse", -1)
			w:setSystemHealth("beamweapons", -1)
			w:orderIdle()
			w.fr_salvage_template = tmpl
			w.fr_comms = function() return FR.wreckComms(w) end
			c.wreck = w
		end
		FR.setWaypoint(c.x, c.y)
		return true, c.brief
	end,
	update = function(c, now)
		local p = FR.carrier
		local dt = now - (c.last_tick or now)
		c.last_tick = now
		if c.phase ~= "return" and not FR.valid(c.derelict) then
			FR.failContract(c, "The stranded ship was lost with all hands.")
			return
		end
		if c.phase == "travel" then
			if distance(p, c.derelict) < 7000 then
				c.phase = "transfer"
				if c.trap then
					local ships = FR.spawnFleet("outlaws", c.x + random(-6000, 6000), c.y + random(-6000, 6000), FR.encounterBudget(0.8), "raider")
					FR.newGroup("outlaws", ships, {purpose = "ambush", target = p})
					FR.popup("It's a trap! Ships powering up out of the rocks!", "Red")
				end
				if c.wreck ~= nil then
					FR.log("Sensors: there's a derelict fighter drifting near the hauler. Might be worth salvaging (hail it when within 2U).", "Cyan")
				end
			end
		elseif c.phase == "transfer" then
			if distance(p, c.derelict) < 1500 then
				c.transfer = c.transfer + dt
				showInfo("fr_rescue_" .. c.id, string.format("Survivor transfer: %d%%", math.floor(c.transfer / 25 * 100)))
				if c.transfer >= 25 then
					c.phase = "return"
					clearInfo(c, "fr_rescue_" .. c.id)
					c.derelict:destroy()
					c.derelict = nil
					FR.popup(string.format("Survivors: %s\nThey're aboard. Bring them back to %s.",
						FR.sayQ("derelict_rescued", "Everyone's aboard. Thank you.", {ambient = true}), c.giver:getCallSign()), "Green")
					local x, y = c.giver:getPosition()
					FR.setWaypoint(x, y)
				end
			end
		elseif c.phase == "return" then
			if p:isDocked(c.giver) then
				FR.stats.rescues = (FR.stats.rescues or 0) + 1
				FR.completeContract(c, "The survivors are home. Somebody's crying, the good kind.")
			end
		end
	end,
	cleanup = function(c, success)
		clearInfo(c, "fr_rescue_" .. c.id)
		if FR.valid(c.derelict) then
			c.derelict:destroy()
		end
	end,
	status = function(c)
		if c.phase == "return" then
			return "return survivors to " .. c.giver:getCallSign()
		elseif c.phase == "transfer" then
			return string.format("hold within 1.5U, transfer %d%%", math.floor(c.transfer / 25 * 100))
		end
		return "beacon in " .. FR.sector(c.x, c.y)
	end,
}

--	Ambient salvage: now and then a derelict fighter shows up somewhere
function FR.ambientSalvage()
	if FR.hangarSpace() <= 0 or FR.chance(60) then
		return
	end
	local spot = FR.pick(FR.wild_spots)
	local tmpl = FR.pick({"MP52 Hornet", "MP52 Hornet", "ZX-Lindworm", "Striker"})
	local wx, wy = FR.pointAround(spot.x, spot.y, 1000, 5000)
	local w = FR.spawnShip("free", FR.SALVAGE_VISUAL[tmpl], wx, wy, "wreck", 0)
	w:setCallSign("Derelict fighter")
	w:setHull(w:getHullMax() * 0.15)
	w:setSystemHealth("impulse", -1)
	w:orderIdle()
	w.fr_salvage_template = tmpl
	w.fr_comms = function() return FR.wreckComms(w) end
	FR.log(string.format("Prospector chatter: someone spotted a drifting fighter hull near %s (%s). Salvage rights to whoever gets there first.", spot.name, FR.sector(wx, wy)), "Cyan")
	--	Outlaws want it too
	if FR.chance(50) then
		FR.after(60, function()
			if FR.valid(w) then
				local ships = FR.spawnFleet("outlaws", wx + 3000, wy - 3000, FR.encounterBudget(0.5), "scavenger")
				FR.newGroup("outlaws", ships, {purpose = "guard", state = "guard", target = FR.carrier})
			end
		end)
	end
end

--------------------------------------------------------------------------
--	PATROL
--------------------------------------------------------------------------
FR.CT.patrol = {
	gen = function(station)
		local points = {}
		local spots = {}
		for i, s in ipairs(FR.wild_spots) do
			table.insert(spots, s)
		end
		for i = #spots, 2, -1 do
			local j = math.random(1, i)
			spots[i], spots[j] = spots[j], spots[i]
		end
		for i = 1, 3 do
			local s = spots[i]
			local x, y = FR.pointAround(s.x, s.y, 0, 4000)
			table.insert(points, {x = x, y = y, name = s.name})
		end
		local c = newContract("patrol", station, {
			title = "Patrol the outer lanes",
			points = points, index = 1,
			reward = 55 + 18 * #points,
			duration = 1500,
		})
		local names = {}
		for i, pt in ipairs(points) do
			table.insert(names, string.format("%s (%s)", pt.name, FR.sector(pt.x, pt.y)))
		end
		c.brief = string.format("We're short on deputies. Fly by %s and deal with whatever you find. Pays %d credits.", table.concat(names, ", "), c.reward)
		return c
	end,
	accept = function(c, p)
		for i, pt in ipairs(c.points) do
			FR.setWaypoint(pt.x, pt.y)
		end
		return true, c.brief
	end,
	update = function(c, now)
		local pt = c.points[c.index]
		if pt == nil then
			FR.completeContract(c, "Patrol route complete.")
			return
		end
		for i, p in ipairs(FR.players()) do
			if distance(p, pt.x, pt.y) < 3500 then
				c.index = c.index + 1
				FR.log("Patrol point " .. pt.name .. " checked.", "Green")
				if FR.chance(50) then
					FR.spawnTollGroup("outlaws", p, 0.6)
				end
				break
			end
		end
	end,
	status = function(c)
		local pt = c.points[c.index]
		if pt == nil then
			return nil
		end
		return string.format("next: %s (%s), %d/%d", pt.name, FR.sector(pt.x, pt.y), c.index - 1, #c.points)
	end,
}

--------------------------------------------------------------------------
--	RAID (outlaw work: rob a Combine ore hauler)
--------------------------------------------------------------------------
FR.CT.raid = {
	gen = function(station)
		local origin = FR.pick({FR.stations.assay, FR.stations.drillyard})
		local dest = FR.stations.prime
		if not FR.valid(origin) or not FR.valid(dest) then
			return nil
		end
		local c = newContract("raid", station, {
			title = "Lighten a Combine ore hauler",
			origin = origin, dest = dest,
			reward = 130,
			duration = 900,
			fail_penalty = 3,
		})
		if station.fr_faction == "redjacks" then
			addRep(c, "redjacks", 6)
		end
		c.brief = string.format("A Combine ore hauler leaves %s for Halvorsen Prime soon. Knock its shields down, then hail it and tell it to dump the ore. Bring us the take and you get %d credits. The Combine will not be pleased, and the Marshals call it piracy.", origin:getCallSign(), c.reward)
		return c
	end,
	accept = function(c, p)
		local x, y = c.origin:getPosition()
		x, y = FR.pointAround(x, y, 2000, 2500)
		local hauler = FR.spawnShip("combine", "Goods Freighter 4", x, y, "hauler", 6)
		hauler:setCallSign("HC Ore Hauler " .. math.random(100, 999))
		hauler:orderDock(c.dest)
		hauler.fr_comms = function() return FR.haulerComms(c) end
		hauler.fr_on_destroyed = function()
			if c.state == "active" and not c.looted then
				c.destroyed = true
			end
		end
		local escorts = FR.spawnFleet("combine", x + 600, y + 600, FR.encounterBudget(0.45), "escort", {max_count = 2})
		for i, e in ipairs(escorts) do
			e:orderFlyFormation(hauler, i * 500 - 750, -500)
		end
		local all = {hauler}
		for i, e in ipairs(escorts) do
			table.insert(all, e)
		end
		local g = FR.newGroup("combine", all, {purpose = "convoy", state = "escort"})
		g.leader = hauler
		c.hauler = hauler
		c.group = g
		FR.setWaypoint(x, y)
		return true, c.brief .. " The hauler just undocked."
	end,
	update = function(c, now)
		if c.destroyed then
			FR.completeContract(c, "The hauler's gone, ore and all. Not the job, but it hurts the Combine. Half pay.", 0.5)
			return
		end
		if c.looted then
			FR.completeContract(c, "The ore's yours. The Combine will remember this.")
			return
		end
		if FR.valid(c.hauler) and c.hauler:isDocked(c.dest) then
			FR.failContract(c, "The hauler made it to Halvorsen Prime.")
		end
	end,
	cleanup = function(c, success)
		if FR.valid(c.hauler) and not c.hauler:isEnemy(FR.carrier) then
			releaseShip(c.hauler, c.dest)
		end
	end,
	status = function(c)
		if FR.valid(c.hauler) then
			return string.format("hauler in %s, shields %d%%", FR.sector(c.hauler), math.floor(100 * c.hauler:getShieldLevel(0) / math.max(1, c.hauler:getShieldMax(0))))
		end
		return nil
	end,
}
