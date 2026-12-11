--	Frontier Reach - fleets, encounter groups and ambient life
--
--	Fleets are bought with a strength "budget". The budget comes from the
--	players' current strength (carrier + fighters + upgrades) times the
--	difficulty multiplier, so encounters scale with the crew.
--
--	A "group" is a set of ships with shared behaviour:
--		approach -> parley (they hail you) -> fight / leaving / surrendered
--	Diplomacy happens in the parley state and can also be attempted mid-fight.

FR.groups = {}
FR.group_counter = 0

--	Ship rosters: t = template, s = rough strength score
FR.ROSTERS = {
	redjacks = {
		{t = "MT52 Hornet", s = 5}, {t = "Adder MK4", s = 6}, {t = "Adder MK5", s = 7}, {t = "Adder MK6", s = 8},
		{t = "WX-Lindworm", s = 7}, {t = "Piranha F8", s = 15}, {t = "Phobos T3", s = 15}, {t = "Nirvana R5", s = 19},
		{t = "Stalker Q7", s = 25}, {t = "Fiend G4", s = 35},
	},
	outlaws = {
		{t = "MT52 Hornet", s = 5}, {t = "Adder MK3", s = 5}, {t = "Adder MK4", s = 6}, {t = "Adder MK5", s = 7},
		{t = "Piranha F8", s = 15}, {t = "Phobos T3", s = 15}, {t = "Fiend G3", s = 33},
	},
	marshals = {
		{t = "MU52 Hornet", s = 5}, {t = "Adder MK8", s = 10}, {t = "Phobos T3", s = 15}, {t = "Gunship", s = 17},
		{t = "Nirvana R5A", s = 20}, {t = "Adv. Gunship", s = 20}, {t = "Atlantis X23", s = 50},
	},
	combine = {
		{t = "Adder MK7", s = 9}, {t = "Strikeship", s = 15}, {t = "Cruiser", s = 18}, {t = "Stalker Q5", s = 22},
		{t = "Stalker R5", s = 22}, {t = "Ranus U", s = 25}, {t = "Starhammer II", s = 70},
	},
	devils = {
		{t = "MU52 Hornet", s = 5}, {t = "Adder MK5", s = 7}, {t = "Nirvana R3", s = 12}, {t = "Piranha F12", s = 15},
		{t = "Stalker R7", s = 25},
	},
	homestead = {
		{t = "Adder MK3", s = 5}, {t = "MT52 Hornet", s = 5}, {t = "Gunship", s = 17},
	},
	free = {
		{t = "Adder MK5", s = 7}, {t = "Phobos T3", s = 15}, {t = "Piranha F12", s = 15},
	},
}
FR.ROSTERS.pursuit = FR.ROSTERS.marshals
FR.ROSTERS.combinesec = FR.ROSTERS.combine
FR.ROSTERS.hunters = {
	{t = "MU52 Hornet", s = 5}, {t = "Adder MK6", s = 8}, {t = "Adder MK8", s = 10}, {t = "Phobos T3", s = 15},
	{t = "Piranha F12", s = 15}, {t = "Nirvana R5", s = 19},
}
FR.FREIGHTERS = {"Goods Freighter 2", "Goods Freighter 3", "Equipment Freighter 2", "Equipment Freighter 3",
	"Fuel Freighter 2", "Personnel Freighter 2", "Garbage Freighter 2", "Goods Freighter 1"}
FR.CALLSIGN_PREFIX = {
	redjacks = {"Red Jack", "Jackal", "Corsair", "Marauder", "Reaver"},
	outlaws = {"Bandit", "Raider", "Scavenger", "Claim Jumper", "Wrecker"},
	marshals = {"RM Cutter", "RM Patrol", "RM Frigate", "RM Corvette"},
	pursuit = {"RM Interceptor", "RM Pursuit", "RM Cutter"},
	combine = {"HC Security", "HC Enforcer", "HC Warden"},
	combinesec = {"HC Security", "HC Enforcer", "HC Warden", "HC Strike"},
	hunters = {"Tracker", "Bloodhound", "Regulator", "Manhunter", "Seeker"},
	devils = {"Dust Devil", "Ion Storm", "Solar Flare", "Sidewinder"},
	homestead = {"Militia Gunship", "Homeguard", "Picket"},
	free = {"Freelancer", "Free Trader", "Courier"},
}
FR.callsign_counter = 100

