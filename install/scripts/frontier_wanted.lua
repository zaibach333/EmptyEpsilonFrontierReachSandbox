--	Frontier Reach - Most Wanted ladder and bounties on the players
--
--	MOST WANTED: six named outlaws, posted at Marshal stations. Take them down in
--	order. Each has a gimmick and a one-time payout (x1.5 if captured alive).
--
--	BOUNTY ON YOU: crimes may get a bounty posted on your crew by witnesses
--	("law" bounty), and hurting the gangs may get one posted by them ("gang"
--	bounty). While a bounty stands, small crews of freelance bounty hunters
--	occasionally come after you. Clear it at Fort Corrigan (law) or with the
--	broker at Snake Eyes (gang). Bounties fade slowly over time.

FR.bounty = {law = 0, gang = 0}
FR.most_wanted_done = {}
FR.next_hunter_time = 0

FR.MOST_WANTED = {
	{id = "rattler", rank = 6, name = "Rattler Vance", faction = "outlaws", flagship = "Piranha F12", strength = 15,
		budget = 0.6, reward = 220, trait = "runner",
		blurb = "Ship thief and rustler. Fast, slippery, runs the moment the shooting goes his way. Chase him down.",
		hail = "You'll have to catch me first, lawdog!"},
	{id = "widow", rank = 5, name = "The Widow Marrow", faction = "outlaws", flagship = "Nirvana R5", strength = 19,
		budget = 0.8, reward = 320, trait = "mines",
		blurb = "Buried three husbands and a dozen deputies. Her lair is sown with mines. Watch your helm.",
		hail = "Mind where you fly, dear. My garden bites."},
	{id = "kettle", rank = 4, name = "The Kettle Brothers", faction = "redjacks", flagship = "Stalker Q7", strength = 25,
		budget = 0.8, reward = 420, trait = "brothers",
		blurb = "Abel and Cain Kettle, Red Jack enforcers. Two flagships, one temper. Bring both in.",
		hail = "Two of us, one of you. Do the math."},
	{id = "parson", rank = 3, name = "Parson Ezekiel Thorne", faction = "outlaws", flagship = "Fiend G4", strength = 35,
		budget = 1.0, reward = 520, trait = "preacher",
		blurb = "A defrocked preacher who robs mining camps and calls it tithing. They say he can be talked down, if you know scripture.",
		hail = "Repent, sinners. Or don't, and meet your maker."},
	{id = "duchess", rank = 2, name = "'Duchess' Ilsa Kade", faction = "redjacks", flagship = "Atlantis X23", strength = 50,
		budget = 1.0, reward = 680, trait = "duelist",
		blurb = "Mallory's old rival and the best pilot in the Reach. Proud. She might accept a duel.",
		hail = "Ah, the famous carrier. Let's see if the stories are true."},
	{id = "ghost", rank = 1, name = "The Ghost of Gallows Drift", faction = "outlaws", flagship = "Starhammer II", strength = 70,
		budget = 1.3, reward = 1000, trait = "ghost",
		blurb = "Nobody's seen his face. He hides in the nebula at Gallows Drift behind a warp jammer, and his crews come out of nowhere. Take him and the Reach will sing about you. Reward includes a Striker for your hangar.",
		hail = "...", lair = {x = -60000, y = -90000}},
}

--	The list runs from #6 (easiest) to #1 (hardest); hunt them in that order
function FR.nextMostWanted()
	for i = 1, #FR.MOST_WANTED do
		local w = FR.MOST_WANTED[i]
		if not FR.most_wanted_done[w.id] then
			return w
		end
	end
	return nil
end

