--	Frontier Reach - "The Starheart Claim" (optional story, 7 missions)
--
--	Director Elias Halvorsen has found starheart ore under the homestead claims.
--	He pays the Red Jack Gang to drive the settlers off, and a corrupt deputy,
--	Silas Kane, keeps the Marshals looking the other way.
--
--	Missions are offered one at a time by a character hailing the carrier,
--	and can also be picked up from that character's station. Declining is fine:
--	the sandbox keeps running and the offer stays open.
--	Every mission has a diplomatic route. Choices set a "path" (law, outlaw,
--	mercenary) that changes later missions and the ending.

FR.story = {stage = 0, flags = {}, path = nil, active = nil, next_offer = 90, offered = false}

local function S()
	return FR.story
end
local function flag(name)
	return FR.story.flags[name] == true
end
local function setFlag(name)
	FR.story.flags[name] = true
end
local function carrier()
	return FR.carrier
end
--	voice (optional): a clip id or group; its spoken words replace text
local function says(who, text, color, voice)
	if voice ~= nil then
		text = FR.say(voice, text, {ambient = true})
	end
	FR.popup(string.format("%s: \"%s\"", who, text), color or "Cyan")
end
local function back()
	addCommsReply("Back", commsStation)
end

--------------------------------------------------------------------------
--	Framework
--------------------------------------------------------------------------
FR.STORY = {}	--filled below, in order

function FR.storySaveData()
	return {stage = S().stage, flags = S().flags, path = S().path, allies = S().allies}
end
function FR.storyLoadData(d)
	S().stage = d.stage or 0
	S().flags = d.flags or {}
	S().path = d.path
	S().allies = d.allies
	S().active = nil
	S().offered = false
	S().next_offer = FR.now() + 60
end
function FR.storyMission()
	return FR.STORY[S().stage + 1]
end
function FR.storyStatusLine()
	local a = S().active
	if a == nil then
		local m = FR.storyMission()
		if m ~= nil and S().offered and FR.settings.story ~= "Off" then
			return string.format("'%s' offered by %s at %s (hail or dock there to accept)", m.title, m.character, FR.stations[m.giver]:getCallSign())
		end
		return nil
	end
	local line = a.def.title
	if a.def.status ~= nil then
		local ok, extra = pcall(a.def.status, a)
		if ok and extra ~= nil then
			line = line .. " - " .. extra
		end
	end
	if a.deadline ~= nil then
		line = line .. string.format(" [%s left]", FR.fmtTime(a.deadline - FR.now()))
	end
	return line
end

--	Make a station "call" the carrier with a story dialog
function FR.storyHail(station, handler, tries)
	tries = tries or 12
	if not FR.valid(station) or not FR.valid(carrier()) then
		return
	end
	station.fr_hail = handler
	if not station:openCommsTo(carrier()) and tries > 0 then
		FR.after(5, function()
			if station.fr_hail == handler then
				FR.storyHail(station, handler, tries - 1)
			end
		end)
	end
end

local STORY_VOICE = {["Governor Ruth Calloway"] = "calloway", ["Old Tom Reyes"] = "reyes", ["Marshal Ada Okafor"] = "okafor"}
--	The character says m.offer (spoken, no numbers); m.brief has the details
function FR.storyOfferDialog(m)
	local fresh = FR.story.voiced_offer ~= m.id or FR.now() - (FR.story.voiced_offer_time or -1000) > 120
	if fresh then
		FR.story.voiced_offer = m.id
		FR.story.voiced_offer_time = FR.now()
	end
	setCommsMessage(string.format("%s, %s:\n%s%s", m.character, FR.stations[m.giver]:getCallSign(),
		FR.sayQ(m.voice, m.offer, {quiet = not fresh}), m.brief ~= nil and ("\n\n(" .. m.brief .. ")") or ""))
	local who = STORY_VOICE[m.character]
	addCommsReply("\"We're in.\" (start: " .. m.title .. ")", function()
		FR.storyStart()
		local id = who == "calloway" and "story_accept" or (who ~= nil and ("story_accept_" .. who) or nil)
		setCommsMessage(FR.sayQ(id, m.accept_text or "Thank you. I knew I could count on you.")
			.. (m.accept_note ~= nil and ("\n(" .. m.accept_note .. ")") or ""))
	end)
	addCommsReply("\"Not right now.\"", function()
		setCommsMessage(FR.sayQ("story_decline_" .. tostring(who), "I understand. You know where to find me."))
	end)
end

function FR.storyUpdate()
	if FR.settings.story == "Off" then
		return
	end
	local st = S()
	local now = FR.now()
	if st.active ~= nil then
		local a = st.active
		if a.deadline ~= nil and now > a.deadline and a.def.on_deadline ~= nil then
			FR.safe(a.def.on_deadline, a)
		elseif a.def.update ~= nil then
			local ok, err = pcall(a.def.update, a, now)
			if not ok then
				print("[Frontier] story update error: " .. tostring(err))
			end
		end
		return
	end
	local m = FR.storyMission()
	if m == nil or now < (st.next_offer or 0) then
		return
	end
	if m.auto_start then
		FR.storyStart()
		return
	end
	if not st.offered then
		st.offered = true
		st.reminder = now + 420
		FR.storyHail(FR.stations[m.giver], function(p, station) FR.storyOfferDialog(m) end)
	elseif now > (st.reminder or 0) then
		st.reminder = now + 420
		FR.log(string.format("Reminder: %s at %s has work for you ('%s').", m.character, FR.stations[m.giver]:getCallSign(), m.title), "Cyan")
	end
end

function FR.storyStart()
	local m = FR.storyMission()
	if m == nil or S().active ~= nil then
		return
	end
	FR.checkpoint("Story: " .. m.title)
	local a = {def = m, started = FR.now(), ships = {}, data = {}}
	S().active = a
	S().offered = false
	if m.duration ~= nil then
		a.deadline = FR.now() + m.duration * FR.timer.mult
	end
	FR.banner(string.format("Chapter %d: %s", S().stage + 1, m.title), 6)
	local ok, err = pcall(m.start, a)
	if not ok then
		print("[Frontier] story start error: " .. tostring(err))
	end
end
function FR.storyComplete(text, credits, cooldown)
	local a = S().active
	if a == nil then
		return
	end
	if a.def.cleanup ~= nil then
		FR.safe(a.def.cleanup, a, true)
	end
	S().active = nil
	S().stage = S().stage + 1
	S().next_offer = FR.now() + (cooldown or 180)
	if credits ~= nil and credits > 0 then
		FR.addCredits(credits, "story: " .. a.def.title)
	end
	FR.popup(string.format("Chapter complete: %s\n%s", a.def.title, text or ""), "Green")
	FR.saveGame("auto")
end
function FR.storyFail(text, retry_delay)
	local a = S().active
	if a == nil then
		return
	end
	if a.def.cleanup ~= nil then
		FR.safe(a.def.cleanup, a, false)
	end
	S().active = nil
	S().next_offer = FR.now() + (retry_delay or 150)
	FR.popup(string.format("Chapter failed: %s\n%s\nCrew: %s\nYou can try again: the offer will come back, or restore your checkpoint from the Captain's log.", a.def.title, text or "",
		FR.sayQ("chapter_failed", "That went badly. We'll get another shot.", {ambient = true})), "Red")
end
function FR.storyAbortActive(silent)
	local a = S().active
	if a == nil then
		return
	end
	if a.def.cleanup ~= nil then
		FR.safe(a.def.cleanup, a, false)
	end
	S().active = nil
	S().next_offer = FR.now() + 30