function FR.callsign(faction_key)
	FR.callsign_counter = FR.callsign_counter + math.random(1, 9)
	local prefix = FR.pick(FR.CALLSIGN_PREFIX[faction_key] or {"Ship"})
	return string.format("%s %d", prefix, FR.callsign_counter)
end

--	Spawn one ship
function FR.spawnShip(faction_key, template, x, y, role, strength)
	local ship = CpuShip():setFaction(FR.F[faction_key].name):setTemplate(template)
	ship:setPosition(x, y):setCallSign(FR.callsign(faction_key))
	ship:setCommsScript(""):setCommsFunction(FR.shipComms)
	ship.fr_strength = strength or 10
	FR.registerShip(ship, faction_key, role)
	return ship
end

--	Spawn a fleet worth roughly `budget` strength. Returns array of ships.
function FR.spawnFleet(faction_key, x, y, budget, role, opts)
	opts = opts or {}
	local roster = FR.ROSTERS[opts.roster or faction_key] or FR.ROSTERS.outlaws
	local ships = {}
	local remaining = budget
	local max_single = opts.max_single or math.max(budget * 0.6, 8)
	local max_count = opts.max_count or 8
	local cheapest = math.huge
	for i, entry in ipairs(roster) do
		cheapest = math.min(cheapest, entry.s)
	end
	repeat
		local options = {}
		for i, entry in ipairs(roster) do
			if entry.s <= remaining and entry.s <= max_single then
				table.insert(options, entry)
			end
		end
		if #options == 0 then
			break
		end
		--	Lean toward bigger ships: pick the best of two random draws
		local a, b = FR.pick(options), FR.pick(options)
		local entry = a.s >= b.s and a or b
		local sx, sy = FR.pointAround(x, y, 0, 600 + #ships * 350)
		local ship = FR.spawnShip(faction_key, entry.t, sx, sy, role, entry.s)
		table.insert(ships, ship)
		remaining = remaining - entry.s
	until remaining < cheapest or #ships >= max_count
	if #ships == 0 then
		local entry = roster[1]
		table.insert(ships, FR.spawnShip(faction_key, entry.t, x, y, role, entry.s))
	end
	--	Strongest ship leads
	table.sort(ships, function(m, n) return (m.fr_strength or 0) > (n.fr_strength or 0) end)
	return ships
end

--	Standard encounter budget against the players
function FR.encounterBudget(scale)
	return FR.playerPower() * FR.enemy.mult * (scale or 1)
end

--------------------------------------------------------------------------
--	Groups
--------------------------------------------------------------------------
--	opts: purpose ("toll", "raid", "inspection", "ambush", "guard", "hunt"),
--	      target (player ship or station), demand (credits), on_resolved(group, result)
function FR.newGroup(faction_key, ships, opts)
	FR.group_counter = FR.group_counter + 1
	local g = {
		id = FR.group_counter,
		faction = faction_key,
		ships = ships,
		leader = ships[1],
		state = opts.state or "approach",
		purpose = opts.purpose or "toll",
		target = opts.target,
		demand = opts.demand,
		started = FR.now(),
		bluffed = false,
		negotiated = false,
		threatened = false,
		opts = opts,
		total_strength = 0,
	}
	for i, s in ipairs(ships) do
		s.fr_group = g
		g.total_strength = g.total_strength + (s.fr_strength or 10)
	end
	if g.demand == nil then
		g.demand = math.floor(g.total_strength * random(2.0, 3.0) + 20)
	end
	table.insert(FR.groups, g)
	FR.groupOrders(g)
	return g
end
function FR.groupShips(g)
	local list = {}
	for i, s in ipairs(g.ships) do
		if FR.valid(s) then
			table.insert(list, s)
		end
	end
	return list
end
function FR.groupStrength(g)
	local total = 0
	for i, s in ipairs(FR.groupShips(g)) do
		total = total + (s.fr_strength or 10) * (s:getHull() / math.max(1, s:getHullMax()))
	end
	return total
end
function FR.groupLeader(g)
	if FR.valid(g.leader) then
		return g.leader
	end
	g.leader = FR.groupShips(g)[1]
	return g.leader
end

--	Apply orders for the current state
function FR.groupOrders(g)
	local ships = FR.groupShips(g)
	local leader = FR.groupLeader(g)
	if leader == nil then
		return
	end
	if g.state == "guard" then
		for i, s in ipairs(ships) do
			s:orderStandGround()
		end
	elseif g.state == "approach" then
		local dest = FR.valid(g.anchor) and g.anchor or g.target
		if FR.valid(dest) then
			local tx, ty = dest:getPosition()
			for i, s in ipairs(ships) do
				if g.purpose == "raid" or g.purpose == "hunt" then
					s:orderFlyTowards(tx, ty)
				else
					s:orderFlyTowardsBlind(tx, ty)
				end
			end
		end
	elseif g.state == "parley" or g.state == "ceasefire" then
		for i, s in ipairs(ships) do
			local x, y = s:getPosition()
			s:orderFlyTowardsBlind(x, y)
		end
	elseif g.state == "fight" then
		for i, s in ipairs(ships) do
			if not s.fr_surrendered then
				if FR.valid(g.target) and g.target.typeName == "SpaceStation" then
					s:orderAttack(g.target)
				else
					s:orderRoaming()
				end
			end
		end
	elseif g.state == "leaving" then
		local lx, ly = leader:getPosition()
		local ax, ay = lx, ly
		local p = FR.mainShip()
		if p ~= nil then
			local px, py = p:getPosition()
			ax, ay = lx + (lx - px), ly + (ly - py)
		end
		local dx, dy = ax - lx, ay - ly
		local len = math.max(1, math.sqrt(dx * dx + dy * dy))
		local fx, fy = lx + dx / len * 40000, ly + dy / len * 40000
		for i, s in ipairs(ships) do
			if not s.fr_surrendered then
				s:orderFlyTowardsBlind(fx, fy)
			end
		end
		g.leave_time = FR.now()
	elseif g.state == "patrol" then
		--	handled by patrol logic
	elseif g.state == "escort" then
		--	handled by owner
	end
end
function FR.setGroupState(g, state)
	if g.state == state then
		return
	end
	g.state = state
	g.state_time = FR.now()
	FR.groupOrders(g)
end
--	Finish a group's business; result: "paid", "bluffed", "threatened", "fought", "wiped", "surrendered", ...
--	Deals that send a group away peacefully. While it leaves, the group flies under
--	a neutral flag so neither side's weapons keep firing on their own (player beams
--	auto-fire at a targeted enemy). Attacking it afterwards breaks the truce.
FR.TRUCE_RESULTS = {paid = true, bribed = true, friends = true, threatened = true, bluffed = true, cargo = true, deal = true, turnin = true}
FR.TRUCE_GRACE = 8	--seconds of forgiveness for shots and missiles already in flight
function FR.groupTruce(g)
	g.truce = true
	g.truce_time = FR.now()
	for i, s in ipairs(FR.groupShips(g)) do
		if not s.fr_surrendered then
			s:setFaction(FR.F.free.name)
		end
	end
