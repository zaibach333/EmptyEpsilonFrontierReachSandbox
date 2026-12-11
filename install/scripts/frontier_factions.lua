--	Frontier Reach - factions, standing and diplomacy bookkeeping
--
--	Standing runs from -100 to 100 per faction and is tracked by script.
--	It drives the real EmptyEpsilon faction relationship (enemy / neutral /
--	friendly), station prices (via station friendliness), contract access,
--	and how ships respond to comms.

FR.F = {}

--	Factions created by this scenario. "fallback" is a built-in faction used
--	only if this EE build refuses to create new factions.
FR.FACTION_DEFS = {
	{key = "player",	name = "Wayfarers",			color = {80, 200, 255},		fallback = "Human Navy",
		desc = "Free captains for hire. Your crew."},
	{key = "marshals",	name = "Reach Marshals",	color = {90, 140, 255},		fallback = "USN",
		label = "Reach Marshals",	start = 10,		baseline = 5,
		desc = "The law in Kessick's Reach: too few badges spread over too much sky."},
	{key = "pursuit",	name = "Marshal Pursuit",	color = {60, 90, 255},		fallback = "TSN",
		desc = "Marshal ships in active pursuit of a suspect."},
	{key = "combine",	name = "Halvorsen Combine",	color = {255, 200, 60},		fallback = "CUF",
		label = "Halvorsen Combine",	start = 0,	baseline = 0,
		desc = "The mining corporation that owns most of the Tinderbelt, and wants the rest."},
	{key = "combinesec",	name = "Combine Security",	color = {255, 150, 40},	fallback = "Ktlitans",
		desc = "Halvorsen Combine private security with orders to engage."},
	{key = "homestead",	name = "Homesteaders",		color = {120, 220, 120},	fallback = "Arlenians",
		label = "Homesteaders",		start = 20,		baseline = 15,
		desc = "Settler families working small claims and farm habitats."},
	{key = "devils",	name = "Dust Devils",		color = {210, 140, 80},		fallback = "Ghosts",
		label = "Dust Devils",		start = -10,	baseline = -10,
		desc = "Smugglers and fixers. Officially nobody; unofficially everywhere."},
	{key = "redjacks",	name = "Red Jack Gang",		color = {230, 40, 40},		fallback = "Exuari",
		label = "Red Jack Gang",	start = -55,	baseline = -60,
		desc = "The biggest pirate clan in the Reach, run by 'Red' Jack Mallory."},
	{key = "outlaws",	name = "Outlaws",			color = {170, 60, 60},		fallback = "Kraylor",
		desc = "Unaffiliated bandits and claim jumpers. Hostile to everyone."},
	{key = "hunters",	name = "Bounty Hunters",	color = {200, 200, 120},	fallback = "Kraylor",
		desc = "Licensed freelancers who collect on posted bounties. Nothing personal."},
	{key = "free",		name = "Independent",		builtin = true,
		label = "Free Traders",		start = 10,		baseline = 10,
		desc = "Independent traders, haulers and the freeport crowd."},
}
--	Factions whose standing the players can change
FR.STANDING_KEYS = {"marshals", "combine", "homestead", "devils", "redjacks", "free"}

--	How a change with one faction echoes with others (fraction of the change)
FR.RIPPLES = {
	marshals =	{devils = -0.3, redjacks = -0.2},
	devils =	{marshals = -0.25},
	redjacks =	{homestead = -0.5, marshals = -0.4, free = -0.2},
	combine =	{homestead = -0.15},
	homestead =	{redjacks = -0.2},
	free =		{},
}

--	Standing tiers. relation is the EE relationship applied for that tier.
FR.TIERS = {
	{min = 60,		name = "Allied",		relation = "friendly"},
	{min = 25,		name = "Friendly",		relation = "friendly"},
	{min = -15,		name = "Neutral",		relation = "neutral"},
	{min = -50,		name = "Unfriendly",	relation = "neutral"},
	{min = -101,	name = "Hostile",		relation = "enemy"},
}