end
local function track(a, ship)
	table.insert(a.ships, ship)
	return ship
end
local function cleanupShips(a)
	for i, s in ipairs(a.ships) do
		if FR.valid(s) then
			s:destroy()
		end
	end
	a.ships = {}
end
local function stationName(key)
	return FR.stations[key] ~= nil and FR.stations[key]:getCallSign() or key
end

--	Hooks used by the comms module
function FR.storyStationOptions(st, p)
	if FR.settings.story == "Off" then
		return
	end
	local a = S().active
	if a ~= nil and a.def.station_options ~= nil then
		a.def.station_options(a, st, p)
	end
	local m = FR.storyMission()
	if a == nil and m ~= nil and m.giver == st.fr_key and not m.auto_start and FR.now() >= (S().next_offer or 0) then
		addCommsReply("Talk to " .. m.character, function() FR.storyOfferDialog(m) end)
	end
end
function FR.storyPirateOptions(g, leader)
	local a = S().active
	if a ~= nil and a.def.pirate_options ~= nil then
		a.def.pirate_options(a, g, leader)
	end
end
function FR.storyRumour()
	local m = FR.storyMission()
	local a = S().active
	if a ~= nil and a.def.rumour ~= nil then
		return a.def.rumour, a.def.id
	end
	if m ~= nil and m.rumour ~= nil then
		return m.rumour, m.id
	end
	return nil
end
--	"Ask who's paying" option shared by the early missions
local function askWhoPays(a, g, leader, flag_name)
	if flag(flag_name) or g.asked_who_pays then
		return
	end
	addCommsReply("\"Who's really paying you?\"", function()
		g.asked_who_pays = true
		local stand = FR.standing.redjacks
		if FR.persuade(35 + (stand + 50) / 4 + (g.state == "fight" and 15 or 0)) then
			setFlag(flag_name)
			setCommsMessage(string.format("%s: %s", leader:getCallSign(),
				FR.sayQ("redjack_confess", "You didn't hear it from me. The Combine pays double for every homestead rig we crack.")))
			FR.log("Clue: the Red Jacks are being paid by the Halvorsen Combine.", "Magenta")
		else
			setCommsMessage(string.format("%s: %s", leader:getCallSign(), FR.sayQ("redjack_deny", "Nice try. Nobody pays us but our own guns.")))
		end
	end)
end

--------------------------------------------------------------------------
--	1. Trouble on the Mesa Run
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "mesa_run",
	voice = "story_offer_1",
	title = "Trouble on the Mesa Run",
	giver = "mesa",
	character = "Governor Ruth Calloway",
	offer = "Captain, I hear you fly honest. Two of our supply freighters are stuck at Last Chance, and the Red Jacks have hit every convoy this month. Bring them home to Mesa Skyport. The colony will pay what it can.",
	brief = "Escort the freighters Hope and Patience from Last Chance to Mesa Skyport. Pays 150 credits.",
	accept_note = "The freighters Hope and Patience will wait for you at Last Chance.",
	rumour = "Mesa Skyport's been losing supply freighters to the Red Jacks every week. Governor Calloway's been asking around for help.",
	duration = 1500,
	start = function(a)
		local lc = FR.stations.lastchance
		local x, y = lc:getPosition()
		a.data.wagons = {}
		for i, name in ipairs({"Freighter Hope", "Freighter Patience"}) do
			local w = FR.spawnShip("homestead", i == 1 and "Goods Freighter 3" or "Personnel Freighter 2", x - 2200 - i * 700, y - 1800, "convoy", 4)
			w:setCallSign(name)
			w:orderFlyTowardsBlind(w:getPosition())
			w.fr_comms = function()
				setCommsMessage(string.format("%s: %s\n(Hull %d%%.)", w:getCallSign(),
					FR.sayQ("wagon_status", "We're right behind you. Lead the way, Captain.", {key = "wagon" .. w:getCallSign() .. math.floor(FR.now() / 60)}),
					math.floor(100 * w:getHull() / w:getHullMax())))
			end
			table.insert(a.data.wagons, w)
			track(a, w)
		end
		a.data.phase = "waiting"
		FR.setWaypoint(x - 2500, y - 1800)
	end,
	update = function(a, now)
		local mesa = FR.stations.mesa
		local alive, docked = 0, 0
		for i, w in ipairs(a.data.wagons) do
			if FR.valid(w) then
				alive = alive + 1
				if a.data.phase == "moving" and FR.arrivedAt(w, mesa) then
					docked = docked + 1
				end
			end
		end
		if alive == 0 then
			FR.changeStanding("homestead", -5, "lost the Mesa convoy")
			FR.storyFail("Both freighters were destroyed.")
			return
		end
		if a.data.phase == "waiting" then
			if distance(carrier(), a.data.wagons[1]) < 5000 or (FR.valid(a.data.wagons[2]) and distance(carrier(), a.data.wagons[2]) < 5000) then
				a.data.phase = "moving"
				for i, w in ipairs(a.data.wagons) do
					if FR.valid(w) then
						w:orderDock(mesa)
					end
				end
				says("Freighter Hope", "Burning out. Mesa Skyport or bust.", nil, "story_hope_depart")
				local mx, my = mesa:getPosition()
				FR.setWaypoint(mx, my)
			end
		elseif a.data.phase == "moving" then
			local lead = FR.valid(a.data.wagons[1]) and a.data.wagons[1] or a.data.wagons[2]
			local total = distance(FR.stations.lastchance, mesa)
			--	Keep pace with the carrier, so a fast ship isn't stuck crawling
			if not a.data.jumped then
				for i, w in ipairs(a.data.wagons) do
					FR.matchCarrierSpeed(w)
				end
			end
			--	Once the ambush is over, the freighters jump the rest of the way home
			if a.data.ambushed and not a.data.jumped then
				local g = a.data.group
				local over = g == nil or g.state == "leaving" or g.state == "surrendered" or #FR.groupShips(g) == 0
				if over then
					a.data.jumped = true
					local mx, my = mesa:getPosition()
					for i, w in ipairs(a.data.wagons) do
						if FR.valid(w) then
							pcall(function()
								w:setJumpDrive(true)
								w:setJumpDriveRange(5000, 100000)
								w:setJumpDriveCharge(100000)
							end)
							w:orderDock(mesa)
							a.data.jump_from = a.data.jump_from or {}
							a.data.jump_from[i] = distance(w, mesa)
						end
					end
					a.data.jump_at = now
					says("Freighter Hope", "Skies are clear. Spooling our jump drives, we'll see you at Mesa Skyport!", nil, "story_hope_jump")
					FR.setWaypoint(mx, my)
				end
			end
			--	If the AI hasn't jumped after a while, move them anyway
			if a.data.jumped and not a.data.jump_forced and now - (a.data.jump_at or now) > 25 then
				a.data.jump_forced = true
				local mx, my = mesa:getPosition()
				for i, w in ipairs(a.data.wagons) do
					if FR.valid(w) and distance(w, mesa) > 8000 and distance(w, mesa) > ((a.data.jump_from or {})[i] or 0) * 0.7 then
						local wx, wy = w:getPosition()
						ElectricExplosionEffect():setPosition(wx, wy):setSize(300)
						local nx, ny = FR.pointAround(mx, my, 3000, 4000)
						w:setPosition(nx, ny)
						ElectricExplosionEffect():setPosition(nx, ny):setSize(300)
						w:orderDock(mesa)
					end
				end
			end
			if not a.data.ambushed and distance(lead, mesa) < total * 0.75 then
				a.data.ambushed = true
				local lx, ly = lead:getPosition()
				local sx, sy = FR.pointAround(lx, ly, 10000, 12000)
				local ships = FR.spawnFleet("redjacks", sx, sy, FR.encounterBudget(0.8), "raider")
				ships[1]:setCallSign("Jessup Crane")
				ships[1]:setDescriptionForScanState("fullscan", "Red Jack raider. Its IFF transponder is registered to HALVORSEN COMBINE SECURITY, serial HC-7781.")
				a.data.crane = ships[1]
				local g = FR.newGroup("redjacks", ships, {purpose = "claim", target = carrier(), anchor = lead})
				g.anchor = lead
				g.claim_kind = "freighter"
				g.claim_voice = "story_crane_claim"
				g.claim_text = "Calloway's freighters don't pass without paying. Pay up, or we scatter them across the sky."
				a.data.group = g
				says("Freighter Patience", "Red Jacks! Coming in fast!", "Orange", "story_patience_ambush")
			end
			if FR.valid(a.data.crane) and not flag("transponder") then
				for i, p in ipairs(FR.players()) do
					if a.data.crane:isFullyScannedBy(p) then
						setFlag("transponder")
						FR.log("Clue: the Red Jack leader's transponder belongs to Halvorsen Combine Security.", "Magenta")
					end
				end
			end
			if docked == alive then
				local text = string.format("%d of 2 freighters made it.", docked)
				if flag("transponder") or flag("paid_by_combine") then
					text = text .. "\nCalloway: " .. FR.sayQ("story_done_1_clue", "Combine transponders, on Red Jack ships? Halvorsen wants our claims. I need proof.")
					FR.changeStanding("homestead", 4, "brought evidence")
				else
					text = text .. "\nCalloway: " .. FR.sayQ("story_done_1", "Thank you, Captain. Something's wrong out there, though. Keep your eyes open.")
				end
				FR.changeStanding("homestead", 8, "saved the Mesa convoy")
				FR.storyComplete(text, 150)
			end
		end
	end,
	pirate_options = function(a, g, leader)
		askWhoPays(a, g, leader, "paid_by_combine")
	end,
	followers = function(a)
		if a.data.phase ~= "moving" or a.data.jumped then
			return nil
		end
		local out = {}
		for i, w in ipairs(a.data.wagons) do
			table.insert(out, {ship = w, after = function(s) s:orderDock(FR.stations.mesa) end})
		end
		return out
	end,
	cleanup = function(a, success)
		for i, w in ipairs(a.data.wagons or {}) do
			if FR.valid(w) then
				w.fr_comms = nil
				if success then
					table.insert(FR.traffic, w)
					w.fr_dest = FR.stations.mesa
				else
					w:destroy()
				end
			end
		end
	end,
	status = function(a)
		if a.data.phase == "waiting" then
			return "meet the freighters near Last Chance"
		elseif a.data.jumped then
			return "the freighters are jumping home to Mesa Skyport"
		end
		return "escort the freighters to Mesa Skyport"
	end,
})