end
function FR.breakTruce(g)
	g.truce = false
	for i, s in ipairs(FR.groupShips(g)) do
		if not s.fr_surrendered and FR.F[s.fr_faction or g.faction] ~= nil then
			s:setFaction(FR.F[s.fr_faction or g.faction].name)
		end
	end
	FR.taunt(g, "Double-crossing us? Light 'em up!", "truce_broken")
	g.fought_back = true
	FR.setGroupState(g, "fight")
end
function FR.resolveGroup(g, result, next_state)
	g.result = result
	if next_state == "leaving" and FR.TRUCE_RESULTS[result] and not g.truce then
		FR.groupTruce(g)
	end
	if next_state ~= nil then
		FR.setGroupState(g, next_state)
	end
	--	Talks that end in a fight settle nothing yet: wait for how the fight ends
	if g.opts.on_resolved ~= nil and not g.resolved_called and next_state ~= "fight" then
		g.resolved_called = true
		FR.safe(g.opts.on_resolved, g, result)
	end
end

--	Hooks called from FR.registerShip handlers
function FR.groupDamaged(g, ship, instigator)
	if not FR.isPlayerSide(instigator) then
		return
	end
	if g.state == "ceasefire" then
		FR.ceasefireDamaged(g)
		return
	end
	if g.truce then
		if FR.now() - (g.truce_time or 0) > FR.TRUCE_GRACE then
			FR.breakTruce(g)
		end
		return
	end
	g.player_engaged = true
	if not ship:isEnemy(instigator) and not ship.fr_surrendered then
		--	A non-hostile group was attacked by the players
		if g.faction == "marshals" then
			FR.convertGroup(g, "pursuit")
			g.purpose = "pursuit"
			FR.taunt(g, "Officer under fire! Engaging!", "marshal_pursuit")
			FR.setGroupState(g, "fight")
		elseif g.faction == "combine" then
			FR.convertGroup(g, "combinesec")
			FR.taunt(g, "Hostile action against Combine property. Weapons free.", "combine_retaliate")
			FR.setGroupState(g, "fight")
		elseif g.state ~= "leaving" then
			FR.taunt(g, "We're under attack! Get us out of here!", "civ_attacked")
			FR.setGroupState(g, "leaving")
		end
		return
	end
	if g.state == "approach" or g.state == "parley" or g.state == "patrol" or g.state == "guard" then
		if ship:isEnemy(instigator) then
			FR.setGroupState(g, "fight")
		end
	elseif g.state == "leaving" and ship:isEnemy(instigator) and not g.fought_back then
		g.fought_back = true
		FR.setGroupState(g, "fight")
	end
