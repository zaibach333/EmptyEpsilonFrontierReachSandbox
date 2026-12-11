--	Frontier Reach - hired wingmen
--
--	Mercenary fighters and escort ships, hired at a few stations and paid by
--	the minute while they're out working:
--		fighters	bill only while launched (they ride in the hangar for free)
--		escorts		bill while the carrier is away from a station
--	When the money runs out, or the crew dismisses them, they say goodbye.
--	A fighter is picked up by a mercenary tender that jumps in, takes it
--	aboard and jumps out; an escort ship simply jumps away.
--	Wingmen follow your jumps, and don't count toward enemy fleet sizes.

FR.MERC_TYPES = {
	hornet =	{kind = "fighter",	template = "MU52 Hornet",	label = "MU52 Hornet fighter",	rate = 8,	strength = 5},
	lindworm =	{kind = "fighter",	template = "WX-Lindworm",	label = "WX-Lindworm bomber",	rate = 10,	strength = 7},
	adder =		{kind = "escort",	template = "Adder MK5",		label = "Adder MK5 gunboat",	rate = 4,	strength = 7},
	phobos =	{kind = "escort",	template = "Phobos T3",		label = "Phobos T3 frigate",	rate = 6,	strength = 15},
}
FR.MERC_ORDER = {"hornet", "lindworm", "adder", "phobos"}
--	Which stations have a hiring hall, and what they offer
FR.MERC_HALLS = {
	lastchance = {"hornet", "lindworm", "adder", "phobos"},
	fort = {"hornet", "phobos"},
	snakeeyes = {"lindworm", "adder"},
	mesa = {"adder"},
}
FR.MERC_MAX = 3
FR.MERC_BILL_EVERY = 15		--seconds between charges
FR.MERC_STOW_RANGE = 1200	--a recalled fighter lands when this close to the carrier
FR.MERC_CALLSIGNS = {"Kestrel", "Wildcard", "Dusty", "Lucky Seven", "Hawk", "Nova", "Rook", "Sundance", "Vega", "Bandit Queen", "Mule", "Long Haul"}

FR.mercs = {}
FR.merc_counter = 0

local function rateFor(e)
	return math.max(1, math.floor(FR.MERC_TYPES[e.type].rate * (e.price_mult or 1) + 0.5))
end
function FR.mercRate(e)
	return rateFor(e)
end
local function isFighter(e)
	return FR.MERC_TYPES[e.type].kind == "fighter"
end
function FR.mercBillable(e)
	if e.state == "leaving" or e.state == "gone" then
		return false
	end
	if isFighter(e) then
		return e.state ~= "docked"
	end
	local c = FR.carrier
	if not FR.valid(c) then
		return true
	end
	local ok, d = pcall(function() return c:getDockedWith() end)
	return not (ok and d ~= nil)
end

--------------------------------------------------------------------------
--	Spawning and stowing
--------------------------------------------------------------------------
local function spawnMercShip(e, x, y)
	local def = FR.MERC_TYPES[e.type]
	local s = FR.spawnShip("player", def.template, x, y, "merc", def.strength)
	s:setCallSign(e.name)
	s.fr_merc = e
	s.fr_comms = function() FR.mercComms(e) end
	s:setHull(s:getHullMax() * FR.clamp(e.hull or 1, 0.2, 1))
	s.fr_on_destroyed = function()
		FR.mercLost(e)
	end
	e.ship = s
	FR.mercOrders(e)
	return s
end
function FR.mercOrders(e)
	local s, c = e.ship, FR.carrier
	if not FR.valid(s) or not FR.valid(c) then
		return
	end
	if e.state == "recall" then
		s:orderFlyTowardsBlind(c:getPosition())
	elseif e.state == "out" then
		s:orderDefendTarget(c)
	end