--------------------------------------------------------------------------
--	2. Claim Jumpers
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "claim_jumpers",
	voice = "story_offer_2",
	title = "Claim Jumpers",
	giver = "copper",
	character = "Old Tom Reyes",
	offer = "Name's Tom Reyes. My family's worked Coppervein Rock for thirty years. We found something in the deep rock, something the Combine swore wasn't there. Now raiders come every time we drill. Guard the rig, and I'll show you what we found.",
	brief = "Guard Tom's rig at Coppervein Rock through one full dig. Pays 200 credits.",
	accept_text = "The Prospector's warming up. Stay close to her.",
	rumour = "Coppervein Rock's been hit by claim jumpers three times this cycle. Old Tom Reyes swears it's not bad luck.",
	start = function(a)
		local copper = FR.stations.copper
		local c = FR.CT.mining.gen(copper)
		c.title = "[Story] Guard the Coppervein Rock dig"
		c.waves = 3 + math.floor(FR.enemy.util)
		c.reward = 200
		c.duration = nil
		c.rep = {homestead = 8}
		c.raider = "redjacks"
		c.story = true
		c.on_complete = function()
			setFlag("starheart")
			local text = "Tom Reyes: " .. FR.sayQ("story_done_2", "Look at this core sample. Starheart ore. There's a fortune under our claims, and the Combine knows it.")
			if flag("paid_by_combine") or flag("transponder") then
				text = text .. "\nIt adds up now: the Combine is paying the Red Jacks to drive the settlers off."
			end
			FR.storyComplete(text, 0)
		end
		c.on_fail = function(cc, reason)
			if reason == "cancelled" then
				FR.storyAbortActive(true)
			else
				FR.storyFail(reason or "The rig was lost.")
			end
		end
		c.state = "offered"
		local ok, msg = FR.CT.mining.accept(c, carrier())
		c.state = "active"
		c.accepted_at = FR.now()
		table.insert(FR.contracts, c)
		a.data.contract = c
		FR.popup(msg, "Cyan")
	end,
	update = function(a, now)
		--	the contract drives itself; add a Combine "observer" during the last wave
		local c = a.data.contract
		if c ~= nil and c.waves_sent == c.waves and not a.data.observer then
			a.data.observer = true
			local m = c.miner
			if FR.valid(m) then
				local mx, my = m:getPosition()
				local obs = FR.spawnShip("combine", "Adder MK7", mx + 9000, my - 9000, "observer", 9)
				obs:setCallSign("HC Survey 12")
				obs:orderFlyTowardsBlind(mx + 6000, my - 6000)
				obs:setDescriptionForScanState("fullscan", "Combine survey ship. Its logs show it transmitting the rig's position to the raiders.")
				track(a, obs)
				FR.log("A Combine survey ship is watching the dig from a distance...", "Magenta")
			end
		end
	end,
	pirate_options = function(a, g, leader)
		askWhoPays(a, g, leader, "paid_by_combine")
	end,
	cleanup = function(a, success)
		cleanupShips(a)
	end,
	status = function(a)
		local c = a.data.contract
		if c == nil then
			return nil
		end
		return FR.CT.mining.status(c)
	end,
})