end
function FR.groupShipLost(g, ship, instigator)
	if #FR.groupShips(g) == 0 then
		FR.resolveGroup(g, "wiped")
		g.done = true
	end
end

--	Main per-second update for all groups
function FR.updateGroups()
	local now = FR.now()
	for i = #FR.groups, 1, -1 do
		local g = FR.groups[i]
		local ships = FR.groupShips(g)
		if #ships == 0 or g.done then
			if not g.resolved_called then
				FR.resolveGroup(g, "wiped")
			end
			table.remove(FR.groups, i)
		else
			FR.safe(FR.updateGroup, g, ships, now)
		end
	end
end

function FR.updateGroup(g, ships, now)
	local leader = FR.groupLeader(g)
	if g.state == "approach" then
		if not FR.valid(g.target) then
			g.target = FR.mainShip()
		end
		if g.target == nil then
			return
		end
		if g.next_order == nil or now > g.next_order then
			g.next_order = now + 4
			FR.groupOrders(g)
		end
		local d = distance(leader, g.target)
		if FR.valid(g.anchor) then
			d = distance(leader, g.anchor)
		end
		if g.purpose == "raid" or g.purpose == "hunt" or g.purpose == "ambush" then
			if d < 7000 then
				FR.setGroupState(g, "fight")
			end
		elseif d < (FR.valid(g.anchor) and 7000 or 5500) then
			FR.setGroupState(g, "parley")
			g.parley_deadline = now + 45 * FR.timer.mult
			g.next_hail = now
		end
		if now - g.started > 420 then
			--	Never caught up; give up quietly
			FR.resolveGroup(g, "lost", "leaving")
		end
	elseif g.state == "guard" then
		--	Hideouts: hail the first player ship that comes close
		for i, p in ipairs(FR.players()) do
			if distance(leader, p) < 6500 then
				g.target = p
				FR.setGroupState(g, "parley")
				g.parley_deadline = now + 40 * FR.timer.mult
				g.next_hail = now
				break
			end
		end
	elseif g.state == "parley" then
		if not g.hail_connected and now >= (g.next_hail or 0) then
			g.next_hail = now + 4
			local target = g.target
			if target ~= nil and target.typeName == "PlayerSpaceship" and FR.valid(target) then
				if leader:openCommsTo(target) then
					g.hail_connected = true
				end
			end
		end
		if now > (g.parley_deadline or now) then
			if g.purpose == "inspection" then
				FR.inspectionEvaded(g)
			else
				FR.taunt(g, "Time's up.", "parley_timeout")
				FR.resolveGroup(g, "refused", "fight")
			end
		end
		--	Players running away from an inspection
		if g.purpose == "inspection" and FR.valid(g.target) and distance(leader, g.target) > 9000 then
			FR.inspectionEvaded(g)
		end
	elseif g.state == "fight" then
		if g.next_order == nil or now > g.next_order then
			g.next_order = now + 10
			FR.groupOrders(g)
		end
		--	Battered groups may give up on their own
		if not g.surrender_offered and g.purpose ~= "inspection" then
			local frac = FR.groupStrength(g) / math.max(1, g.total_strength)
			if frac < 0.35 and g.player_engaged then
				g.surrender_offered = true
				if FR.chance(40 * FR.enemy.surrender) then
					FR.groupSurrender(g)
				end
			end
		end
		--	Mid-battle ceasefire offers
		if g.state == "fight" and FR.battleHailCheck ~= nil then
			FR.battleHailCheck(g, now)
		end
		--	Raids give up after a while
		if g.purpose == "raid" and now - (g.state_time or now) > 300 then
			FR.resolveGroup(g, "raid_over", "leaving")
		end
		if g.purpose == "pursuit" and now - (g.state_time or now) > 180 then
			FR.endPursuit(g)
		end
	elseif g.state == "leaving" then
		local far = true
		for i, p in ipairs(FR.players()) do
			for j, s in ipairs(ships) do
				if distance(p, s) < 20000 then
					far = false
				end
			end
		end
		if far or now - (g.leave_time or now) > 150 then
			for j, s in ipairs(ships) do
				if not s.fr_surrendered then
					s:destroy()
				end
			end
			g.done = true
		end
	elseif g.state == "ceasefire" then
		FR.updateCeasefire(g, now)
	elseif g.state == "patrol" then
		FR.updatePatrol(g, ships, now)
	elseif g.state == "surrendered" then
		--	Unclaimed prisoners slip away once nobody is watching
		if now - (g.state_time or now) > 300 then
			local watched = false
			for i, p in ipairs(FR.players()) do
				for j, s in ipairs(ships) do
					if distance(p, s) < 20000 then
						watched = true
					end
				end
			end
			if not watched then
				for j, s in ipairs(ships) do
					s:destroy()
				end
				g.done = true
			end
		end
	end