--------------------------------------------------------------------------
--	Most Wanted as a contract kind
--------------------------------------------------------------------------
FR.CT.mostwanted = {
	gen = function(station, w)
		w = w or FR.nextMostWanted()
		if w == nil then
			return nil
		end
		local spot = w.lair or FR.pick(FR.wild_spots)
		local c = {
			id = 0, kind = "mostwanted", giver = station, faction = station.fr_faction, state = "offered",
			title = string.format("MOST WANTED #%d: %s", w.rank, w.name),
			w = w, spot = spot, reward = w.reward, duration = 2400, fail_penalty = 2,
			rep = {marshals = 10, homestead = 4},
		}
		FR.contract_id = FR.contract_id + 1
		c.id = FR.contract_id
		c.brief = string.format("%s\n\nLast seen: %s (%s). Bounty: %d credits dead, %d alive.", w.blurb,
			spot.name or "Gallows Drift", FR.sector(spot.x, spot.y), w.reward, math.floor(w.reward * 1.5))
		return c
	end,
	accept = function(c, p)
		local w = c.w
		local sx, sy = c.spot.x, c.spot.y
		local ships = {}
		local boss = FR.spawnShip(w.faction, w.flagship, sx, sy, "mostwanted", w.strength)
		boss:setCallSign(w.trait == "brothers" and "Abel Kettle" or w.name)
		boss.fr_wanted = c
		table.insert(ships, boss)
		c.targets = {boss}
		if w.trait == "brothers" then
			local cain = FR.spawnShip(w.faction, w.flagship, sx + 800, sy + 600, "mostwanted", w.strength)
			cain:setCallSign("Cain Kettle")
			cain.fr_wanted = c
			table.insert(ships, cain)
			table.insert(c.targets, cain)
		end
		local escorts = FR.spawnFleet(w.faction, sx + 1000, sy - 1000, FR.encounterBudget(w.budget), "escort", {max_count = 5})
		for i, e in ipairs(escorts) do
			table.insert(ships, e)
		end
		local g = FR.newGroup(w.faction, ships, {purpose = "bounty", state = "guard", target = FR.carrier})
		g.leader = boss
		g.demand = math.floor(w.reward * 0.7)
		g.wanted = c
		g.extra_options = FR.mostWantedOptions
		c.group = g
		c.objects = {}
		for i, t in ipairs(c.targets) do
			t.fr_on_destroyed = function(s, inst)
				FR.mostWantedTargetDown(c, s, false)
			end
			t.fr_on_captured = function(s)
				FR.mostWantedTargetDown(c, s, true)
			end
		end
		if w.trait == "mines" then
			for i = 1, 10 do
				local mx, my = FR.pointAround(sx, sy, 2500, 4500, i * 36 + random(-10, 10))
				table.insert(c.objects, Mine():setPosition(mx, my))
			end
		elseif w.trait == "ghost" then
			local neb = Nebula():setPosition(sx, sy)
			table.insert(c.objects, neb)
			local jam = WarpJammer()
			jam:setPosition(sx + 1200, sy)
			jam:setFaction(FR.F[w.faction].name)
			jam:setRange(15000)
			table.insert(c.objects, jam)
		end
		FR.setWaypoint(sx, sy)
		return true, c.brief
	end,
	update = function(c, now)
		local w = c.w
		local boss = c.targets[1]
		--	All targets gone without being taken down: they escaped
		local any_left = false
		for i, t in ipairs(c.targets) do
			if t.fr_down == nil and FR.valid(t) then
				any_left = true
			end
		end
		if not any_left then
			local any_down = false
			for i, t in ipairs(c.targets) do
				if t.fr_down ~= nil then
					any_down = true
				end
			end
			if not any_down then
				FR.failContract(c, w.name .. " slipped away. The warrant can be reissued at any Marshal station.")
			end
			return
		end
		--	Runner: bolts to another hideout when hurt
		if w.trait == "runner" and FR.valid(boss) and not boss.fr_surrendered and not c.ran
			and boss:getHull() < boss:getHullMax() * 0.5 then
			c.ran = true
			local options = {}
			for i, s in ipairs(FR.wild_spots) do
				if s ~= c.spot then
					table.insert(options, s)
				end
			end
			c.spot = FR.pick(options)
			c.group.state = "flee"
			boss:orderFlyTowardsBlind(c.spot.x, c.spot.y)
			boss:setImpulseMaxSpeed(110)
			FR.popup(string.format("%s: %s\nHe's running for %s (%s)!", boss:getCallSign(),
				FR.sayQ("mw_rattler_run", "So long, suckers!", {ambient = true}), c.spot.name, FR.sector(c.spot.x, c.spot.y)), "Magenta")
			FR.setWaypoint(c.spot.x, c.spot.y)
		end
		if c.group.state == "flee" and FR.valid(boss) and distance(boss, c.spot.x, c.spot.y) < 2000 then
			boss:setImpulseMaxSpeed(80)
			FR.setGroupState(c.group, "guard")
			c.group.hail_connected = true	--he already talked; just fight
		end
		--	Ghost: reinforcements out of the nebula
		if w.trait == "ghost" and FR.valid(boss) and not c.reinforced and boss:getHull() < boss:getHullMax() * 0.6 then
			c.reinforced = true
			local more = FR.spawnFleet(w.faction, c.spot.x - 3000, c.spot.y + 3000, FR.encounterBudget(0.6), "escort")
			local g2 = FR.newGroup(w.faction, more, {purpose = "ambush", target = FR.carrier})
			FR.popup(string.format("%s: %s\nContacts emerging from the nebula! The Ghost's crews are everywhere!", boss:getCallSign(),
				FR.sayQ("mw_ghost_reinforce", "Did you think I came alone?", {ambient = true})), "Red")
		end
	end,
	cleanup = function(c, success)
		for i, o in ipairs(c.objects or {}) do
			if FR.valid(o) then
				o:destroy()
			end
		end
		if not success and c.group ~= nil then
			for i, s in ipairs(FR.groupShips(c.group)) do
				s:destroy()
			end
			c.group.done = true
		end
	end,
	status = function(c)
		local alive = 0
		for i, t in ipairs(c.targets or {}) do
			if FR.valid(t) then
				alive = alive + 1
			end
		end
		return string.format("%d target%s at large near %s (%s)", alive, alive == 1 and "" or "s", c.spot.name or "Gallows Drift", FR.sector(c.spot.x, c.spot.y))
	end,
}