--------------------------------------------------------------------------
--	3. The Ledger
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "ledger",
	voice = "story_offer_3",
	title = "The Ledger",
	giver = "fort",
	character = "Marshal Ada Okafor",
	offer = "I believe you, Captain, but a judge won't without paper. The Combine keeps a payment ledger at the Assay Office. Every credit they paid the Red Jacks is in it. Get it, any way you can.",
	brief = "Calloway told Okafor what you found. Dock at the Assay Office and work the clerks, or intercept their courier, the Paymaster, on its run to Halvorsen Prime. Bring the ledger to Fort Corrigan.",
	accept_text = "Be careful. If Halvorsen learns what you're after, he'll come for you.",
	rumour = "The Combine's Paymaster courier runs between the Assay Office and Halvorsen Prime like clockwork.",
	start = function(a)
		local assay = FR.stations.assay
		local x, y = assay:getPosition()
		local courier = FR.spawnShip("combine", "Flavia Falcon", x + 2000, y + 1500, "courier", 12)
		courier:setCallSign("Paymaster")
		courier:orderDock(FR.stations.prime)
		courier.fr_comms = function() FR.ledgerCourierComms(a) end
		courier.fr_on_destroyed = function(s)
			if not flag("has_ledger") then
				local cx, cy = s:getPosition()
				local core = Artifact()
				core:setPosition(cx, cy)
				core:setModel("artifact4")
				core:allowPickup(true)
				core:setDescription("Armoured data core from the Paymaster")
				core:onPickUp(function(art, player)
					setFlag("has_ledger")
					FR.popup("You recovered the Paymaster's data core. The ledger is intact!", "Green")
				end)
				a.data.core = core
				FR.log("The Paymaster broke apart. Its armoured data core is drifting in the wreckage; fly through it to pick it up.", "Magenta")
			end
		end
		a.data.courier = courier
		track(a, courier)
		FR.setWaypoint(x, y)
	end,
	update = function(a, now)
		local cr = a.data.courier
		if FR.valid(cr) and cr:isDocked(FR.stations.prime) and not a.data.courier_returning then
			a.data.courier_returning = true
			FR.after(40, function()
				if FR.valid(cr) then
					cr:orderDock(FR.stations.assay)
					a.data.courier_returning = false
				end
			end)
		elseif FR.valid(cr) and cr:isDocked(FR.stations.assay) and not a.data.courier_returning then
			a.data.courier_returning = true
			FR.after(40, function()
				if FR.valid(cr) then
					cr:orderDock(FR.stations.prime)
					a.data.courier_returning = false
				end
			end)
		end
	end,
	station_options = function(a, st, p)
		if not flag("has_ledger") then
			if st.fr_key == "assay" and p:isDocked(st) then
				if not a.data.clerk_burned then
					local cost = math.floor(120 * FR.priceMult("combine"))
					addCommsReply(string.format("Slip a records clerk a bribe (%d credits)", cost), function()
						if not FR.spend(cost) then
							setCommsMessage("The clerk looks at your empty hand and walks away.")
							back()
							return
						end
						if FR.persuade(45 + FR.standing.combine / 3) then
							setFlag("has_ledger")
							setCommsMessage("A nervous clerk slides a data chip across the counter. " .. FR.sayQ("clerk_bribe_ok", "I never saw you.") .. "\nYou have the ledger.")
						else
							a.data.clerk_burned = true
							FR.changeStanding("combine", -8, "tried to bribe a Combine clerk")
							setCommsMessage("The clerk pockets your credits and hits the alarm. " .. FR.sayQ("clerk_bribe_fail", "Security! Security to records!") .. "\nCombine Security ships are launching!")
							local sx, sy = st:getPosition()
							local ships = FR.spawnFleet("combinesec", sx + 3000, sy + 3000, FR.encounterBudget(0.7), "security")
							for i, s in ipairs(ships) do
								s.fr_fair_game = true
								track(a, s)
							end
							FR.newGroup("combinesec", ships, {purpose = "hunt", target = carrier()})
						end
						back()
					end)
				end
				if not a.data.audit_tried then
					addCommsReply("Pose as Combine auditors", function()
						a.data.audit_tried = true
						if FR.persuade(30) then
							setFlag("has_ledger")
							setCommsMessage(FR.sayQ("audit_ok", "Auditors? Nobody tells us anything. Here, take whatever you need.") .. "\nYou walk out with the ledger.")
						else
							setCommsMessage(FR.sayQ("audit_fail", "Auditors don't fly Benedict carriers.") .. "\nThey won't fall for that again.")
						end
						back()
					end)
				end
			end
			return
		end
		--	Ledger in hand: who gets it?
		if st.fr_key == "fort" then
			addCommsReply("Give the ledger to Marshal Okafor", function()
				S().path = "law"
				setFlag("ledger_evidence")
				FR.changeStanding("marshals", 15, "delivered the ledger")
				FR.changeStanding("homestead", 5, "stood up to the Combine", true)
				setCommsMessage("Okafor reads in silence. " .. FR.sayQ("ledger_okafor", "Halvorsen... and Deputy Kane's name, right here, on the payroll. I'll need to move carefully."))
				FR.storyComplete("The ledger is in the hands of the law.", 200)
			end)
		elseif st.fr_key == "snakeeyes" then
			addCommsReply("Sell the ledger to Sable Voss", function()
				S().path = "outlaw"
				setFlag("ledger_evidence")
				FR.changeStanding("devils", 15, "sold the ledger to Sable")
				FR.changeStanding("marshals", -5, "withheld evidence", true)
				setCommsMessage("Sable Voss smiles. " .. FR.sayQ("ledger_sable", "Leverage. Halvorsen will dance for years. I'll keep a copy safe for you, in case you ever need it."))
				FR.storyComplete("The ledger belongs to the Dust Devils now, and you still have a copy.", 350)
			end)
		elseif st.fr_key == "prime" then
			addCommsReply("Sell the ledger back to Halvorsen", function()
				S().path = "mercenary"
				FR.changeStanding("combine", 15, "returned the ledger")
				FR.changeStanding("homestead", -10, "sold out the settlers", true)
				setCommsMessage("Director Halvorsen: " .. FR.sayQ("ledger_halvorsen", "A sensible crew. Your discretion is appreciated. And well paid.") .. "\nHis smile doesn't reach his eyes. (450 credits.)")
				FR.storyComplete("Halvorsen paid well. The settlers will never know... you hope.", 450)
			end)
		end
	end,
	cleanup = function(a, success)
		cleanupShips(a)
		if FR.valid(a.data.core) then
			a.data.core:destroy()
		end
	end,
	status = function(a)
		if flag("has_ledger") then
			return "deliver the ledger: Fort Corrigan (law), Snake Eyes (outlaw) or Halvorsen Prime (sell it back)"
		end
		return "get the ledger from the Assay Office or the Paymaster courier"
	end,
})
function FR.ledgerCourierComms(a)
	local cr = comms_target
	local shields = cr:getShieldLevel(0) / math.max(1, cr:getShieldMax(0))
	setCommsMessage("Paymaster: " .. FR.sayQ("paymaster_hail", "Combine courier on official business. Clear the lane.", {once = true}))
	if flag("has_ledger") then
		return
	end
	addCommsReply("\"Hand over your data core.\"", function()
		local chance = 10 + (shields < 0.25 and 55 or 0) + (cr:getHull() < cr:getHullMax() * 0.6 and 20 or 0)
		if FR.persuade(chance) then
			setFlag("has_ledger")
			FR.changeStanding("combine", -6, "robbed the Paymaster")
			setCommsMessage(FR.sayQ("paymaster_yield", "Don't shoot! Transferring the core!") .. "\nYou have the ledger.")
		else
			setCommsMessage(FR.sayQ("paymaster_refuse", "In your dreams.") .. "\n(Knock its shields down first. EMPs work nicely.)")
		end
	end)
end