end

--	group (optional): a voice group; its spoken words replace text
function FR.taunt(g, text, group)
	local leader = FR.groupLeader(g)
	if leader == nil then
		return
	end
	if group ~= nil then
		text = FR.say(group, text, {faction = g.faction, ambient = true})
	end
	FR.log(string.format("%s: \"%s\"", leader:getCallSign(), text), "Red")
end

--	Whole group surrenders: ships stop and await boarding. Returns what the
--	leader says (quoted). in_comms: the player is talking to them, so the
--	words go on the comms screen and the popup only gives the instructions.
--	quiet: the caller shows (and speaks) its own surrender line instead.
function FR.groupSurrender(g, in_comms, quiet)
	for i, s in ipairs(FR.groupShips(g)) do
		FR.shipSurrender(s)
	end
	local leader = FR.groupLeader(g)
	local said = FR.sayQ("pirate_surrender", "We yield! Hold your fire!", {faction = g.faction, ambient = not in_comms, quiet = quiet})
	local cs = leader ~= nil and leader:getCallSign() or "The enemy"
	if in_comms then
		FR.popup(string.format("%s has surrendered.\nHail them to take prisoners or let them go.", cs), "Magenta")
	else
		FR.popup(string.format("%s broadcasts: %s\nHail them to take prisoners or let them go.", cs, said), "Magenta")
	end
	FR.resolveGroup(g, "surrendered")
	g.state = "surrendered"
	g.state_time = FR.now()
	return said
end
--	Once a wanted target has given up, their warrant no longer runs out
function FR.stopWarrantClock(s)
	if s.fr_wanted ~= nil then
		s.fr_wanted.deadline = nil
	end
end
function FR.shipSurrender(s)
	if s.fr_surrendered then
		return
	end
	s.fr_surrendered = true
	FR.stopWarrantClock(s)
	s.fr_original_faction = s.fr_faction
	s:setFaction(FR.F.free.name)
	local x, y = s:getPosition()
	s:orderFlyTowardsBlind(x, y)
	s.fr_surrender_time = FR.now()
	s:setDescription(s:getDescription() .. " (surrendered)")
end

--------------------------------------------------------------------------
--	Wilderness tolls, raids and hunters
--------------------------------------------------------------------------
FR.next_wild_encounter = 0
function FR.wildernessCheck()
	if FR.suppress_ambient then
		return
	end
	local p = FR.mainShip()
	if p == nil or p:isDocked(p) then
		return
	end
	local now = FR.now()
	if now < FR.next_wild_encounter then
		return
	end
	local station, d = FR.nearestStation(p)
	if d < 18000 then
		return
	end
	if not FR.chance(35) then
		return
	end
	FR.next_wild_encounter = now + random(240, 420) * FR.timer.raid
	local faction = "outlaws"
	local px, py = p:getPosition()
	--	Red Jacks own the east and south; outlaws everywhere else
	if (px > 30000 or py > 50000) and FR.chance(70) then
		faction = "redjacks"
	end
	if FR.tier(faction ~= "outlaws" and faction or "redjacks").name == "Allied" and faction == "redjacks" then
		return
	end
	FR.spawnTollGroup(faction, p)
end

