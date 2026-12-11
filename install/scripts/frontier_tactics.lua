--	Frontier Reach - station defences, mid-battle ceasefires, prisoner escorts
--	and turning yourselves in to bounty hunters.
--
--	STATION DEFENCES: some stations start with defence platforms (stationary,
--	beam-armed, the station's faction). Homestead, Free Trader and Marshal
--	stations let you fund more from the faction office, up to three. Lost
--	platforms are rebuilt after ten minutes. Funded levels are saved.
--
--	CEASEFIRES: in a fight, a gang that is winning (your carrier's hull is low)
--	may call a ceasefire and offer to leave for a price; a gang that is losing may
--	offer to pay you to let them go. Both sides hold fire while you talk. Shots
--	in the first few seconds are forgiven (they're already in flight); after that,
--	shooting them ends the ceasefire. How often this happens follows the
--	"Battle hails" setting (by default: always on Easy, rarely on Brutal).
--
--	PRISONER ESCORT: a surrendered bounty target can be told to follow you to the
--	station that posted the warrant. Delivered alive at that station pays more
--	than locking them in the brig. Leave them behind and they run.
--
--	TURNING YOURSELVES IN: bounty hunters will settle the paper on you for the
--	full bounty. If you can't cover it, a dead-or-alive warrant takes everything
--	you have instead; a dead-only warrant means they won't take you alive.

--------------------------------------------------------------------------
--	Station defences
--------------------------------------------------------------------------
FR.DEFENCE_START = {fort = 2, prime = 2, lastchance = 1, deadwood = 1, snakeeyes = 1, roost = 1}
FR.DEFENCE_MAX = 3
FR.DEFENCE_FUNDABLE = {homestead = true, free = true, marshals = true}
FR.DEFENCE_COST = {200, 350, 550}	--cost of the 1st, 2nd and 3rd platform at a station
FR.DEFENCE_REBUILD = 600
FR.defence_funded = {}				--station key -> platforms bought by the players (saved)
FR.defence_platforms = {}			--station key -> {slot = {ship, lost_at}}
FR.defence_broken = false			--this EE build has no "Defense platform" template

function FR.defenceLevel(key)
	return math.min(FR.DEFENCE_MAX, (FR.DEFENCE_START[key] or 0) + (FR.defence_funded[key] or 0))
end

function FR.platformComms()
	local t = comms_target
	local st = t.fr_station
	setCommsMessage(string.format("%s: %s\n(Part of the %s defence grid.)", t:getCallSign(),
		FR.sayQ("platform_hail", "Defence grid. Keep your weapons cold near the station.", {key = "platform" .. t:getCallSign() .. math.floor(FR.now() / 180), faction = t.fr_faction}),
		FR.valid(st) and st:getCallSign() or "station"))
	return true
end

local function spawnPlatform(st, key, slot)
	local x, y = st:getPosition()
	local angle = (slot - 1) * 120 + 35
	local px, py = vectorFromAngle(angle, 3200)
	local ship = nil
	local ok = pcall(function()
		ship = CpuShip():setFaction(st:getFaction()):setTemplate("Defense platform")
	end)
	if not ok or ship == nil then
		if ship ~= nil then
			ship:destroy()
		end
		FR.defence_broken = true
		print("[Frontier] Defense platform template unavailable; station defences disabled")
		return nil
	end
	ship:setPosition(x + px, y + py)
	ship:setCallSign(string.format("%s DP-%d", st:getCallSign(), slot))
	ship:setDescription(st:getCallSign() .. " defence platform")
	ship:orderStandGround()
	ship:setCommsScript(""):setCommsFunction(FR.platformComms)
	ship.fr_strength = 20
	ship.fr_station = st
	FR.registerShip(ship, st.fr_faction, "defence")
	return ship
end

--	Spawn, rebuild or remove platforms so every station matches its level
function FR.defenceCheck()
	if FR.defence_broken then
		return
	end
	local now = FR.now()
	for key, st in pairs(FR.stations) do
		if FR.valid(st) then
			local want = FR.defenceLevel(key)
			local slots = FR.defence_platforms[key] or {}
			FR.defence_platforms[key] = slots
			for i = 1, FR.DEFENCE_MAX do
				local e = slots[i]
				if i <= want then
					if e == nil then
						slots[i] = {ship = spawnPlatform(st, key, i)}
					elseif not FR.valid(e.ship) then
						e.lost_at = e.lost_at or now
						if now - e.lost_at > FR.DEFENCE_REBUILD then
							e.ship = spawnPlatform(st, key, i)
							e.lost_at = nil
						end
					end
				elseif e ~= nil then
					if FR.valid(e.ship) then
						e.ship:destroy()
					end
					slots[i] = nil
				end
				if FR.defence_broken then
					return
				end
			end
		end
	end
end

function FR.defenceStatus(key)
	local up = 0
	for i, e in pairs(FR.defence_platforms[key] or {}) do
		if FR.valid(e.ship) then
			up = up + 1
		end
	end
	return up, FR.defenceLevel(key)
end

--	Faction office option (called from FR.factionOfficeComms)
function FR.defenceOfficeOptions(st, key)
	if FR.defence_broken or st.fr_key == nil then
		return
	end
	addCommsReply("Station defences", function()
		local up, level = FR.defenceStatus(st.fr_key)
		local lines = {string.format("%s defence grid: %d of %d platform%s operational (room for %d).",
			st:getCallSign(), up, level, level == 1 and "" or "s", FR.DEFENCE_MAX)}
		if up < level then
			table.insert(lines, "Destroyed platforms are rebuilt within ten minutes.")
		end
		local fundable = FR.DEFENCE_FUNDABLE[key] and FR.standing[key] ~= nil and FR.standing[key] >= -15
		local cost = FR.DEFENCE_COST[level + 1]
		if fundable and cost ~= nil then
			table.insert(lines, string.format("\nThe station would put another platform on the perimeter for %d credits. Raiders think twice about a defended %s.", cost,
				key == "homestead" and "colony" or "station"))
		elseif fundable then
			table.insert(lines, "\n" .. FR.sayQ("st_defence_full", "We've got all the guns this station can power.") .. " The grid is at full strength.")
		elseif FR.DEFENCE_FUNDABLE[key] then
			table.insert(lines, "\nThey won't take your money for their defences until relations improve.")
		end
		setCommsMessage(table.concat(lines, "\n"))
		if fundable and cost ~= nil then
			addCommsReply(string.format("Fund a defence platform (%d credits)", cost), function()
				if not FR.spend(cost) then
					setCommsMessage(FR.sayQ("st_broke", "Platforms don't build themselves, Captain. Come back with the credits."))
				else
					FR.defence_funded[st.fr_key] = (FR.defence_funded[st.fr_key] or 0) + 1
					FR.changeStanding(key, 6, "funded defences at " .. st:getCallSign())
					FR.defenceCheck()
					setCommsMessage(string.format("%s\nA new platform is towed into position around %s and powers up. Defence grid: %d of %d.",
						FR.sayQ("st_defence", "Fresh defence platforms, coming right up."), st:getCallSign(), FR.defenceLevel(st.fr_key), FR.DEFENCE_MAX))
					FR.saveGame("auto")
				end
				addCommsReply("Back", commsStation)
			end)
		end
		addCommsReply("Back", commsStation)
	end)
end

--------------------------------------------------------------------------
--	Mid-battle ceasefires
--------------------------------------------------------------------------
FR.HAIL_PURPOSES = {toll = true, ambush = true, claim = true, bounty = true}
FR.CEASEFIRE_GRACE = 4		--seconds of shots already in flight that are forgiven
FR.CEASEFIRE_WAIT = 30		--how long they wait for an answer (x timer setting)
FR.CEASEFIRE_MAX = 90		--a ceasefire never lasts longer than this

--	Called once a second for every fighting group
function FR.battleHailCheck(g, now)
	if (FR.hail_chance or 0) <= 0 or g.no_hails or not FR.HAIL_PURPOSES[g.purpose] then
		return
	end
	if g.state ~= "fight" or not g.player_engaged or g.truce or g.duel then
		return
	end
	if now - (g.state_time or now) < 12 or (g.next_hail_check or 0) > now then
		return
	end
	g.next_hail_check = now + 3
	local c = FR.carrier
	if not FR.valid(c) or #FR.groupShips(g) == 0 then
		return
	end
	local frac = FR.groupStrength(g) / math.max(1, g.total_strength)
	local hull = c:getHull() / math.max(1, c:getHullMax())
	if not g.hailed_winning and g.purpose ~= "bounty" and hull < 0.6 and frac > 0.45 then
		g.hailed_winning = true
		if FR.chance(100 * FR.hail_chance) then
			FR.startCeasefire(g, "winning")
		end
	elseif not g.hailed_losing and frac < 0.55 and frac > 0.2 then
		g.hailed_losing = true
		if FR.chance(100 * FR.hail_chance) then
			FR.startCeasefire(g, "losing")
		end
	end
end

function FR.startCeasefire(g, kind)
	local leader = FR.groupLeader(g)
	if leader == nil then
		return
	end
	local now = FR.now()
	g.ceasefire = kind
	g.cf_time = now
	g.cf_deadline = now + FR.CEASEFIRE_WAIT * FR.timer.mult
	g.cf_connected = false
	g.cf_next_hail = now
	for i, s in ipairs(FR.groupShips(g)) do
		if not s.fr_surrendered then
			s:setFaction(FR.F.free.name)
		end
	end
	FR.setGroupState(g, "ceasefire")
	--	Same key as FR.ceasefireComms, so the hail shows these same words
	local opts = {key = "cf" .. g.id, faction = g.faction, ambient = true}
	local text
	if kind == "winning" then
		text = FR.say("ceasefire_hail", "Hold your fire! You're bleeding air, Captain. Let's make a deal.", opts)
	elseif g.purpose == "bounty" then
		text = FR.say("bounty_quiet_offer", "Alright! Alright! Keep those guns off me and let's talk.", opts)
	else
		text = FR.say("ceasefire_beg", "Enough! Hold your fire! We want to talk terms.", opts)
	end
	FR.popup(string.format("%s: \"%s\"\nThey've stopped shooting and are hailing you. Answer on Relay, and hold your own fire, or the ceasefire ends.",
		leader:getCallSign(), text), "Magenta")
end

--	Restore the group's colours. resume = true goes straight back to fighting.
function FR.endCeasefire(g, resume)
	if g.state ~= "ceasefire" then
		return
	end
	g.ceasefire = nil
	for i, s in ipairs(FR.groupShips(g)) do
		if not s.fr_surrendered and FR.F[s.fr_faction or g.faction] ~= nil then
			s:setFaction(FR.F[s.fr_faction or g.faction].name)
		end
	end
	g.state = "fight"
	g.state_time = FR.now()
	if resume then
		g.fought_back = true
		FR.groupOrders(g)
	end
end

--	Called from FR.groupDamaged while a ceasefire holds
function FR.ceasefireDamaged(g)
	if FR.now() - (g.cf_time or 0) > FR.CEASEFIRE_GRACE then
		FR.taunt(g, "Shooting under a white flag? Weapons free!", "ceasefire_broken")
		FR.endCeasefire(g, true)
	end
end

function FR.updateCeasefire(g, now)
	local leader = FR.groupLeader(g)
	local c = FR.carrier
	if leader == nil or not FR.valid(c) then
		FR.endCeasefire(g, true)
		return
	end
	if not g.cf_connected and now >= (g.cf_next_hail or 0) then
		g.cf_next_hail = now + 3
		if leader:openCommsTo(c) then
			g.cf_connected = true
		end
	end
	--	Talking keeps the ceasefire alive, up to a limit
	local talking = false
	pcall(function() talking = c:isCommsScriptOpen() end)
	if talking then
		g.cf_deadline = math.max(g.cf_deadline, now + 5)
	end
	if now > g.cf_deadline or now - g.cf_time > FR.CEASEFIRE_MAX then
		FR.taunt(g, "No answer? Fine. Weapons free!", "ceasefire_ignored")
		FR.endCeasefire(g, true)
	end
end

--------------------------------------------------------------------------
--	Prisoner escort
--------------------------------------------------------------------------
FR.prisoners = {}
FR.PRISONER_LEASH = 9000		--further than this from the carrier and they think about running
FR.PRISONER_BOLT_AFTER = 45		--seconds out of range before they run
FR.PRISONER_BONUS = 1.75		--bounty multiplier for delivering alive at the posting station

function FR.prisonerDestination(t)
	local c = t.fr_wanted
	if c ~= nil and FR.valid(c.giver) then
		return c.giver
	end
	return FR.nearestStation(t, function(s) return s.fr_faction == "marshals" end) or FR.stations.fort
end

function FR.startPrisonerEscort(t)
	FR.stopWarrantClock(t)
	local dest = FR.prisonerDestination(t)
	local g = t.fr_group
	if g ~= nil then
		for i, s in ipairs(g.ships) do
			if s == t then
				table.remove(g.ships, i)
				break
			end
		end
		if g.leader == t then
			g.leader = nil
		end
		t.fr_group = nil
	end
	local pr = {ship = t, c = t.fr_wanted, dest = dest, started = FR.now(), next_order = 0}
	t.fr_prisoner = pr
	table.insert(FR.prisoners, pr)
	if FR.valid(FR.carrier) then
		t:orderFlyFormation(FR.carrier, 0, 2000)
	end
	if FR.valid(dest) then
		FR.setWaypoint(dest:getPosition())
	end
	t.fr_follow_said = FR.sayQ("prisoner_follow", "Fine. I'll follow you in.", {faction = t.fr_faction})
	return dest
end

--	said: what the prisoner says (quoted); the distances follow in brackets
function FR.prisonerStatusText(pr, said)
	local t = pr.ship
	return string.format("%s: %s\n(%s to %s. Stay within %dU or they'll run.)", t:getCallSign(), said or "\"Still behind you.\"",
		FR.valid(pr.dest) and string.format("%.0fU", FR.distU(t, pr.dest)) or "A long way", FR.valid(pr.dest) and pr.dest:getCallSign() or "the Marshals",
		math.floor(FR.PRISONER_LEASH / 1000))
end

function FR.deliverPrisoner(pr)
	pr.done = true
	local t = pr.ship
	local c = pr.c
	local name = t:getCallSign()
	t.fr_on_destroyed = nil
	FR.log(string.format("%s: %s", FR.valid(pr.dest) and pr.dest:getCallSign() or "Marshals",
		FR.sayQ("prisoner_delivered", "Prisoner received. That's how it's done, Captain.", {faction = "marshals", ambient = true})), "Green")
	FR.changeStanding("marshals", 5, "delivered a prisoner for trial")
	FR.stats.prisoners = (FR.stats.prisoners or 0) + 1
	if c ~= nil and c.state == "active" and c.kind == "bounty" then
		c.captured = true
		FR.completeContract(c, name .. " was handed over for trial at " .. pr.dest:getCallSign() .. ". A live prisoner, delivered in person: the court pays top rate.", FR.PRISONER_BONUS)
	elseif c ~= nil and c.state == "active" and c.kind == "mostwanted" then
		FR.addCredits(math.floor(c.reward * (FR.PRISONER_BONUS - 1.5)), name .. " delivered for trial in person")
		if t.fr_on_captured ~= nil then
			FR.safe(t.fr_on_captured, t)
		end
	else
		FR.addCredits(math.floor(FR.bountyFor(t) * 2), "prisoner " .. name .. " delivered to " .. pr.dest:getCallSign())
		if t.fr_on_captured ~= nil then
			FR.safe(t.fr_on_captured, t)
		end
	end
	t:destroy()
end

function FR.prisonerBolts(pr)
	local t = pr.ship
	pr.bolting = true
	t.fr_surrendered = false
	t.fr_prisoner = nil
	local key = t.fr_original_faction or t.fr_faction
	if FR.F[key] ~= nil then
		t:setFaction(FR.F[key].name)
	end
	local options = {}
	for i, s in ipairs(FR.wild_spots) do
		if distance(t, s.x, s.y) > 20000 then
			table.insert(options, s)
		end
	end
	pr.spot = FR.pick(options) or FR.pick(FR.wild_spots)
	t:orderFlyTowardsBlind(pr.spot.x, pr.spot.y)
	FR.popup(string.format("%s: %s\nThey broke away and are running for %s (%s)! Knock their hull down and they'll yield again.",
		t:getCallSign(), FR.sayQ("prisoner_bolt", "So long, suckers! Nobody's putting me in irons!", {faction = t.fr_faction, ambient = true}), pr.spot.name, FR.sector(pr.spot.x, pr.spot.y)), "Magenta")
	t.fr_on_damage = function(s, instigator)
		if pr.bolting and FR.isPlayerSide(instigator) and s:getHull() < s:getHullMax() * 0.6 then
			pr.bolting = false
			pr.done = true
			s.fr_on_damage = nil
			FR.shipSurrender(s)
			FR.popup(string.format("%s: %s\nHail them to take them aboard or have them follow you in.", s:getCallSign(),
				FR.sayQ("pirate_surrender", "Alright! I yield! Again!", {faction = s.fr_faction, ambient = true})), "Magenta")
		end
	end
end

function FR.updatePrisoners()
	local now = FR.now()
	for i = #FR.prisoners, 1, -1 do
		local pr = FR.prisoners[i]
		local t = pr.ship
		if pr.done or not FR.valid(t) then
			table.remove(FR.prisoners, i)
		elseif pr.bolting then
			if distance(t, pr.spot.x, pr.spot.y) < 2500 then
				pr.done = true
				t.fr_on_destroyed = nil
				t.fr_on_damage = nil
				if pr.c ~= nil and pr.c.state == "active" then
					if pr.c.kind == "mostwanted" then
						t.fr_down = "escaped"
					end
					FR.failContract(pr.c, t:getCallSign() .. " escaped custody.")
				else
					FR.log(t:getCallSign() .. " escaped custody.", "Orange")
				end
				t:destroy()
			end
		elseif FR.valid(pr.dest) and FR.arrivedAt(t, pr.dest) then
			FR.deliverPrisoner(pr)
		elseif FR.valid(FR.carrier) then
			local d = distance(t, FR.carrier)
			if d > FR.PRISONER_LEASH then
				pr.far_since = pr.far_since or now
				if not pr.warned then
					pr.warned = true
					FR.popup(string.format("Crew: %s\n(%s is %.0fU behind. Get back within %dU or they'll run.)",
						FR.sayQ("prisoner_lagging", "Captain, the prisoner is falling behind.", {ambient = true}), t:getCallSign(), d / 1000, math.floor(FR.PRISONER_LEASH / 1000)), "Orange")
				end
				if now - pr.far_since > FR.PRISONER_BOLT_AFTER then
					FR.prisonerBolts(pr)
				end
			else
				pr.far_since = nil
				pr.warned = false
			end
			if not pr.bolting and now > pr.next_order then
				pr.next_order = now + 10
				if FR.arrivedAt(FR.carrier, pr.dest) then
					t:orderDock(pr.dest)
				else
					t:orderFlyFormation(FR.carrier, 0, 2000)
				end
			end
		end
	end
end

--------------------------------------------------------------------------
--	Turning yourselves in to bounty hunters
--------------------------------------------------------------------------
--	A hunter crew carries either a dead-or-alive warrant (Marshals) or, often, a
--	dead-only contract (the gangs)
function FR.hunterWarrant()
	if (FR.bounty.law or 0) >= (FR.bounty.gang or 0) then
		return "alive"
	end
	return FR.chance(60) and "dead" or "alive"
end

function FR.clearAllBounties(reason)
	local had_law = (FR.bounty.law or 0) > 0
	FR.bounty.law = 0
	FR.bounty.gang = 0
	if had_law then
		FR.changeStanding("marshals", 2, reason or "settled a warrant")
	end
	FR.log("The bounty on your crew is cleared.", "Green")
end

--	Adds the turn-in option to a hunter dialog. back() re-renders the dialog.
function FR.hunterTurnInOptions(g, finish, back)
	if g.dead_only or g.hunter_text == nil then
		return
	end
	addCommsReply("\"We'll come quietly.\" (turn yourselves in)", function()
		local total = FR.totalBounty()
		if total <= 0 then
			finish(g, "Huh. Your paper's already clear. Must be our lucky day... or yours.", "turnin", nil, "hunter_clear")
			return
		end
		if FR.credits() >= total then
			setCommsMessage(FR.sayQ("hunter_offer", "Sensible. Pay the full warrant and your file's closed. No shooting, no tow bill.")
				.. string.format("\n(The paper on you is worth %d credits.)", total))
			addCommsReply(string.format("Pay the full bounty (%d credits)", total), function()
				if FR.spend(total) then
					FR.clearAllBounties("settled a warrant with licensed hunters")
					finish(g, "Paid in full. Your file's clean, for now.", "turnin")
				else
					setCommsMessage(FR.sayQ("hunter_short", "That's not what your accounts said a minute ago."))
					back()
				end
			end)
		elseif g.warrant == "dead" then
			g.dead_only = true
			setCommsMessage(FR.sayQ("hunter_dead_only", "Sorry, Captain. The paper says dead. Nothing personal.") .. "\n(This contract was posted dead only. You can still pay them off or fight.)")
		else
			local all = FR.credits()
			setCommsMessage(FR.sayQ("hunter_confiscate", "Paper says dead or alive. We'll take everything you've got and call it square.")
				.. string.format("\n(You can't cover the %d on your heads. They want everything: %d credits and any contraband.)", total, all))
			addCommsReply(string.format("Hand over everything (%d credits and any contraband)", all), function()
				FR.addCredits(-FR.credits(), "confiscated by bounty hunters")
				if FR.valid(FR.carrier) and FR.contrabandCount(FR.carrier) > 0 then
					FR.addGoods(FR.carrier, "contraband", -FR.contrabandCount(FR.carrier))
				end
				FR.clearAllBounties("turned yourselves in")
				finish(g, "Pleasure. Your paper's settled. Try to stay off the posters.", "turnin")
			end)
		end
		addCommsReply("Back", back)
	end)
end