--------------------------------------------------------------------------
--	4. Tin Star
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "tin_star",
	title = "Tin Star",
	giver = "fort",
	character = "Deputy Marshal Silas Kane",
	auto_start = true,
	start = function(a)
		local p = carrier()
		local px, py = p:getPosition()
		local x, y = FR.pointAround(px, py, 9000, 11000)
		local kane = FR.spawnShip("marshals", "Nirvana R5A", x, y, "kane", 20)
		kane:setCallSign("Deputy Kane")
		kane.fr_fair_game = true
		kane.fr_comms = function() FR.kaneComms(a) end
		local deputies = FR.spawnFleet("marshals", x + 800, y + 800, FR.encounterBudget(0.8), "deputy", {max_count = 3, max_single = 15})
		for i, d in ipairs(deputies) do
			d.fr_fair_game = true
			d.fr_comms = function() FR.kaneComms(a) end
			track(a, d)
			d:orderFlyFormation(kane, i * 700 - 1400, 800)
		end
		kane:orderFlyTowardsBlind(px, py)
		a.data.kane = kane
		a.data.deputies = deputies
		a.data.phase = "approach"
		track(a, kane)
		kane.fr_on_destroyed = function()
			setFlag("kane_dead")
			FR.storyComplete("Silas Kane is dead. Okafor sighs: " .. FR.sayQ("story_okafor_kane_dead", "I'd have preferred a trial.", {ambient = true}), 150)
		end
		kane.fr_on_captured = function()
			setFlag("kane_captured")
			FR.changeStanding("marshals", 10, "brought Kane in alive")
			FR.storyComplete("Silas Kane is in your brig. Okafor: " .. FR.sayQ("story_okafor_kane_caught", "Now we've got a witness.", {ambient = true}), 300)
		end
		FR.popup("Long-range sensors: a Marshal squadron led by Deputy Silas Kane is closing on the " .. FR.CARRIER_NAME .. ".", "Orange")
	end,
	update = function(a, now)
		local kane = a.data.kane
		if not FR.valid(kane) then
			if S().active == a then
				FR.storyComplete("Kane is gone.", 100)
			end
			return
		end
		if a.data.phase == "approach" then
			local px, py = carrier():getPosition()
			kane:orderFlyTowardsBlind(px, py)
			if distance(kane, carrier()) < 5500 then
				a.data.phase = "parley"
				local kx, ky = kane:getPosition()
				kane:orderFlyTowardsBlind(kx, ky)
				a.data.parley_deadline = now + 60 * FR.timer.mult
				a.data.next_hail = now
			end
		elseif a.data.phase == "parley" then
			if not a.data.hail_ok and now >= (a.data.next_hail or 0) then
				a.data.next_hail = now + 5
				a.data.hail_ok = kane:openCommsTo(carrier())
			end
			if now > a.data.parley_deadline then
				FR.kaneAttacks(a)
			end
		elseif a.data.phase == "flee" then
			local roost = FR.stations.roost
			if distance(kane, roost) < 9000 then
				setFlag("kane_escaped")
				kane:destroy()
				FR.storyComplete("Kane made it to Jackal's Roost. He's Mallory's problem now... or Mallory's ally.", 80)
			end
		end
	end,
	cleanup = function(a, success)
		for i, s in ipairs(a.ships) do
			if FR.valid(s) and s ~= a.data.kane then
				--	surviving deputies go back to normal duty
				s.fr_comms = nil
				s:setFaction(FR.F.marshals.name)
				s.fr_faction = "marshals"
				s:orderDock(FR.stations.fort)
				table.insert(FR.traffic, s)
				s.fr_dest = FR.stations.fort
			end
		end
		if FR.valid(a.data.kane) and not success then
			a.data.kane:destroy()
		end
	end,
	status = function(a)
		if a.data.phase == "flee" then
			return "stop Kane before he reaches Jackal's Roost (disable, hail to capture, or destroy)"
		end
		return "deal with Deputy Kane"
	end,
})
function FR.kaneFlees(a, text)
	local kane = a.data.kane
	a.data.phase = "flee"
	kane:setFaction(FR.F.outlaws.name)
	kane.fr_faction = "outlaws"
	kane:setDescription("Disgraced deputy on the run. Damage him and hail him to demand surrender, or destroy him.")
	kane:orderFlyTowardsBlind(FR.stations.roost:getPosition())
	kane:setImpulseMaxSpeed(70)
	for i, d in ipairs(a.data.deputies) do
		if FR.valid(d) then
			d.fr_comms = nil
			d:orderAttack(kane)
		end
	end
	FR.popup(text, "Magenta")
	local rx, ry = FR.stations.roost:getPosition()
	FR.setWaypoint(rx, ry)
end
function FR.kaneAttacks(a)
	a.data.phase = "fight"
	local kane = a.data.kane
	kane:setFaction(FR.F.pursuit.name)
	kane.fr_faction = "pursuit"
	kane:orderAttack(carrier())
	for i, d in ipairs(a.data.deputies) do
		if FR.valid(d) then
			d:setFaction(FR.F.pursuit.name)
			d.fr_faction = "pursuit"
			d:orderAttack(carrier())
		end
	end
	--	If Kane just said something on comms, the popup doesn't repeat it
	local said = a.data.no_attack_voice and "" or ("Kane: " .. FR.sayQ("kane_attack", "Then we do this the hard way!", {ambient = true}) .. "\n")
	FR.popup(said .. "(His deputies follow orders, but Okafor will understand. No standing penalty for this fight.)", "Red")
	--	Once Kane is beaten he runs
	kane.fr_on_damage = function(s)
		if a.data.phase == "fight" and s:getHull() < s:getHullMax() * 0.5 then
			FR.kaneFlees(a, "Kane breaks off and runs for Jackal's Roost! His deputies stand down.")
			for i, d in ipairs(a.data.deputies) do
				if FR.valid(d) then
					d:setFaction(FR.F.marshals.name)
					d.fr_faction = "marshals"
				end
			end
		end
	end
end
function FR.kaneComms(a)
	local kane = a.data.kane
	if not FR.valid(kane) then
		setCommsMessage("Static.")
		return
	end
	if a.data.phase == "flee" or a.data.phase == "fight" then
		local hull = kane:getHull() / kane:getHullMax()
		setCommsMessage("Kane: " .. FR.sayQ("kane_backoff", "Back off! You don't know who you're dealing with!", {quiet = a.data.backoff_voiced}))
		a.data.backoff_voiced = true
		if hull < 0.4 and comms_target == kane then
			addCommsReply("\"It's over, Kane. Power down and surrender.\"", function()
				if FR.persuade(40 + (1 - hull) * 50) then
					FR.shipSurrender(kane)
					kane.fr_wanted = nil
					setCommsMessage(FR.sayQ("kane_surrender", "Fine. FINE. Don't shoot.") .. "\nKane's engines go dark. Hail him again to take him aboard.")
				else
					setCommsMessage(FR.sayQ("kane_never", "Never!"))
				end
			end)
		end
		return
	end
	local said = FR.sayQ("kane_hail", "You're under arrest for theft of corporate property and conspiracy. Stand down and hand over that ledger.", {quiet = a.data.kane_voiced})
	a.data.kane_voiced = true
	setCommsMessage(string.format("Deputy Marshal Silas Kane: %s%s", said, S().path == "mercenary" and "\n(He doesn't seem to know you already sold it back.)" or ""))
	if S().path == "law" then
		addCommsReply("\"Okafor has the ledger, Kane. Your name's in it. Deputies, ask him why.\"", function()
			if FR.persuade(50 + FR.standing.marshals / 4) then
				setCommsMessage("A deputy cuts in: " .. FR.sayQ("kane_deputy", "Is that true, Silas?") .. "\nA long silence. Then Kane's engines flare.")
				FR.kaneFlees(a, "Kane's own deputies turn on him! He's running for Jackal's Roost. Catch him!")
			else
				setCommsMessage(FR.sayQ("kane_lies", "Lies! Deputies, weapons free!"))
				a.data.no_attack_voice = true
				FR.kaneAttacks(a)
			end
		end)
	elseif S().path == "outlaw" then
		addCommsReply("Transmit Sable's copy of the ledger to his deputies", function()
			if FR.persuade(45 + FR.standing.devils / 5) then
				setCommsMessage(FR.sayQ("kane_exposed", "Where did you get that? Deputies, don't listen!") .. "\nThey listen. Kane runs.")
				FR.kaneFlees(a, "The deputies saw the payroll. Kane is fleeing for Jackal's Roost!")
			else
				setCommsMessage(FR.sayQ("kane_forgeries", "Forgeries! Take them!"))
				a.data.no_attack_voice = true
				FR.kaneAttacks(a)
			end
		end)
	else
		addCommsReply("\"Call Halvorsen. We had a deal.\"", function()
			setCommsMessage("Kane laughs. " .. FR.sayQ("kane_halvorsen", "Halvorsen says he's never heard of you. Loose ends, Captain."))
			a.data.no_attack_voice = true
			FR.kaneAttacks(a)
		end)
	end
	addCommsReply("Surrender (lose 25% of your credits; Kane lets you go)", function()
		local fine = math.floor(FR.credits() * 0.25)
		FR.addCredits(-fine, "Kane's 'fine'")
		setFlag("kane_free")
		setCommsMessage("Kane smirks. " .. FR.sayQ("kane_free", "Smart. Stay out of the Combine's business.") .. "\nHis squadron departs.")
		FR.storyComplete("You lived to fight another day. Kane is still out there, and so is the truth.", 0)
	end)
	addCommsReply("\"Come and get it.\" (fight)", function()
		setCommsMessage(FR.sayQ("kane_gladly", "Gladly."))
		a.data.no_attack_voice = true
		FR.kaneAttacks(a)
	end)