function FR.spawnTollGroup(faction, p, scale)
	local vx, vy = p:getVelocity()
	local heading = random(0, 360)
	if vx ~= nil and (math.abs(vx) + math.abs(vy)) > 10 then
		heading = math.deg(math.atan(vy, vx)) + random(-40, 40)
	end
	local px, py = p:getPosition()
	local dx, dy = vectorFromAngle(heading, random(10000, 13000))
	local ships = FR.spawnFleet(faction, px + dx, py + dy, FR.encounterBudget(scale or random(0.5, 0.85)), "pirate")
	local g = FR.newGroup(faction, ships, {purpose = "toll", target = p})
	FR.log(string.format("Long-range sensors: unidentified ships moving to intercept in %s.", FR.sector(px + dx, py + dy)), "Orange")
	return g
end

--	Red Jack raids on settlements
function FR.raidCheck()
	if FR.suppress_ambient then
		return
	end
	local targets = {}
	for i, s in ipairs(FR.station_list) do
		if FR.valid(s) and (s.fr_faction == "homestead" or s.fr_faction == "free") and not s.fr_story_lock then
			table.insert(targets, s)
		end
	end
	local target = FR.pick(targets)
	if target == nil then
		return
	end
	local tx, ty = target:getPosition()
	local sx, sy = FR.pointAround(tx, ty, 22000, 26000)
	local ships = FR.spawnFleet("redjacks", sx, sy, FR.encounterBudget(random(0.6, 1.0)), "raider")
	local g = FR.newGroup("redjacks", ships, {purpose = "raid", target = target, on_resolved = FR.raidResolved})
	g.raid_station = target
	FR.popup(string.format("OPTIONAL CALL - Marshal bulletin: %s\n\nRed Jack raiders are heading for %s in %s.\nIf you help break the raid: %d credits from the station, a bounty for each raider destroyed, and standing with the %s and the Marshals.\nIf you skip it: no penalty to you. The station may lose some of its stock.\n(Listed under Contracts until it's over.)",
		FR.sayQ("marshal_bulletin", "Raiders inbound on a station. Volunteers wanted, and there's a reward.", {faction = "marshals", ambient = true}),
		target:getCallSign(), FR.sector(target), FR.raidReward(g), FR.F[target.fr_faction].label), "Orange")
end
--	What the station pays for breaking a raid (half if the raiders still get away)
function FR.raidReward(g)
	return math.floor(100 + g.total_strength * 3)
end
--	Raids still going on, for the Contracts button
function FR.openCalls()
	local out = {}
	for i, g in ipairs(FR.groups) do
		if FR.valid(g.raid_station) and not g.resolved_called then
			table.insert(out, string.format("OPTIONAL CALL: Red Jack raid on %s in %s. Reward %d credits, no penalty for skipping it.",
				g.raid_station:getCallSign(), FR.sector(g.raid_station), FR.raidReward(g)))
		end
	end
	return out
end
--	How a raid ended: rewards if you helped, looted shelves if nobody did, and
--	either way the story goes round the stations (Local news and rumours)
FR.RAID_BEATEN = {wiped = true, surrendered = true, paid = true, cargo = true, threatened = true, bluffed = true, friends = true}
--	Only the players can talk raiders down, so these count as helping without a shot fired
FR.RAID_TALKED = {paid = true, cargo = true, threatened = true, bluffed = true, friends = true}
function FR.raidResolved(g, result)
	local station = g.raid_station
	if not FR.valid(station) then
		return
	end
	local name = station:getCallSign()
	if (g.player_engaged or FR.RAID_TALKED[result]) and FR.RAID_BEATEN[result] then
		local reward = FR.raidReward(g)
		FR.addCredits(reward)
		FR.popup(string.format("%s: The raid is broken, and we won't forget it.\n(+%d credits for answering the call.)", name, reward), "Green")
		FR.changeStanding(station.fr_faction, 6, "defended " .. name)
		FR.changeStanding("marshals", 2, "helped stop a raid", true)
		FR.addNews(string.format("%s fought off a Red Jack raid with help from the crew of the %s. Folks there are buying them drinks.", name, FR.CARRIER_NAME))
	elseif FR.RAID_BEATEN[result] then
		FR.addNews(string.format("Red Jack raiders hit %s, but the station's own guns drove them off.", name))
		FR.log(string.format("Marshal bulletin: the raid on %s is over. The station drove them off.", name), "Cyan")
	elseif result == "raid_over" then
		--	They had the run of the place: stock is looted
		local cd = station.comms_data
		local looted = false
		if cd ~= nil and cd.goods ~= nil then
			for good, data in pairs(cd.goods) do
				if (data.quantity or 0) > 0 then
					data.quantity = math.floor(data.quantity / 2)
					looted = true
				end
			end
		end
		if g.player_engaged then
			local reward = math.floor(FR.raidReward(g) / 2)
			FR.addCredits(reward)
			FR.popup(string.format("%s: They got away, but it would have been worse without you.\n(+%d credits for answering the call.)", name, reward), "Green")
			FR.addNews(string.format("%s held out against Red Jack raiders, barely. The %s's crew was there, but the raiders still got away with %s.",
				name, FR.CARRIER_NAME, looted and "half the stores" or "what they came for"))
		else
			FR.addNews(string.format("Red Jack raiders hit %s while nobody was around to help. They %s and left laughing.",
				name, looted and "cleaned out half the stores" or "shot the place up"))
		end
		FR.log(string.format("Marshal bulletin: the Red Jacks have pulled out of %s.%s", name, looted and " The station's stores were looted." or ""), "Orange")
	end