function FR.createFactions()
	for i, def in ipairs(FR.FACTION_DEFS) do
		local entry = {key = def.key, name = def.name, label = def.label or def.name, def = def}
		if def.builtin then
			entry.info = getFactionInfo(def.name)
		else
			local ok, info = pcall(function()
				return FactionInfo():setName(def.name):setLocaleName(def.name)
			end)
			if ok and info ~= nil then
				entry.info = info
				pcall(function() info:setGMColor(def.color[1], def.color[2], def.color[3]) end)
				pcall(function() info:setDescription(def.desc) end)
			else
				--	Fallback: repurpose a built-in faction and rename it for display
				print("[Frontier] could not create faction " .. def.name .. ", using " .. def.fallback)
				entry.name = def.fallback
				entry.info = getFactionInfo(def.fallback)
				pcall(function() entry.info:setLocaleName(def.name) end)
			end
		end
		FR.F[def.key] = entry
	end
	--	Static relationships between NPC factions
	local function enemy(a, b)
		pcall(function() FR.F[a].info:setEnemy(FR.F[b].info) end)
	end
	local function friend(a, b)
		pcall(function() FR.F[a].info:setFriendly(FR.F[b].info) end)
	end
	for i, k in ipairs({"player", "marshals", "pursuit", "combine", "combinesec", "homestead", "free"}) do
		enemy("outlaws", k)
	end
	for i, k in ipairs({"marshals", "pursuit", "homestead", "free"}) do
		enemy("redjacks", k)
	end
	--	Note: the Red Jacks and the Combine are conspicuously NOT enemies.
	enemy("pursuit", "player")
	enemy("hunters", "player")
	enemy("combinesec", "player")
	enemy("combinesec", "homestead")
	friend("combinesec", "combine")
	friend("marshals", "homestead")
	friend("marshals", "free")
	friend("homestead", "free")
	friend("marshals", "pursuit")
	--	Standing state
	FR.standing = {}
	FR.relation_override = {}
	for i, k in ipairs(FR.STANDING_KEYS) do
		FR.standing[k] = FR.F[k].def.start or 0
	end
end

function FR.factionByName(name)
	for k, entry in pairs(FR.F) do
		if entry.name == name then
			return k
		end
	end
	return nil