end

--------------------------------------------------------------------------
--	5. Sanctuary
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "sanctuary",
	voice = "story_offer_5",
	title = "Sanctuary",
	giver = "mesa",
	character = "Governor Ruth Calloway",
	offer = "Captain, the Red Jacks have seized Prairie Dome. Forty people, the clinic, everything. Mallory himself is out there. Please. Get our people back.",
	brief = "Prairie Dome is in the west. The Red Jacks have jammed the station so nobody can jump in close, and Mallory is out there in his flagship. Free the hostages any way you can.",
	accept_note = "Prairie Dome is in the west. God speed.",
	duration = 1800,
	rumour = "They say Red Jack Mallory hates being anybody's hired gun. Someone ought to tell him who's really holding the leash.",
	start = function(a)
		local pr = FR.stations.prairie
		pr.fr_story_lock = true
		local x, y = pr:getPosition()
		local jammer = WarpJammer()
		jammer:setPosition(x + 1500, y + 1000)
		jammer:setFaction(FR.F.redjacks.name)
		jammer:setRange(12000)
		jammer:setCallSign("Red Jack jammer")
		a.data.jammer = jammer
		local flagship_t = FR.encounterBudget(1.2) >= 90 and "Starhammer II" or "Stalker Q7"
		local mallory = FR.spawnShip("redjacks", flagship_t, x - 2500, y + 2000, "mallory", flagship_t == "Starhammer II" and 70 or 25)
		mallory:setCallSign("Mallory's Dog")
		mallory.fr_comms = function() FR.malloryComms(a) end
		local guards = FR.spawnFleet("redjacks", x + 2500, y - 1500, FR.encounterBudget(0.9), "guard")
		local all = {mallory}
		for i, s in ipairs(guards) do
			table.insert(all, s)
		end
		local g = FR.newGroup("redjacks", all, {purpose = "hostage", state = "guard", target = carrier(), on_resolved = function(gg, result)
			local map = {wiped = "assault", surrendered = "assault", threatened = "threat", bluffed = "threat", friends = "threat", paid = "ransom", cargo = "ransom"}
			if map[result] ~= nil then
				FR.sanctuaryFreed(a, map[result])
			end
		end})
		g.leader = mallory
		g.state = "guard"
		g.no_hail = true
		a.data.group = g
		a.data.mallory = mallory
		for i, s in ipairs(all) do
			track(a, s)
		end
		track(a, jammer)
		FR.setWaypoint(x, y)
	end,
	update = function(a, now)
		local g = a.data.group
		--	Mallory's crew hails once when the players arrive
		if g ~= nil and g.state == "parley" and not a.data.hailed and FR.valid(a.data.mallory) then
			a.data.hailed = true
			a.data.mallory:openCommsTo(carrier())
		end
		if a.data.freed then
			return
		end
		if not FR.valid(a.data.mallory) and #FR.groupShips(g) == 0 then
			FR.sanctuaryFreed(a, "assault")
		end
	end,
	on_deadline = function(a)
		FR.changeStanding("homestead", -10, "Prairie Dome abandoned")
		FR.storyFail("Mallory got tired of waiting and moved the hostages. Calloway will ask again.")
	end,
	cleanup = function(a, success)
		FR.stations.prairie.fr_story_lock = nil
		if FR.valid(a.data.jammer) then
			a.data.jammer:destroy()
		end
		if not success then
			cleanupShips(a)
		end
	end,
	status = function(a)
		return "free the hostages at Prairie Dome"
	end,
})
function FR.sanctuaryFreed(a, how)
	if a.data.freed then
		return
	end
	a.data.freed = true
	setFlag("sanctuary_" .. how)
	FR.changeStanding("homestead", 12, "freed Prairie Dome")
	local text = {
		assault = "You broke the Red Jack blockade by force. Prairie Dome is free.",
		ransom = "The ransom was paid. Prairie Dome is free, and the Red Jacks are richer.",
		kane = "Mallory took Kane in trade. You suspect Kane won't enjoy that.",
		turned = "Mallory read the ledger and swore. The Red Jacks are done taking Halvorsen's money.",
		threat = "Mallory decided the hostages weren't worth his ship.",
	}
	FR.storyComplete(text[how] or "Prairie Dome is free.", 250)
end
function FR.malloryComms(a)
	local m = a.data.mallory
	local g = a.data.group
	if a.data.freed then
		setCommsMessage("Mallory: " .. FR.sayQ("mallory_square", "We're square. Don't push it.", {once = true}))
		return
	end
	setCommsMessage("'Red' Jack Mallory: " .. FR.sayQ("mallory_hail", "So you're the carrier everyone's talking about. Prairie Dome is mine, until somebody makes it worth my while to leave.", {quiet = a.data.mallory_voiced})
		.. "\n(He wants 400 credits. Or impress him.)")
	a.data.mallory_voiced = true
	local function leave(how, text)
		setCommsMessage(text)
		FR.resolveGroup(g, "deal", "leaving")
		FR.sanctuaryFreed(a, how)
	end
	addCommsReply("Pay the ransom (400 credits)", function()
		if FR.spend(400) then
			FR.changeStanding("redjacks", 6, "paid Mallory's ransom")
			leave("ransom", FR.sayQ("mallory_ransom", "Pleasure doing business. Tell Calloway her people are fine. Mostly."))
		else
			setCommsMessage(FR.sayQ("mallory_broke", "Don't waste my time."))
		end
	end)
	if flag("kane_captured") and not flag("kane_traded") then
		addCommsReply("\"I've got Deputy Kane in my brig. He's been selling you out to the Combine.\"", function()
			setFlag("kane_traded")
			FR.changeStanding("marshals", -8, "handed a prisoner to pirates")
			leave("kane", "Mallory's eyes narrow. " .. FR.sayQ("mallory_kane", "Kane. Oh, I've wanted a word with Kane. Deal."))
		end)
	end
	if (flag("ledger_evidence") or flag("paid_by_combine")) and not a.data.turn_tried then
		addCommsReply("\"The Combine's ledger has your name on its 'liquidate' list, Mallory.\"", function()
			a.data.turn_tried = true
			if FR.persuade(55 + FR.standing.redjacks / 3 + (flag("ledger_evidence") and 15 or 0)) then
				setFlag("mallory_turned")
				FR.standing.redjacks = math.max(FR.standing.redjacks, -10)
				FR.applyRelation("redjacks")
				leave("turned", "Mallory reads the ledger. A long pause. " .. FR.sayQ("mallory_turned", "That snake. Fine. The Red Jacks have no quarrel with you, carrier. Halvorsen's another matter."))
			else
				setCommsMessage(FR.sayQ("mallory_paper", "Paper can say anything. Try harder, or pay."))
			end
		end)
	end
	if not a.data.threat_tried then
		addCommsReply("\"Leave now, or we level your fleet.\"", function()
			a.data.threat_tried = true
			local ratio = FR.playerPower() / math.max(1, FR.groupStrength(g))
			if FR.persuade(15 + (ratio - 1) * 35) then
				leave("threat", "Mallory studies your carrier for a long moment. " .. FR.sayQ("mallory_threat", "Not today. Mount up!"))
			else
				setCommsMessage(FR.sayQ("mallory_dare", "Ha! Come try it."))
				FR.resolveGroup(g, "refused", "fight")
			end
		end)
	end
	addCommsReply("\"We'll take them back by force.\" (fight)", function()
		setCommsMessage(FR.sayQ("mallory_fight", "Then come on!"))
		FR.resolveGroup(g, "refused", "fight")
	end)