end

--	Marshals hunt the players when they're wanted
function FR.hunterCheck()
	if FR.tier("marshals").name ~= "Hostile" then
		return
	end
	local p = FR.mainShip()
	if p == nil then
		return
	end
	local px, py = p:getPosition()
	local x, y = FR.pointAround(px, py, 14000, 18000)
	local ships = FR.spawnFleet("marshals", x, y, FR.encounterBudget(random(0.7, 1.0)), "hunter")
	FR.newGroup("marshals", ships, {purpose = "hunt", target = p})
	FR.popup("Wanted bulletin: " .. FR.sayQ("marshal_posse", "There's a warrant out on that carrier. Bring them in.", {faction = "marshals", ambient = true})
		.. "\n(The Reach Marshals have posted a warrant for your crew. A posse is inbound.)", "Red")
end

--------------------------------------------------------------------------
--	Marshal patrols and contraband inspections
--------------------------------------------------------------------------
FR.PATROL_ROUTES = {
	{"fort", "bitter", "lastchance", "deadwood", "lastchance", "bitter"},
	{"fort", "mesa", "prairie", "copper", "fort"},
	{"deadwood", "prime", "assay", "drillyard", "lastchance"},
}
FR.patrols = {}
function FR.spawnPatrol(route_index)
	local route = FR.PATROL_ROUTES[route_index]
	local start = FR.stations[route[1]]
	if not FR.valid(start) then
		return
	end
	local x, y = start:getPosition()
	x, y = FR.pointAround(x, y, 2500, 3500)
	local budget = 30 + 15 * FR.enemy.util
	local ships = FR.spawnFleet("marshals", x, y, budget, "patrol", {max_count = 3, max_single = 20})
	local g = FR.newGroup("marshals", ships, {purpose = "patrol", state = "patrol"})
	g.route = route
	g.route_pos = 1
	g.route_index = route_index
	FR.patrols[route_index] = g
	FR.patrolNextWaypoint(g)
	return g
end
function FR.patrolNextWaypoint(g)
	g.route_pos = g.route_pos % #g.route + 1
	local st = FR.stations[g.route[g.route_pos]]
	local leader = FR.groupLeader(g)
	if not FR.valid(st) or leader == nil then
		return
	end
	local x, y = st:getPosition()
	g.wp_x, g.wp_y = FR.pointAround(x, y, 3000, 4500)
	leader:orderFlyTowards(g.wp_x, g.wp_y)
	local ships = FR.groupShips(g)
	for i = 2, #ships do
		ships[i]:orderFlyFormation(leader, (i - 1) * 600 - 900, 700)
	end
end
function FR.updatePatrol(g, ships, now)
	local leader = FR.groupLeader(g)
	if g.wp_x == nil then
		FR.patrolNextWaypoint(g)
		return
	end
	if distance(leader, g.wp_x, g.wp_y) < 1500 then
		FR.patrolNextWaypoint(g)
	end
	if g.next_order == nil or now > g.next_order then
		g.next_order = now + 20
		local fships = FR.groupShips(g)
		for i = 2, #fships do
			fships[i]:orderFlyFormation(leader, (i - 1) * 600 - 900, 700)
		end
		if leader:getOrder() ~= "Fly towards" then
			leader:orderFlyTowards(g.wp_x, g.wp_y)
		end
	end
	--	Contraband inspection
	if FR.tier("marshals").name == "Hostile" then
		return
	end
	for i, p in ipairs(FR.players()) do
		if distance(leader, p) < 6500 and (p.fr_next_inspection or 0) < now then
			p.fr_next_inspection = now + 300
			local carrying = FR.contrabandCount(p) > 0
			if carrying or FR.chance(8) then
				FR.startInspection(g, p)
				return
			end
		end
	end