function FR.mostWantedTargetDown(c, ship, captured)
	ship.fr_down = captured and "captured" or "dead"
	c.captures = (c.captures or 0) + (captured and 1 or 0)
	for i, t in ipairs(c.targets) do
		if t.fr_down == nil and FR.valid(t) then
			FR.log(ship:getCallSign() .. " is down. One more to go.", "Magenta")
			return
		end
	end
	if c.state ~= "active" then
		return
	end
	local mult = (c.captures >= #c.targets) and 1.5 or 1
	FR.most_wanted_done[c.w.id] = true
	if FR.addNews ~= nil then
		FR.addNews(string.format("The Marshals stamped %s's poster CLAIMED. The crew of the %s brought them in.", c.w.name, FR.CARRIER_NAME))
	end
	FR.stats.most_wanted = (FR.stats.most_wanted or 0) + 1
	local text = string.format("%s %s. The Reach breathes easier.", c.w.name, mult > 1 and "is in irons" or "is dead")
	if c.w.trait == "ghost" then
		if FR.hangarSpace() > 0 then
			FR.addFighter("Striker")
			text = text .. "\nThe Marshals hand over the Ghost's personal Striker. It's in your hangar."
		else
			FR.addCredits(400, "the Ghost's Striker, sold (hangar full)")
		end
	end
	local nxt = FR.nextMostWanted()
	if nxt ~= nil then
		text = text .. string.format("\nNew poster on the Most Wanted board: #%d %s.", nxt.rank, nxt.name)
	else
		text = text .. "\nThe Most Wanted board is empty. You're a legend in Kessick's Reach."
		FR.banner("The Most Wanted board is clear! The Reach will be telling stories about the " .. FR.CARRIER_NAME .. " for years.", 10)
	end
	FR.completeContract(c, text, mult)
	--	Friends of the fallen want revenge
	if FR.chance(50) then
		FR.addBounty("gang", 40 + c.w.reward * 0.15, "friends of " .. c.w.name .. " want revenge")
	end
end

--	Extra parley options for Most Wanted targets (called from FR.pirateComms)
function FR.mostWantedOptions(g, leader)
	local c = g.wanted
	if c == nil or c.state ~= "active" then
		return
	end
	local w = c.w
	if w.trait == "preacher" and not g.scripture_tried then
		addCommsReply("\"'Blessed are the peacemakers', Parson. Come in quietly.\"", function()
			g.scripture_tried = true
			if FR.persuade(45 + FR.standing.homestead / 4) then
				FR.groupSurrender(g, true, true)
				setCommsMessage("A long silence. " .. FR.sayQ("mw_parson_surrender", "Matthew five, nine. You know your book, Captain. I'll come quietly.") .. "\nHail his ship again to take him aboard.")
			else
				setCommsMessage(FR.sayQ("mw_parson_refuse", "The devil can cite scripture too."))
				FR.resolveGroup(g, "refused", "fight")
			end
		end)
	end
	if w.trait == "duelist" and not g.duel then
		addCommsReply("\"Just you and me, Duchess. Send your escorts home.\"", function()
			g.duel = true
			setCommsMessage(FR.sayQ("mw_duchess_duel", "A duel! Finally, someone with style. My crews will hold back. Keep your little fighters in their hangar, or the deal's off."))
			local others = {}
			for i, s in ipairs(FR.groupShips(g)) do
				if s ~= leader then
					table.insert(others, s)
				end
			end
			g.ships = {leader}
			if #others > 0 then
				--	Her crews withdraw and leave the area
				FR.newGroup(g.faction, others, {purpose = "duel_escort", state = "leaving"})
			end
			c.duel_time = FR.now()
			FR.resolveGroup(g, "refused", "fight")
			leader:orderAttack(FR.carrier)
		end)
	end
end

--------------------------------------------------------------------------
--	Bounties on the players
--------------------------------------------------------------------------
--	A crime happened. Witnesses may or may not post a bounty.
function FR.crimeBounty(amount, reason, chance)
	if FR.chance(chance or 60) then
		FR.addBounty("law", amount, reason)
	end
end
function FR.addBounty(kind, amount, reason)
	amount = math.floor(amount)
	if amount <= 0 then
		return
	end
	FR.bounty[kind] = (FR.bounty[kind] or 0) + amount
	local who = kind == "law" and "Reach Marshals warrant office" or "the gangs"
	FR.popup(string.format("%s\nA %d credit bounty has been posted on your crew by %s (%s). Total on your heads: %d.\nBounty hunters may come looking.",
		FR.sayQ("bounty_posted", "There's a price on that carrier now.", {faction = kind == "law" and "marshals" or "redjacks", ambient = true}),
		amount, who, reason or "", FR.totalBounty()), "Orange")
end
function FR.totalBounty()
	return math.floor((FR.bounty.law or 0) + (FR.bounty.gang or 0))
end
function FR.bountyText()
	return string.format("Bounty on your heads: %d law, %d gang", math.floor(FR.bounty.law or 0), math.floor(FR.bounty.gang or 0))
end
function FR.bountyDecay()
	for k, v in pairs(FR.bounty) do
		if v > 0 then
			FR.bounty[k] = math.max(0, v - 1.0 * FR.diplo.drift)
		end
	end
end
--	Every so often, if there's a price on your head, lesser hunters show up
function FR.bountyHunterCheck()
	if FR.suppress_ambient then
		return
	end
	local total = FR.totalBounty()
	local p = FR.mainShip()
	if total < 40 or p == nil or FR.now() < FR.next_hunter_time then
		return
	end
	local station, d = FR.nearestStation(p)
	if d < 12000 then
		return
	end
	if not FR.chance(math.min(35, 5 + total / 10)) then
		return
	end
	FR.next_hunter_time = FR.now() + random(300, 480) * FR.timer.raid
	FR.spawnBountyHunters(p)
end
function FR.spawnBountyHunters(p)
	local total = FR.totalBounty()
	local px, py = p:getPosition()
	local x, y = FR.pointAround(px, py, 10000, 12000)
	local scale = 0.45 + math.min(0.35, total / 1500)
	local ships = FR.spawnFleet("hunters", x, y, FR.encounterBudget(scale), "hunter", {max_count = 3})
	local g = FR.newGroup("hunters", ships, {purpose = "toll", target = p})
	local poster = (FR.bounty.law or 0) >= (FR.bounty.gang or 0) and "the Marshals' warrant office" or "some very angry Red Jacks"
	g.demand = math.floor(total * 0.6)
	g.warrant = FR.hunterWarrant()
	g.hunter_text = string.format("Nothing personal, %s. There's %d credits on your heads, posted by %s. We'll take %d to forget we found you. Or we take the whole thing.",
		p:getCallSign(), total, poster, g.demand)
	FR.log(string.format("Long-range sensors: a small group moving to intercept in %s. Transponders read 'licensed bounty hunters'.", FR.sector(x, y)), "Orange")
	return g
end

--	Station options: Most Wanted board, warrant office, broker
function FR.wantedStationOptions(st, p)
	if st.fr_faction == "marshals" then
		addCommsReply("Most Wanted board", function()
			local lines = {FR.sayQ("most_wanted_board", "Here's who we want. Bring them in, dead or alive.", {key = "mwb" .. math.floor(FR.now() / 300)}),
				"", "REACH MARSHALS - MOST WANTED"}
			for i = #FR.MOST_WANTED, 1, -1 do
				local w = FR.MOST_WANTED[i]
				local status = FR.most_wanted_done[w.id] and "  [CLAIMED]" or ""
				table.insert(lines, string.format("#%d  %s - %d credits%s", w.rank, w.name, w.reward, status))
			end
			local nxt = FR.nextMostWanted()
			local active = FR.activeOfKind("mostwanted")
			if active ~= nil then
				table.insert(lines, "\nYou're already hunting " .. active.w.name .. ".")
			elseif nxt == nil then
				table.insert(lines, "\nEvery poster on the board has been claimed. By you.")
			else
				table.insert(lines, string.format("\nThe Marshals only issue one warrant at a time. Next up: #%d %s.", nxt.rank, nxt.name))
			end
			setCommsMessage(table.concat(lines, "\n"))
			if active == nil and nxt ~= nil then
				addCommsReply(string.format("Take the warrant for %s", nxt.name), function()
					local c = FR.CT.mostwanted.gen(st, nxt)
					local ok, msg = FR.acceptContract(c, comms_source)
					setCommsMessage(ok and (FR.sayQ("job_accept", "Good luck out there.") .. "\n\n" .. (msg or "")) or (msg or ""))
					addCommsReply("Back", commsStation)
				end)
			end
			addCommsReply("Back", commsStation)
		end)
		if st.fr_key == "fort" and (FR.bounty.law or 0) >= 1 then
			local cost = math.floor(FR.bounty.law * 1.1)
			addCommsReply(string.format("Settle your warrant (%d credits)", cost), function()
				if FR.spend(cost) then
					FR.bounty.law = 0
					FR.changeStanding("marshals", 3, "settled a warrant")
					setCommsMessage("The clerk stamps your file. " .. FR.sayQ("warrant_settled", "Paid in full. Try to stay that way.") .. "\nThe law bounty on your crew is cleared.")
				else
					setCommsMessage(FR.sayQ("st_broke", "Come back when you can cover it."))
				end
				addCommsReply("Back", commsStation)
			end)
		end
	end
	if st.fr_key == "snakeeyes" and p:isDocked(st) and (FR.bounty.gang or 0) >= 1 then
		local cost = math.floor(FR.bounty.gang * 0.8)
		addCommsReply(string.format("Pay the broker to bury the gang contract on you (%d credits)", cost), function()
			if FR.spend(cost) then
				FR.bounty.gang = 0
				setCommsMessage("The broker makes a call. " .. FR.sayQ("broker_cleared", "Nobody's looking for you anymore. Officially.") .. "\nThe gang bounty is cleared.")
			else
				setCommsMessage(FR.sayQ("st_broke", "Broke and hunted. Rough combination."))
			end
			addCommsReply("Back", commsStation)
		end)
	end
end