end

--------------------------------------------------------------------------
--	6. Rally the Reach
--------------------------------------------------------------------------
FR.ALLY_DEFS = {
	homestead =	{station = "mesa",			label = "Mesa militia",			budget = 30,	auto = true},
	marshals =	{station = "fort",			label = "Reach Marshals",		budget = 50,	need = 25,	cost = 200},
	free =		{station = "lastchance",	label = "Lucky Abara's gunboats",	budget = 35,	need = 20,	cost = 150},
	devils =	{station = "snakeeyes",		label = "Dust Devil raiders",	budget = 40,	need = 15,	cost = 250},
	redjacks =	{station = "roost",			label = "Red Jack Gang",		budget = 55,	need = 999,	cost = nil},
}
table.insert(FR.STORY, {
	id = "rally",
	voice = "story_offer_6",
	title = "Rally the Reach",
	giver = "mesa",
	character = "Governor Ruth Calloway",
	offer = "It's happening. Halvorsen has hired every gun he could find, and his dreadnought is coming for Mesa Skyport. We can't win alone. Rally whoever will stand with us.",
	brief = "Halvorsen filed an 'eviction order'. His dreadnought, the Iron Prospector, will move on Mesa Skyport soon. Ask the Marshals, Last Chance, maybe even the Dust Devils for help. Tell Calloway when you're ready, or the battle starts when he arrives.",
	accept_note = "Calloway starts handing out rifles.",
	duration = 1500,
	start = function(a)
		S().allies = S().allies or {}
		S().allies.homestead = true
		FR.popup("Visit faction stations and ask for help against the Combine. When you're ready, tell Calloway at Mesa Skyport, or the battle starts when time runs out.", "Cyan")
	end,
	station_options = function(a, st, p)
		local key = st.fr_faction
		local def = FR.ALLY_DEFS[key]
		if st.fr_key == "mesa" then
			addCommsReply("\"We're ready. Let them come.\"", function()
				FR.storyComplete(FR.allySummary(), 0, 5)
				setCommsMessage("Calloway: " .. FR.sayQ("rally_ready", "Then we stand together. Battle stations."))
			end)
		end
		if def == nil or def.station ~= st.fr_key or S().allies[key] then
			return
		end
		addCommsReply("Ask the " .. FR.F[key].label .. " to stand against the Combine", function()
			if key == "redjacks" then
				if flag("mallory_turned") then
					S().allies.redjacks = true
					setCommsMessage("Mallory: " .. FR.sayQ("mallory_join", "Halvorsen used us. I'll enjoy this.") .. "\nThe Red Jacks will fight.")
				else
					setCommsMessage(FR.sayQ("mallory_scoff", "Fight for homesteaders? Ha!"))
				end
				back()
				return
			end
			local willing = FR.standing[key] >= def.need or (key == "marshals" and S().path == "law") or (key == "devils" and S().path == "outlaw")
			if willing then
				S().allies[key] = true
				setCommsMessage(FR.sayQ("ally_join_" .. key, "Count us in.") .. string.format("\nThe %s will send ships to Mesa Skyport.", def.label))
			else
				setCommsMessage(FR.sayQ("ally_ask_" .. key, "That's a big ask.")
					.. string.format("\n(Your standing with them isn't high enough yet. They might be persuaded for %d credits.)", def.cost))
				addCommsReply(string.format("Pay %d credits", def.cost), function()
					if FR.spend(def.cost) then
						S().allies[key] = true
						setCommsMessage(FR.sayQ("ally_paid_" .. key, "Money talks.") .. string.format("\nThe %s will fight.", def.label))
					else
						setCommsMessage(FR.sayQ("ally_broke_" .. key, "You don't have it."))
					end
					back()
				end)
				addCommsReply("Appeal to their better nature", function()
					if FR.persuade(25 + FR.standing[key] / 2) then
						S().allies[key] = true
						setCommsMessage("A long pause. " .. FR.sayQ("ally_appeal_ok_" .. key, "Damn it. Alright. We're in."))
					else
						setCommsMessage(FR.sayQ("ally_appeal_fail_" .. key, "Better nature's not on the menu."))
					end
					back()
				end)
			end
			back()
		end)
	end,
	on_deadline = function(a)
		FR.storyComplete("Time's up. The Combine fleet is moving.\n" .. FR.allySummary(), 0, 5)
	end,
	status = function(a)
		local n = 0
		for k, v in pairs(S().allies or {}) do
			if v then
				n = n + 1
			end
		end
		return string.format("%d allies rallied; tell Calloway when ready", n)
	end,
})
function FR.allySummary()
	local names = {}
	for k, v in pairs(S().allies or {}) do
		if v and FR.ALLY_DEFS[k] ~= nil then
			table.insert(names, FR.ALLY_DEFS[k].label)
		end
	end
	return "Allies: " .. (#names > 0 and table.concat(names, ", ") or "none")
end

--------------------------------------------------------------------------
--	7. Showdown at Mesa Skyport
--------------------------------------------------------------------------
table.insert(FR.STORY, {
	id = "showdown",
	title = "Showdown at Mesa Skyport",
	giver = "mesa",
	character = "Governor Ruth Calloway",
	auto_start = true,
	start = function(a)
		local mesa = FR.stations.mesa
		mesa.fr_story_lock = true
		FR.suppress_ambient = true
		local mx, my = mesa:getPosition()
		--	Allies muster at Mesa
		a.data.allies = {}
		for key, on in pairs(S().allies or {}) do
			local def = FR.ALLY_DEFS[key]
			if on and def ~= nil then
				local ax, ay = FR.pointAround(mx, my, 3000, 5000)
				--	Red Jack allies fly under a neutral flag so they don't shoot the militia
				local fleet_faction = key == "redjacks" and "free" or key
				local ships = FR.spawnFleet(fleet_faction, ax, ay, def.budget, "ally", {roster = key})
				for i, s in ipairs(ships) do
					s.fr_fair_game = false
					s:orderDefendTarget(mesa)
					track(a, s)
				end
			end
		end
		--	The Combine fleet
		local px, py = FR.stations.prime:getPosition()
		local dx, dy = px - mx, py - my
		local len = math.sqrt(dx * dx + dy * dy)
		local sx, sy = mx + dx / len * 26000, my + dy / len * 26000
		local flagship_t = FR.enemy.util >= 2 and "Dreadnought" or "Starhammer II"
		local iron = FR.spawnShip("combinesec", flagship_t, sx, sy, "ironprospector", flagship_t == "Dreadnought" and 80 or 70)
		iron:setCallSign("Iron Prospector")
		iron.fr_fair_game = true
		iron.fr_comms = function() FR.halvorsenComms(a) end
		iron:orderAttack(mesa)
		iron.fr_on_destroyed = function()
			FR.showdownVictory(a, "war")
		end
		iron.fr_on_captured = function()
			FR.showdownVictory(a, "exile")
		end
		a.data.iron = iron
		track(a, iron)
		local ally_count = 0
		for k, v in pairs(S().allies or {}) do
			if v then
				ally_count = ally_count + 1
			end
		end
		a.data.ally_count = ally_count
		local budget = FR.encounterBudget(1.4) + 25 * ally_count
		a.data.wave2_budget = budget * 0.5
		local ships = FR.spawnFleet("combinesec", sx + 2000, sy + 2000, budget * 0.6, "combine_fleet")
		for i, s in ipairs(ships) do
			s.fr_fair_game = true
			s:orderAttack(mesa)
			track(a, s)
		end
		a.data.wave2_at = FR.now() + 180 * FR.timer.mult
		FR.banner("The Iron Prospector and the Combine fleet are moving on Mesa Skyport!", 8)
		FR.setWaypoint(mx, my)
	end,
	update = function(a, now)
		local mesa = FR.stations.mesa
		if a.data.done then
			return
		end
		if mesa:getHull() < mesa:getHullMax() * 0.15 then
			FR.storyFail("Mesa Skyport has fallen. The settlers evacuate to Prairie Dome. Calloway will try again with whoever is left.", 300)
			return
		end
		if a.data.wave2_at ~= nil and now > a.data.wave2_at then
			a.data.wave2_at = nil
			local px, py = FR.stations.prime:getPosition()
			local ships = FR.spawnFleet("combinesec", px - 20000, py + 15000, a.data.wave2_budget, "combine_fleet")
			for i, s in ipairs(ships) do
				s.fr_fair_game = true
				s:orderAttack(mesa)
				track(a, s)
			end
			FR.popup("Second Combine wave inbound!", "Orange")
		end
	end,
	cleanup = function(a, success)
		FR.stations.mesa.fr_story_lock = nil
		FR.suppress_ambient = false
		FR.stations.mesa:setHull(FR.stations.mesa:getHullMax())
		cleanupShips(a)
	end,
	status = function(a)
		local iron = a.data.iron
		local mesa = FR.stations.mesa
		local s = string.format("defend Mesa Skyport (hull %d%%)", math.floor(100 * mesa:getHull() / mesa:getHullMax()))
		if FR.valid(iron) then
			s = s .. string.format(", Iron Prospector hull %d%%", math.floor(100 * iron:getHull() / iron:getHullMax()))
		end
		return s
	end,
})
function FR.halvorsenComms(a)
	local iron = a.data.iron
	local hull = iron:getHull() / iron:getHullMax()
	setCommsMessage("Director Elias Halvorsen: " .. FR.sayQ("halvorsen_hail", "This is a lawful eviction, Captain. Those claims belong to the Combine. Stand aside and you'll be paid handsomely.", {quiet = a.data.halvorsen_voiced}))
	a.data.halvorsen_voiced = true
	local evidence = flag("ledger_evidence")
	if evidence then
		addCommsReply("Broadcast the ledger to the whole Reach", function()
			if hull < 0.6 or a.data.ally_count >= 3 then
				setCommsMessage("Every screen in the Reach lights up with the Combine's payroll: Red Jack bounties, Kane's bribes, the starheart survey.\nHalvorsen: "
					.. FR.sayQ("halvorsen_exposed", "Cut that transmission! Cut it now!") .. "\nWithin minutes the Combine board relieves Halvorsen of command.")
				FR.showdownVictory(a, "peace")
			else
				setCommsMessage("Halvorsen sneers. " .. FR.sayQ("halvorsen_forgeries", "Forgeries. Nobody will listen to you.")
					.. "\nNobody's ready to listen yet. (Damage the Iron Prospector, or bring more allies, then try again.)")
			end
		end)
	end
	if hull < 0.4 then
		addCommsReply("\"It's over, Elias. Surrender and stand trial.\"", function()
			if FR.persuade(30 + a.data.ally_count * 10 + (1 - hull) * 30) then
				setCommsMessage("A long silence. " .. FR.sayQ("halvorsen_surrender", "Very well. I'll want my lawyers."))
				FR.showdownVictory(a, "exile")
			else
				setCommsMessage(FR.sayQ("halvorsen_refuse", "I'd sooner see this ship burn."))
			end
		end)
	end
	addCommsReply("\"Mesa Skyport isn't for sale.\"", function()
		setCommsMessage(FR.sayQ("halvorsen_mock", "Everything is for sale, Captain. Some things just cost lives."))
	end)
end
function FR.showdownVictory(a, how)
	if a.data.done then
		return
	end
	a.data.done = true
	setFlag("ending_" .. how)
	--	Combine fleet stands down
	for i, s in ipairs(a.ships) do
		if FR.valid(s) and s.fr_faction == "combinesec" and s ~= a.data.iron then
			s:orderFlyTowardsBlind(FR.stations.prime:getPosition())
		end
	end
	FR.standing.combine = math.max(FR.standing.combine, 0)
	FR.applyRelation("combine")
	FR.changeStanding("homestead", 20, "saved Mesa Skyport")
	local path = S().path or "law"
	--	Narration, then who says the spoken line (ending_<how>, epilogue_<path>)
	local epilogue = {
		law = "Marshal Okafor files charges that will take years to try, and offers your crew a standing commission.",
		outlaw = "Sable Voss sends a bottle of real whiskey and a note. The settlers keep their claims, and the Dust Devils own a piece of every deal in the Reach.",
		mercenary = "Halvorsen's money is still in your account, and the settlers still don't know. The Reach is free of him either way. Some debts are paid in silence.",
	}
	local epilogue_who = {law = "Okafor", outlaw = "Sable's note", mercenary = "Calloway"}
	local how_text = {
		war = "The Iron Prospector breaks apart over Mesa. Halvorsen goes down with his ship.",
		peace = "The ledger did what guns couldn't. Halvorsen is escorted off his own flagship by his own security.",
		exile = "Halvorsen surrenders and is taken into custody.",
	}
	local how_who = {war = "Calloway", peace = "Okafor", exile = "Okafor"}
	FR.banner("Mesa Skyport stands! The Starheart Claim is complete.", 12)
	local said_how = FR.sayQ("ending_" .. how, nil, {ambient = true})
	local said_path = FR.sayQ("epilogue_" .. path, nil, {ambient = true})
	if said_how ~= "" then
		how_text[how] = (how_text[how] or "") .. "\n" .. (how_who[how] or "Calloway") .. ": " .. said_how
	end
	if said_path ~= "" then
		epilogue[path] = (epilogue[path] or "") .. "\n" .. (epilogue_who[path] or "Calloway") .. ": " .. said_path
	end
	FR.stats.story_complete = true
	FR.storyComplete(string.format("%s\n\n%s\n\nThe story is over, but the Reach isn't. Keep flying: contracts, bounties and trouble never run out.", how_text[how] or "", epilogue[path] or ""), 600)
end