end
--	A fighter lands in the hangar: the ship is put away, its hull remembered
local function stow(e)
	if FR.valid(e.ship) then
		e.hull = e.ship:getHull() / math.max(1, e.ship:getHullMax())
		e.ship.fr_on_destroyed = nil
		e.ship:destroy()
	end
	e.ship = nil
	e.state = "docked"
	FR.log(string.format("%s is back in the hangar. (Not billed while docked.)", e.name), "Cyan")
	FR.mercButtons()
end
function FR.mercLaunch(e)
	local c = FR.carrier
	if e.state ~= "docked" or not FR.valid(c) then
		return false
	end
	local x, y = c:getPosition()
	local nx, ny = FR.pointAround(x, y, 400, 700)
	e.state = "out"
	spawnMercShip(e, nx, ny)
	FR.log(string.format("%s: %s", e.name, FR.sayQ("merc_launch", "Launching. I've got your six.", {ambient = true})), "Cyan")
	FR.mercButtons()
	return true
end
function FR.mercRecall(e)
	if e.state ~= "out" or not isFighter(e) then
		return false
	end
	e.state = "recall"
	FR.mercOrders(e)
	FR.log(string.format("%s: %s", e.name, FR.sayQ("merc_recall", "Coming home.", {ambient = true})), "Cyan")
	FR.mercButtons()
	return true
end

--------------------------------------------------------------------------
--	Hiring
--------------------------------------------------------------------------
function FR.activeMercs()
	local out = {}
	for i, e in ipairs(FR.mercs) do
		if e.state ~= "gone" and e.state ~= "leaving" then
			table.insert(out, e)
		end
	end
	return out