end
function FR.tier(key)
	local v = FR.standing[key] or 0
	for i, t in ipairs(FR.TIERS) do
		if v >= t.min then
			return t
		end
	end
	return FR.TIERS[#FR.TIERS]
end
function FR.standingText(key)
	return string.format("%s: %s (%+d)", FR.F[key].label, FR.tier(key).name, math.floor(FR.standing[key] or 0))
end

--	Push the script standing into the actual EE relationship
function FR.applyRelation(key)
	if FR.F[key] == nil or FR.standing[key] == nil then
		return
	end
	local relation = FR.relation_override[key] or FR.tier(key).relation
	local pf = FR.F.player.info
	local other = FR.F[key].info
	pcall(function()
		if relation == "enemy" then
			pf:setEnemy(other)
		elseif relation == "friendly" then
			pf:setFriendly(other)
		else
			pf:setNeutral(other)
			other:setNeutral(pf)
		end
	end)
end
function FR.applyAllRelations()
	for i, k in ipairs(FR.STANDING_KEYS) do
		FR.applyRelation(k)
	end
end
--	Story can force a relationship regardless of standing (nil clears it)
function FR.overrideRelation(key, relation)
	FR.relation_override[key] = relation
	FR.applyRelation(key)
end

--	Change standing with ripple effects and a ship-log note.
function FR.changeStanding(key, delta, reason, no_ripple)
	if FR.standing[key] == nil or delta == 0 then
		return
	end
	local before_tier = FR.tier(key).name
	if delta < 0 then
		delta = delta * FR.diplo.loss
	else
		delta = delta * FR.diplo.gain
	end
	FR.standing[key] = FR.clamp(FR.standing[key] + delta, -100, 100)
	local shown = math.floor(delta + (delta >= 0 and 0.5 or -0.5))
	if shown ~= 0 and reason ~= nil then
		FR.log(string.format("%s %+d (%s)", FR.F[key].label, shown, reason), delta >= 0 and "Cyan" or "Orange")
	end
	if not no_ripple and FR.RIPPLES[key] ~= nil then
		for other, frac in pairs(FR.RIPPLES[key]) do
			if FR.standing[other] ~= nil then
				local d = delta * frac
				--	ripples are applied raw (the multiplier was already applied)
				FR.standing[other] = FR.clamp(FR.standing[other] + d, -100, 100)
				FR.applyRelation(other)
			end
		end
	end
	local after_tier = FR.tier(key).name
	if after_tier ~= before_tier then
		local said = FR.sayQ ~= nil and FR.sayQ(delta >= 0 and "standing_up" or "standing_down", nil, {faction = key, ambient = true}) or ""
		FR.popup(string.format("%sYour standing with the %s is now %s.", said ~= "" and (said .. "\n") or "", FR.F[key].label, after_tier), delta >= 0 and "Cyan" or "Orange")
	end
	FR.applyRelation(key)
end

--	Slow forgiveness: standing below a faction's baseline drifts back up.
function FR.standingDrift()
	for i, k in ipairs(FR.STANDING_KEYS) do
		local base = FR.F[k].def.baseline or 0
		local v = FR.standing[k]
		if v < base then
			FR.standing[k] = math.min(base, v + 0.4 * FR.diplo.drift)
			FR.applyRelation(k)
		end
	end
end

--	Price modifier from standing: 0.8 (allied) .. 1.5 (unfriendly)
function FR.priceMult(key)
	if key == nil or FR.standing[key] == nil then
		return 1
	end
	local v = FR.standing[key]
	return FR.clamp(1.15 - v / 200, 0.8, 1.5)
end

--------------------------------------------------------------------------
--	Ship registration: one place that owns onDestruction / onTakingDamage
--------------------------------------------------------------------------
--	Bounty for pirates and outlaws, roughly by ship strength
function FR.bountyFor(ship)
	local s = ship.fr_strength or 8
	return math.floor(6 + s * 0.8)
end

--	Every NPC ship the scenario spawns goes through here.
--	faction_key: key into FR.F. role: free text used by comms ("pirate", "patrol", ...)
function FR.registerShip(ship, faction_key, role)
	ship.fr_faction = faction_key
	ship.fr_role = role
	ship:onDestruction(function(self, instigator)
		FR.safe(FR.onShipDestroyed, self, instigator)
	end)
	ship:onTakingDamage(function(self, instigator)
		FR.safe(FR.onShipDamaged, self, instigator)
	end)
	return ship
end

function FR.onShipDamaged(ship, instigator)
	if ship.fr_on_damage ~= nil then
		ship.fr_on_damage(ship, instigator)
	end
	if ship.fr_group ~= nil and FR.groupDamaged ~= nil then
		FR.groupDamaged(ship.fr_group, ship, instigator)
	end
	if not FR.isPlayerSide(instigator) then
		return
	end
	--	Attacking a non-hostile ship is noticed once per ship
	if not ship.fr_assault_noted and not ship:isEnemy(instigator) then
		ship.fr_assault_noted = true
		local key = ship.fr_faction
		if key == "pursuit" then
			key = "marshals"
		elseif key == "combinesec" then
			key = "combine"
		end
		if FR.standing[key] ~= nil and not ship.fr_fair_game then
			FR.changeStanding(key, -4, "opened fire on a " .. FR.F[key].label .. " ship")
			if key ~= "marshals" and key ~= "devils" and key ~= "redjacks" then
				FR.changeStanding("marshals", -2, "assault reported to the Marshals", true)
			end
		end
	end
end

function FR.onShipDestroyed(ship, instigator)
	if ship.fr_on_destroyed ~= nil then
		FR.safe(ship.fr_on_destroyed, ship, instigator)
	end
	if ship.fr_group ~= nil and FR.groupShipLost ~= nil then
		FR.safe(FR.groupShipLost, ship.fr_group, ship, instigator)
	end
	if not FR.isPlayerSide(instigator) then
		return
	end
	FR.stats.kills = (FR.stats.kills or 0) + 1
	local key = ship.fr_faction
	if ship.fr_surrendered then
		FR.changeStanding("marshals", -10, "destroyed a ship that had surrendered")
		FR.changeStanding("free", -5, "word of the massacre spreads", true)
		if FR.crimeBounty ~= nil then
			FR.crimeBounty(60, "executed a surrendered crew", 80)
		end
	end
	--	Bounties on the players
	if FR.crimeBounty ~= nil and not ship.fr_fair_game then
		if key == "marshals" or key == "pursuit" then
			FR.crimeBounty(50, "killed a Marshal", 90)
		elseif key == "combine" or key == "homestead" or key == "free" or key == "devils" then
			FR.crimeBounty(40, "murder of " .. ship:getCallSign(), 60)
		end
	end
	if FR.addBounty ~= nil and (key == "redjacks" or key == "outlaws") then
		FR.gang_kills = (FR.gang_kills or 0) + 1
		local every = key == "redjacks" and 6 or 10
		if FR.gang_kills % every == 0 and FR.chance(key == "redjacks" and 50 or 35) then
			FR.addBounty("gang", key == "redjacks" and random(50, 110) or random(25, 50),
				key == "redjacks" and "the Red Jacks want payback" or "outlaw kin want payback")
		end
	end
	if key == "redjacks" or key == "outlaws" then
		local bounty = FR.bountyFor(ship)
		if ship.fr_surrendered then
			bounty = 0
		end
		if bounty > 0 then
			FR.addCredits(bounty, "Marshal bounty for " .. ship:getCallSign())
		end
		if key == "redjacks" then
			FR.changeStanding("redjacks", -3, nil, true)
			FR.standing.marshals = FR.clamp(FR.standing.marshals + 1.5, -100, 100)
			FR.standing.homestead = FR.clamp(FR.standing.homestead + 1, -100, 100)
		else
			FR.standing.marshals = FR.clamp(FR.standing.marshals + 1, -100, 100)
		end
	elseif key == "pursuit" or key == "marshals" then
		FR.changeStanding("marshals", -15, "destroyed a Marshal ship")
	elseif key == "combinesec" then
		if not ship.fr_fair_game then
			FR.changeStanding("combine", -6, "destroyed Combine Security ship " .. ship:getCallSign())
		end
	elseif FR.standing[key] ~= nil and not ship.fr_fair_game then
		local penalty = {combine = -10, homestead = -18, devils = -10, free = -12}
		FR.changeStanding(key, penalty[key] or -10, "destroyed " .. ship:getCallSign())
		if key ~= "devils" then
			FR.changeStanding("marshals", -6, "murder reported to the Marshals", true)
		end
	end
end