end
function FR.patrolCheck()
	for i = 1, #FR.PATROL_ROUTES do
		local g = FR.patrols[i]
		if g == nil or g.done or #FR.groupShips(g) == 0 then
			FR.patrols[i] = nil
			if g == nil or (FR.now() - (g.died_at or 0) > 480) then
				FR.spawnPatrol(i)
			elseif g.died_at == nil then
				g.died_at = FR.now()
			end
		end
	end
end

function FR.contrabandCount(p)
	if p == nil or p.goods == nil then
		return 0
	end
	return p.goods.contraband or 0
end

function FR.startInspection(g, p)
	g.purpose = "inspection"
	g.target = p
	g.hail_connected = false
	FR.setGroupState(g, "parley")
	g.parley_deadline = FR.now() + 50 * FR.timer.mult
	g.next_hail = FR.now()
	FR.log(string.format("%s: \"%s, this is the Reach Marshals. Heave to for a routine inspection.\"", FR.groupLeader(g):getCallSign(), p:getCallSign()), "Cyan")
end
function FR.endInspection(g)
	g.purpose = "patrol"
	g.hail_connected = false
	g.state = "patrol"
	g.wp_x = nil
end
function FR.inspectionEvaded(g)
	local p = g.target
	FR.changeStanding("marshals", -8, "evaded a Marshal inspection")
	if FR.crimeBounty ~= nil then
		FR.crimeBounty(35, "fled a Marshal inspection", 70)
	end
	FR.taunt(g, "Suspect is running! All units, pursue!", "marshal_pursuit")
	--	Become a hostile pursuit squad for a few minutes
	for i, s in ipairs(FR.groupShips(g)) do
		s:setFaction(FR.F.pursuit.name)
		s.fr_faction = "pursuit"
		s.fr_fair_game = true
	end
	g.faction = "pursuit"
	g.purpose = "pursuit"
	FR.setGroupState(g, "fight")
end
--	Switch every ship in a group to another faction (e.g. marshals -> pursuit)
function FR.convertGroup(g, faction_key)
	for i, s in ipairs(FR.groupShips(g)) do
		if not s.fr_surrendered then
			s:setFaction(FR.F[faction_key].name)
			s.fr_faction = faction_key
		end
	end
	g.faction = faction_key
end
function FR.endPursuit(g)
	for i, s in ipairs(FR.groupShips(g)) do
		s:setFaction(FR.F.marshals.name)
		s.fr_faction = "marshals"
		s.fr_fair_game = false
	end
	g.faction = "marshals"
	FR.taunt(g, "Lost them. Returning to patrol.", "marshal_lost")
	FR.endInspection(g)
end

--------------------------------------------------------------------------
--	Trade traffic
--------------------------------------------------------------------------
FR.traffic = {}
FR.TRAFFIC_TARGET = 8
function FR.trafficCheck()
	for i = #FR.traffic, 1, -1 do
		local t = FR.traffic[i]
		if not FR.valid(t) then
			table.remove(FR.traffic, i)
		elseif FR.valid(t.fr_dest) and t:isDocked(t.fr_dest) then
			t.fr_docked_time = t.fr_docked_time or FR.now()
			if FR.now() - t.fr_docked_time > 60 then
				t:destroy()
				table.remove(FR.traffic, i)
			end
		end
	end
	local lawful = FR.lawfulStations()
	if #FR.traffic < FR.TRAFFIC_TARGET and #lawful > 1 then
		local origin = FR.pick(lawful)
		local dest = FR.randomStationExcept(lawful, origin)
		local faction = origin.fr_faction
		if faction == "marshals" then
			faction = "free"
		end
		local x, y = origin:getPosition()
		x, y = FR.pointAround(x, y, 1500, 2500)
		local t = FR.spawnShip(faction, FR.pick(FR.FREIGHTERS), x, y, "trader", 4)
		FR.callsign_counter = FR.callsign_counter + math.random(1, 9)
		local prefixes = {combine = "HC Ore Freighter", homestead = "Supply Tender", free = FR.pick({"Freighter", "Bulk Hauler", "Tramp Freighter", "Cargo Tug"})}
		t:setCallSign(string.format("%s %d", prefixes[faction] or "Hauler", FR.callsign_counter))
		t:orderDock(dest)
		t.fr_dest = dest
		table.insert(FR.traffic, t)
	end
end