end
function FR.hireMerc(type_id, station)
	local def = FR.MERC_TYPES[type_id]
	local c = FR.carrier
	if def == nil or not FR.valid(c) then
		return false, "No ship to fly with."
	end
	if #FR.activeMercs() >= FR.MERC_MAX then
		return false, string.format("You already have %d wingmen. Dismiss one first.", FR.MERC_MAX)
	end
	local mult = FR.valid(station) and FR.priceMult(station.fr_faction) or 1
	local e = {type = type_id, price_mult = mult, owed = 0, hull = 1}
	local fee = rateFor(e)
	if not FR.spend(fee) then
		return false, string.format("The first minute is paid up front: %d credits.", fee)
	end
	FR.merc_counter = FR.merc_counter + 1
	e.id = FR.merc_counter
	e.name = "Merc " .. FR.MERC_CALLSIGNS[(FR.merc_counter - 1) % #FR.MERC_CALLSIGNS + 1]
	--	Fighters start in the hangar; escorts form up off the carrier
	if def.kind == "fighter" then
		e.state = "docked"
	else
		e.state = "out"
		local x, y = c:getPosition()
		local nx, ny = FR.pointAround(x, y, 1200, 1600)
		spawnMercShip(e, nx, ny)
	end
	table.insert(FR.mercs, e)
	FR.mercButtons()
	return true, e, fee
end

--	Station menu: the hiring hall
function FR.mercHallComms()
	local st = comms_target
	local offer = FR.MERC_HALLS[st.fr_key or ""] or {}
	local lines = {string.format("Hiring hall, %s. Wingmen are paid by the minute while they're out working:", st:getCallSign()),
		"fighters only while launched (free in your hangar), escort ships whenever you're away from a station.",
		string.format("Wingmen: %d of %d. Credits: %d.", #FR.activeMercs(), FR.MERC_MAX, FR.credits())}
	setCommsMessage(table.concat(lines, "\n"))
	for i, id in ipairs(FR.MERC_ORDER) do
		local listed = false
		for j, o in ipairs(offer) do
			if o == id then
				listed = true
			end
		end
		if listed then
			local def = FR.MERC_TYPES[id]
			local rate = math.max(1, math.floor(def.rate * FR.priceMult(st.fr_faction) + 0.5))
			addCommsReply(string.format("Hire a %s (%d cr/min)", def.label, rate), function()
				local ok, e, fee = FR.hireMerc(id, st)
				if not ok then
					setCommsMessage(e)
				else
					setCommsMessage(string.format("%s: %s\n(%s signed on. %d credits paid for the first minute. %s)", e.name,
						FR.sayQ("merc_hired", "Contract's signed. Where do you need me, Captain?"), e.name, fee,
						isFighter(e) and "They're waiting in your hangar: launch them from Relay or Comms." or "They're forming up on the carrier."))
				end
				addCommsReply("Back", FR.mercHallComms)
			end)
		end
	end
	addCommsReply("Back", commsStation)
end

--------------------------------------------------------------------------
--	Leaving
--------------------------------------------------------------------------
local function jumpOut(s)
	if FR.valid(s) then
		local x, y = s:getPosition()
		ElectricExplosionEffect():setPosition(x, y):setSize(300)
		s.fr_on_destroyed = nil
		s:destroy()
	end
end
--	reason: "dismissed" or "broke"
function FR.mercLeave(e, reason)
	if e.state == "leaving" or e.state == "gone" then
		return
	end
	local c = FR.carrier
	--	A docked fighter launches first, so it can fly over to its ride
	if e.state == "docked" then
		if FR.valid(c) then
			local x, y = c:getPosition()
			local nx, ny = FR.pointAround(x, y, 400, 700)
			spawnMercShip(e, nx, ny)
		end
	end
	e.state = "leaving"
	e.owed = 0
	local said = FR.sayQ(reason == "broke" and "merc_broke" or "merc_bye", "Well, here's where I leave you. Nice doing business!", {ambient = true})
	FR.popup(string.format("%s: %s", e.name, said), "Cyan")
	FR.mercButtons()
	local s = e.ship
	if not FR.valid(s) then
		e.state = "gone"
		return
	end
	if not isFighter(e) then
		--	Escort: break off and jump away
		local x, y = s:getPosition()
		local cx, cy = x - 1000, y
		if FR.valid(c) then
			cx, cy = c:getPosition()
		end
		s:orderFlyTowardsBlind(x + (x - cx) * 2, y + (y - cy) * 2)
		FR.after(8, function()
			jumpOut(e.ship)
			e.state = "gone"
		end)
		return
	end
	--	Fighter: a tender jumps in, takes it aboard and jumps out again
	local x, y = s:getPosition()
	local tx, ty = FR.pointAround(x, y, 2500, 3000)
	local tender = FR.spawnShip("player", "Jump Carrier", tx, ty, "merc_tender", 0)
	tender:setCallSign("Merc Tender " .. e.id)
	tender.fr_comms = function() setCommsMessage("\"Just here for our pilot. We'll be gone in a minute.\"") end
	tender:orderStandGround()
	ElectricExplosionEffect():setPosition(tx, ty):setSize(500)
	e.tender = tender
	FR.log(string.format("%s: %s", tender:getCallSign(), FR.sayQ("merc_pickup", "Tender here. Come on home, we've got your berth ready.", {ambient = true})), "Cyan")
	s:orderDock(tender)
	e.leave_started = FR.now()
end

--	Destroyed in action
function FR.mercLost(e)
	if e.state == "gone" then
		return
	end
	local was_leaving = e.state == "leaving"
	e.state = "gone"
	e.ship = nil
	if FR.valid(e.tender) then
		local t = e.tender
		FR.after(4, function() jumpOut(t) end)
	end
	if not was_leaving then
		FR.popup(string.format("Crew: %s\n%s has been destroyed. Their contract ends with them.",
			FR.sayQ("merc_lost", "We lost a wingman, Captain.", {ambient = true}), e.name), "Red")
	end
	FR.mercButtons()
end

--------------------------------------------------------------------------
--	Every second: billing, landing recalled fighters, the tender pickup
--------------------------------------------------------------------------
function FR.updateMercs()
	local c = FR.carrier
	local now = FR.now()
	local due_total = 0
	for i, e in ipairs(FR.mercs) do
		if e.state == "recall" and FR.valid(e.ship) and FR.valid(c) then
			if distance(e.ship, c) < FR.MERC_STOW_RANGE then
				stow(e)
			else
				e.ship:orderFlyTowardsBlind(c:getPosition())
			end
		elseif e.state == "leaving" and isFighter(e) then
			local s, t = e.ship, e.tender
			local aboard = not FR.valid(s) or (FR.valid(t) and (s:isDocked(t) or distance(s, t) < 700)) or now - (e.leave_started or now) > 45
			if aboard and not e.picked_up then
				e.picked_up = true
				if FR.valid(s) then
					s.fr_on_destroyed = nil
					s:destroy()
				end
				e.ship = nil
				FR.after(4, function()
					jumpOut(t)
					e.state = "gone"
				end)
			end
		end
		if FR.mercBillable(e) then
			e.owed = (e.owed or 0) + rateFor(e) / 60
			due_total = due_total + rateFor(e) / 60
		end
	end
	--	Settle up every few seconds; whoever can't be paid leaves
	if now >= (FR.merc_next_bill or 0) then
		FR.merc_next_bill = now + FR.MERC_BILL_EVERY
		for i, e in ipairs(FR.mercs) do
			if e.state ~= "gone" and e.state ~= "leaving" and (e.owed or 0) >= 1 then
				local amount = math.floor(e.owed)
				if FR.credits() >= amount then
					FR.addCredits(-amount, "wages for " .. e.name)
					e.owed = e.owed - amount
				else
					FR.mercLeave(e, "broke")
				end
			end
		end
	end
	--	Forget wingmen that are long gone
	for i = #FR.mercs, 1, -1 do
		if FR.mercs[i].state == "gone" then
			table.remove(FR.mercs, i)
			FR.mercButtons()
		end
	end
	FR.mercInfo()
end

--------------------------------------------------------------------------
--	Comms with a wingman
--------------------------------------------------------------------------
function FR.mercComms(e)
	local s = e.ship
	if e.state == "leaving" then
		setCommsMessage(string.format("%s: \"Heading out. Nice doing business.\"", e.name))
		return
	end
	local hull = FR.valid(s) and math.floor(100 * s:getHull() / math.max(1, s:getHullMax())) or 100
	setCommsMessage(string.format("%s: %s\n(%s. Hull %d%%. %d cr/min%s.)", e.name,
		FR.sayQ("merc_status", "All good out here, Captain.", {key = "merc" .. e.id .. math.floor(FR.now() / 60)}),
		FR.MERC_TYPES[e.type].label, hull, rateFor(e), FR.mercBillable(e) and ", on the clock" or ", not billing right now"))
	if isFighter(e) and e.state == "out" then
		addCommsReply("\"Return to the hangar.\" (stops billing)", function()
			FR.mercRecall(e)
			setCommsMessage(string.format("%s: %s", e.name, FR.sayQ("merc_recall", "Coming home.")))
		end)
	end
	if e.state == "recall" then
		addCommsReply("\"Belay that, stay out with us.\"", function()
			e.state = "out"
			FR.mercOrders(e)
			setCommsMessage(string.format("%s: %s", e.name, FR.sayQ("merc_launch", "Launching. I've got your six.")))
			FR.mercButtons()
		end)
	end
	addCommsReply("\"Your contract's done. Thanks.\" (dismiss)", function()
		FR.mercLeave(e, "dismissed")
		setCommsMessage("They're signing off.")
	end)
end

--------------------------------------------------------------------------
--	Buttons and info on the comms screens
--------------------------------------------------------------------------
local function setButton(p, name, pos, caption, fn, order)
	p.fr_merc_buttons = p.fr_merc_buttons or {}
	local key = name .. "_" .. pos
	if p.fr_merc_buttons[key] ~= caption then
		p:addCustomButton(pos, key, caption, fn, order)
		p.fr_merc_buttons[key] = caption
	end
end
local function clearButtons(p, keep)
	for key in pairs(p.fr_merc_buttons or {}) do
		if not keep[key] then
			p:removeCustom(key)
			p.fr_merc_buttons[key] = nil
		end
	end
end
function FR.mercButtons()
	local c = FR.carrier
	if not FR.valid(c) then
		return
	end
	local keep = {}
	for i, e in ipairs(FR.mercs) do
		if e.state ~= "gone" and e.state ~= "leaving" then
			for j, pos in ipairs(FR.COMMS_POSITIONS) do
				local base = "fr_merc_" .. e.id
				if isFighter(e) then
					if e.state == "docked" then
						setButton(c, base .. "_fly", pos, "Launch " .. e.name, function() FR.mercLaunch(e) end, 80 + i * 2)
					else
						setButton(c, base .. "_fly", pos, (e.state == "recall" and "Landing: " or "Recall ") .. e.name, function() FR.mercRecall(e) end, 80 + i * 2)
					end
					keep[base .. "_fly_" .. pos] = true
				end
				setButton(c, base .. "_bye", pos, "Dismiss " .. e.name, function() FR.mercLeave(e, "dismissed") end, 81 + i * 2)
				keep[base .. "_bye_" .. pos] = true
			end
		end
	end
	clearButtons(c, keep)
end
function FR.mercInfo()
	local c = FR.carrier
	if not FR.valid(c) then
		return
	end
	local list = FR.activeMercs()
	local text = ""
	if #list > 0 then
		local rate = 0
		for i, e in ipairs(list) do
			if FR.mercBillable(e) then
				rate = rate + rateFor(e)
			end
		end
		text = string.format("Wingmen: %d, paying %d cr/min", #list, rate)
	end
	if c.fr_merc_info ~= text then
		c.fr_merc_info = text
		for j, pos in ipairs(FR.COMMS_POSITIONS) do
			if text == "" then
				c:removeCustom("fr_merc_info_" .. pos)
			else
				c:addCustomInfo(pos, "fr_merc_info_" .. pos, text, 79)
			end
		end
	end
end

--------------------------------------------------------------------------
--	Jumps, saves
--------------------------------------------------------------------------
--	Wingmen in flight ride along on the carrier's jumps (see FR.updateTandemJumps)
function FR.mercFollowers()
	local out = {}
	for i, e in ipairs(FR.mercs) do
		if (e.state == "out" or e.state == "recall") and FR.valid(e.ship) then
			table.insert(out, {ship = e.ship, after = function() FR.mercOrders(e) end})
		end
	end
	return out
end
function FR.mercSaveData()
	local out = {}
	for i, e in ipairs(FR.activeMercs()) do
		local hull = FR.valid(e.ship) and e.ship:getHull() / math.max(1, e.ship:getHullMax()) or e.hull or 1
		table.insert(out, {type = e.type, name = e.name, price_mult = e.price_mult, hull = math.floor(hull * 100) / 100,
			docked = isFighter(e) and e.state ~= "out" or nil})
	end
	return out
end
--	On load / checkpoint restore: current wingmen vanish, saved ones return
function FR.mercRestore(list)
	for i, e in ipairs(FR.mercs) do
		if FR.valid(e.ship) then
			e.ship.fr_on_destroyed = nil
			e.ship:destroy()
		end
		if FR.valid(e.tender) then
			e.tender:destroy()
		end
		e.state = "gone"
	end
	FR.mercs = {}
	local c = FR.carrier
	for i, d in ipairs(list or {}) do
		if type(d) == "table" and FR.MERC_TYPES[d.type] ~= nil then
			FR.merc_counter = FR.merc_counter + 1
			local e = {id = FR.merc_counter, type = d.type, name = d.name or ("Merc " .. FR.merc_counter),
				price_mult = tonumber(d.price_mult) or 1, hull = tonumber(d.hull) or 1, owed = 0}
			if FR.MERC_TYPES[d.type].kind == "fighter" and d.docked then
				e.state = "docked"
			else
				e.state = "out"
				if FR.valid(c) then
					local x, y = c:getPosition()
					local nx, ny = FR.pointAround(x, y, 1200, 1600)
					spawnMercShip(e, nx, ny)
				end
			end
			table.insert(FR.mercs, e)
		end
	end
	FR.mercButtons()
end
