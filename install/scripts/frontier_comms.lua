--	Frontier Reach - communications
--
--	Stations: the Xansta comms utility provides trading, restock, repair and
--	ship upgrades. This file wraps it with the frontier layer: job boards,
--	faction offices, shipyards, the black market, parley with hostile factions
--	and story hooks.
--	Ships: every scenario ship uses FR.shipComms, which routes to pirate
--	parley, Marshal inspections, surrender handling, or special-role dialogs.

--	Keep the utility's version and replace the global so the utility's own
--	"Back" buttons come back through the frontier wrapper.
utility_commsStation = utility_commsStation or commsStation

local function back()
	addCommsReply("Back", commsStation)
end
--	Run fn (a comms utility screen) and return the last comms message it set,
--	so we can put the spoken line in front of it
function FR.captureComms(fn, ...)
	local real = setCommsMessage
	local last = nil
	setCommsMessage = function(m)
		last = m
		return real(m)
	end
	local ok, err = pcall(fn, ...)
	setCommsMessage = real
	return ok, err, last
end
--	Wrap the utility's missile restock so the station answers in its own voice,
--	with the spoken words on screen
if handleWeaponRestock ~= nil and FR.utility_restock == nil then
	FR.utility_restock = handleWeaponRestock
	function handleWeaponRestock(weapon)
		local before = comms_source:getWeaponStorage(weapon)
		local ok, err, msg = FR.captureComms(FR.utility_restock, weapon)
		if not ok then
			error(err)
		end
		if comms_source:getWeaponStorage(weapon) > before then
			setCommsMessage(FR.sayQ("st_restock", "Loaded and ready.") .. "\n\n" .. tostring(msg or ""))
		end
	end
end
local function factionLabel(key)
	return FR.F[key] ~= nil and FR.F[key].label or "them"
end

--------------------------------------------------------------------------
--	Stations
--------------------------------------------------------------------------
function commsStation()
	local st = comms_target
	local p = comms_source
	if st.comms_data == nil then
		st.comms_data = {}
	end
	--	Story characters can hijack a call (openCommsTo from a station)
	if st.fr_hail ~= nil then
		local h = st.fr_hail
		st.fr_hail = nil
		local ok, res = pcall(h, p, st)
		if ok then
			return true
		end
		print("[Frontier] story hail error: " .. tostring(res))
	end
	local key = st.fr_faction
	if key ~= nil and FR.standing[key] ~= nil then
		st.comms_data.friendlyness = FR.clamp(50 + FR.standing[key] * 0.5, 5, 100)
	end
	if st:isEnemy(p) then
		return FR.hostileStationComms()
	end
	--	The utility only refills a non-allied ship to half its magazine and then
	--	says it's full. Any station that'll talk to you fills you up (neutral
	--	stations still charge more).
	st.comms_data.max_weapon_refill_amount = {friend = 1.0, neutral = 1.0}
	if p.maxCargo ~= nil then
		FR.recountCargo(p)
	end
	if p:isDocked(st) then
		FR.customsCheck(p, st)
	end
	local greeting = FR.stationGreeting(st)
	local ok, err, msg = FR.captureComms(utility_commsStation)
	if not ok then
		print("[Frontier] station comms error: " .. tostring(err))
		msg = st:getCallSign() .. " here. Go ahead."
	end
	if greeting ~= nil then
		setCommsMessage(greeting .. "\n\n" .. tostring(msg or ""))
	elseif not ok then
		setCommsMessage(msg)
	end
	FR.stationExtras()
	return true
end

function FR.stationExtras()
	local st = comms_target
	local p = comms_source
	if FR.storyStationOptions ~= nil then
		FR.safe(FR.storyStationOptions, st, p)
	end
	if FR.wantedStationOptions ~= nil then
		FR.safe(FR.wantedStationOptions, st, p)
	end
	addCommsReply("Job board", FR.jobBoardComms)
	local mine = false
	for i, c in ipairs(FR.contracts) do
		if c.giver == st then
			mine = true
		end
	end
	if mine or #FR.contracts > 0 then
		addCommsReply("Your active contracts", FR.activeContractsComms)
	end
	if st.fr_faction ~= nil and FR.standing[st.fr_faction] ~= nil then
		addCommsReply("Faction office: " .. factionLabel(st.fr_faction), FR.factionOfficeComms)
	end
	if p:isDocked(st) and st.fr_def ~= nil and st.fr_def.shipyard ~= nil then
		addCommsReply("Shipyard", FR.shipyardComms)
	end
	if p:isDocked(st) and FR.workshopOffered(st, p) then
		addCommsReply("Fighter workshop (upgrades and weapon refits)", FR.workshopComms)
	end
	if p:isDocked(st) and FR.MERC_HALLS ~= nil and FR.MERC_HALLS[st.fr_key or ""] ~= nil then
		addCommsReply("Hiring hall (wingmen)", FR.mercHallComms)
	end
	if p:isDocked(st) and st.fr_def ~= nil and st.fr_def.black_market then
		addCommsReply("Back room", FR.blackMarketComms)
	end
	addCommsReply("Local news and rumours", FR.newsComms)
end

function FR.hostileStationComms()
	local st = comms_target
	local key = st.fr_faction
	if key == nil or FR.standing[key] == nil then
		return false
	end
	setCommsMessage(string.format("%s: %s\n(The %s want you dead or gone.)", st:getCallSign(),
		FR.sayQ("station_hostile", "You've got some nerve calling us.", {key = "hostile" .. st:getCallSign() .. math.floor(FR.now() / 180)}), factionLabel(key)))
	local need = math.max(0, -45 - FR.standing[key])
	local cost = math.floor((60 + need * 6) * (FR.diplo.loss))
	addCommsReply(string.format("Offer reparations (%d credits)", cost), function()
		if FR.spend(cost) then
			FR.standing[key] = math.max(FR.standing[key], -45)
			FR.applyRelation(key)
			setCommsMessage(FR.sayQ("reparations", "Fine. Your money spends. Consider the slate cleaner. Not clean."))
			FR.log(string.format("Paid reparations to the %s. Standing is now Unfriendly instead of Hostile.", factionLabel(key)), "Cyan")
		else
			setCommsMessage(FR.sayQ("st_broke", "Come back when you can afford an apology."))
		end
	end)
	addCommsReply("Try to talk your way in", function()
		local ok = FR.persuade(20 + (FR.standing[key] + 50) / 2)
		if ok then
			FR.changeStanding(key, 8, "smooth talking")
			setCommsMessage(FR.sayQ("st_talk_win", "Huh. You're either honest or a good liar. We'll think about it."))
		else
			setCommsMessage(FR.sayQ("st_talk_fail", "Save it.") .. " The channel goes dead.")
		end
	end)
	return true
end

function FR.jobBoardComms()
	local st = comms_target
	local p = comms_source
	local key = st.fr_faction
	if key ~= nil and FR.standing[key] ~= nil and FR.standing[key] < -15 then
		setCommsMessage(string.format("%s\n\nNobody at %s is hiring your crew. Mend fences with the %s first (see the faction office).",
			FR.sayQ("st_jobs_closed", "Nobody here's handing you work, Captain."), st:getCallSign(), factionLabel(key)))
		back()
		return
	end
	local offers = FR.boardFor(st)
	if #offers == 0 then
		setCommsMessage(FR.sayQ("st_jobs_empty", "Board's empty, Captain. Check back in a bit.") .. "\n\nThe job board is bare right now. Check back in a few minutes.")
		back()
		return
	end
	setCommsMessage(string.format("%s\n\nJob board, %s. Credits: %d. Active contracts: %d/%d.",
		FR.sayQ("station_jobs", "Here's what's on the board today.", {key = "jobs" .. st:getCallSign() .. math.floor(FR.now() / 180)}),
		st:getCallSign(), FR.credits(), #FR.contracts, FR.MAX_ACTIVE))
	for i, c in ipairs(offers) do
		addCommsReply(string.format("%s (%d cr)", c.title, c.reward), function()
			setCommsMessage(c.brief)
			local needs_dock = (c.kind == "delivery" or c.kind == "smuggling")
			if needs_dock and not comms_source:isDocked(st) then
				addCommsReply("(Dock here to load the cargo and accept)", FR.jobBoardComms)
			else
				addCommsReply("Accept the job", function()
					local ok, msg = FR.acceptContract(c, comms_source)
					setCommsMessage(ok and (FR.sayQ("job_accept", "Good luck out there.") .. "\n\n" .. (msg or "")) or (msg or ""))
					back()
				end)
			end
			addCommsReply("Back", FR.jobBoardComms)
		end)
	end
	back()
end

function FR.activeContractsComms()
	setCommsMessage(FR.contractSummary())
	for i, c in ipairs(FR.contracts) do
		addCommsReply("Abandon: " .. c.title, function()
			setCommsMessage("Abandon '" .. c.title .. "'? The " .. factionLabel(c.faction) .. " will be disappointed.")
			addCommsReply("Yes, abandon it", function()
				FR.failContract(c, "Abandoned.")
				setCommsMessage(FR.sayQ("st_abandon", "Shame. That job won't do itself.") .. "\n\nContract abandoned.")
				back()
			end)
			back()
		end)
	end
	back()
end

function FR.factionOfficeComms()
	local st = comms_target
	local key = st.fr_faction
	local v = FR.standing[key]
	local lines = {
		string.format("%s office at %s.", factionLabel(key), st:getCallSign()),
		FR.F[key].def.desc or "",
		"",
		"Your standing: " .. FR.standingText(key),
		string.format("Prices here: %d%% of list.", math.floor(FR.priceMult(key) * 100)),
	}
	table.insert(lines, 1, FR.sayQ("st_office", "Let's see your file.", {key = "office" .. st:getCallSign() .. math.floor(FR.now() / 180)}) .. "\n")
	setCommsMessage(table.concat(lines, "\n"))
	local base = FR.F[key].def.baseline or 0
	if v < base + 20 then
		local cost = math.floor((40 + math.max(0, base - v) * 3) * FR.diplo.loss)
		addCommsReply(string.format("Make a donation to improve relations (%d credits)", cost), function()
			if FR.spend(cost) then
				FR.changeStanding(key, 10, "donation")
				setCommsMessage(FR.sayQ("faction_donation", "Generous. We'll remember it."))
			else
				setCommsMessage(FR.sayQ("st_broke", "Generosity usually involves money."))
			end
			back()
		end)
	end
	addCommsReply("Show all standings", function()
		setCommsMessage(FR.standingSummary())
		back()
	end)
	if FR.defenceOfficeOptions ~= nil then
		FR.safe(FR.defenceOfficeOptions, st, key)
	end
	if FR.storyFactionOffice ~= nil then
		FR.safe(FR.storyFactionOffice, st, key)
	end
	back()
end

function FR.shipyardComms()
	local st = comms_target
	local def = st.fr_def
	local key = st.fr_faction
	local lines = {string.format("%s shipyard. Hangar: %d/%d.", st:getCallSign(), #FR.hangar.fighters, FR.hangar.capacity)}
	if FR.standing[key] ~= nil and FR.standing[key] < def.shipyard_min then
		table.insert(lines, 1, FR.sayQ("shipyard_refuse", "Sorry, carrier. We only sell to friends.") .. "\n")
		table.insert(lines, string.format("The yard only sells to %s friends (standing %d needed, yours is %d).", factionLabel(key), def.shipyard_min, math.floor(FR.standing[key])))
		setCommsMessage(table.concat(lines, "\n"))
		back()
		return
	end
	for i, e in ipairs(FR.hangar.fighters) do
		table.insert(lines, string.format("  %s - %s", e.name, e.template))
	end
	setCommsMessage(table.concat(lines, "\n"))
	if comms_source ~= FR.carrier then
		addCommsReply("(Fighters can only be bought while the " .. FR.CARRIER_NAME .. " is docked)", back)
		return
	end
	for i, tmpl in ipairs(def.shipyard) do
		local info = FR.FIGHTER_TYPES[tmpl]
		local price = math.floor(info.price * FR.priceMult(key))
		addCommsReply(string.format("Buy %s (%d credits)", info.label, price), function()
			local ok, msg = FR.buyFighter(tmpl, st)
			setCommsMessage(msg)
			back()
		end)
	end
	if #FR.hangar.fighters > 0 then
		addCommsReply("Sell a fighter", function()
			setCommsMessage("Which one? The yard pays 40% of list.")
			for i, e in ipairs(FR.hangar.fighters) do
				addCommsReply(string.format("Sell %s (%s)", e.name, e.template), function()
					local info = FR.FIGHTER_TYPES[e.template]
					local value = math.floor((info ~= nil and info.price or 200) * 0.4)
					if FR.valid(e.ship) then
						if FR.valid(FR.carrier) then
							e.ship:transferPlayersToShip(FR.carrier)
						end
						e.ship:destroy()
					end
					FR.removeFighter(e)
					FR.addCredits(value, "sold fighter " .. e.name)
					setCommsMessage(FR.sayQ("st_sold", "Done. She's ours now.") .. string.format("\n\nSold for %d credits.", value))
					back()
				end)
			end
			back()
		end)
	end
	back()
end

function FR.blackMarketComms()
	setCommsMessage("The back room smells like ozone and cheap whiskey. Sable's people nod at you.")
	if not FR.perks.hidden_hold then
		addCommsReply("Fit a hidden smuggling compartment (150 credits)", function()
			if FR.spend(150) then
				FR.perks.hidden_hold = true
				setCommsMessage(FR.sayQ("black_market", "Done. Nobody'll find a thing in there.") .. "\n\nInspectors and customs will have a much harder time finding contraband aboard the " .. FR.CARRIER_NAME .. ".")
				FR.saveGame("auto")
			else
				setCommsMessage(FR.sayQ("st_broke", "No credit, no compartment."))
			end
			back()
		end)
	end
	if FR.standing.marshals < -15 then
		addCommsReply("Buy a clean transponder record (120 credits)", function()
			if FR.spend(120) then
				FR.standing.marshals = math.max(FR.standing.marshals, -10)
				FR.applyRelation("marshals")
				setCommsMessage(FR.sayQ("black_market", "Your hold's got a few secrets now.") .. "\n\nYour ship's records now say you're a dull freight hauler. The Marshals' opinion of you has 'improved' to Neutral.")
			else
				setCommsMessage(FR.sayQ("st_broke", "Come back with money."))
			end
			back()
		end)
	end
	back()
end

FR.RUMOURS = {
	"Folks say the Red Jacks never seem to hit Combine haulers. Funny, that.",
	"Marshal Okafor's got six deputies for a whole star system. Six.",
	"If you're running hot cargo, give Marshal patrols a wide berth. They scan anything that flies close.",
	"Mining rigs pay well for protection. Drill's got to keep turning, though. Raiders close in, the crew stops drilling.",
	"Pirates bluster, but a lot of them will take a deal over a fight. Talk first, shoot second.",
	"A beaten crew will often surrender if you ask. Marshals pay extra for live prisoners.",
	"Salvagers find drifting fighter hulls out in the wild sometimes. A carrier with an empty bay could do worse.",
	"Snake Eyes can fit a hidden compartment in your hold. Not that I'd know.",
	"Last Chance sells fighters to anybody. Fort Corrigan only sells to friends of the law.",
	"Bounty hunters watch the Marshals' board same as you. Get a price on your head and they'll come calling.",
	"The Most Wanted board at Fort Corrigan pays big. Start at the bottom. The Ghost's at the top for a reason.",
	"Combine haulers carry ore pods. Knock their shields down and they'll dump them, if you don't mind the Combine hating you.",
	"Lucky Abara at Last Chance says he's never lost a bet. Lucky's a liar.",
	"Nebulas out here eat sensor returns. Good place to hide. Bad place to get ambushed.",
	"Even the Red Jacks will leave you be if you pay their toll and don't make a fuss.",
}
--	Recent events around the Reach (raids, claimed bounties). Kept in the save.
FR.news = {}
FR.NEWS_MAX = 6
FR.NEWS_AGE = 45 * 60	--seconds of play before a story is old news
function FR.playtime()
	return (FR.playtime_offset or 0) + FR.now()
end
function FR.addNews(text)
	table.insert(FR.news, 1, {t = math.floor(FR.playtime()), text = text})
	while #FR.news > FR.NEWS_MAX do
		table.remove(FR.news)
	end
end
function FR.newsLines()
	local out = {}
	local now = FR.playtime()
	for i, n in ipairs(FR.news) do
		local age = now - (n.t or 0)
		if age <= FR.NEWS_AGE and #out < 3 then
			local m = math.floor(age / 60)
			table.insert(out, string.format("- %s (%s)", n.text, m < 2 and "just now" or (m .. " minutes ago")))
		end
	end
	return out
end
function FR.newsComms()
	local lines = {}
	local news = FR.newsLines()
	if #news > 0 then
		table.insert(lines, "Word around the Reach:\n" .. table.concat(news, "\n"))
	end
	if FR.storyRumour ~= nil then
		local r, rid = FR.storyRumour()
		if r ~= nil then
			table.insert(lines, rid ~= nil and FR.say("rumour_" .. rid, r) or r)
		end
	end
	local ri = math.random(1, #FR.RUMOURS)
	table.insert(lines, FR.say("rumour_" .. ri, FR.RUMOURS[ri]))
	setCommsMessage(table.concat(lines, "\n\n"))
	back()
end

--	The comms utility offers a "Trade goods" option that calls this function,
--	but this EE build doesn't ship it. One unit of a good the station accepts
--	in trade (food / medicine / luxury) buys one unit of a station good.
function tradeGoodsWithStation()
	local st = comms_target
	local p = comms_source
	local cd = st.comms_data
	local offered = {}
	for good, ok in pairs(cd.trade or {}) do
		if ok and FR.goodsCount(p, good) > 0 then
			table.insert(offered, good)
		end
	end
	if #offered == 0 then
		setCommsMessage(FR.sayQ("st_trade_none", "You don't have anything we take in trade."))
		back()
		return
	end
	setCommsMessage(string.format("%s will swap one of its goods for one unit of %s.", st:getCallSign(), table.concat(offered, " or ")))
	for good, data in pairs(cd.goods or {}) do
		if data.quantity ~= nil and data.quantity > 0 then
			local label = good_desc ~= nil and good_desc[good] or good
			addCommsReply("Trade for " .. tostring(label), function()
				local give = nil
				for i, g in ipairs(offered) do
					if FR.goodsCount(comms_source, g) > 0 then
						give = g
						break
					end
				end
				if give == nil then
					setCommsMessage(FR.sayQ("st_trade_none", "You're out of trade goods."))
				else
					FR.addGoods(comms_source, give, -1)
					FR.addGoods(comms_source, good, 1)
					data.quantity = data.quantity - 1
					setCommsMessage(FR.sayQ("st_trade_done", "Fair swap.") .. string.format("\n\nTraded one %s for one %s.", give, tostring(label)))
				end
				back()
			end)
		end
	end
	back()
end

--------------------------------------------------------------------------
--	Ships
--------------------------------------------------------------------------
function FR.shipComms()
	local t = comms_target
	if t.fr_surrendered then
		FR.surrenderedComms()
		return true
	end
	if t.fr_comms ~= nil then
		local ok, res = pcall(t.fr_comms)
		if not ok then
			print("[Frontier] ship comms error: " .. tostring(res))
			setCommsMessage("Static...")
		end
		return true
	end
	local g = t.fr_group
	if g ~= nil then
		if g.purpose == "inspection" and g.state == "parley" then
			FR.inspectionComms(g)
			return true
		end
		if t:isEnemy(comms_source) or g.truce or g.state == "ceasefire" or g.purpose == "claim" or g.purpose == "bounty" then
			FR.pirateComms(g)
			return true
		end
	end
	if t:isEnemy(comms_source) then
		setCommsMessage(string.format("%s: %s\n(A burst of static and laughter. They won't talk.)", t:getCallSign(),
			FR.sayQ("pirate_laugh", "Ha! Ha ha! Keep talking, carrier.", {key = "laugh" .. t:getCallSign() .. math.floor(FR.now() / 120)})))
		return true
	end
	if t.fr_role == "trader" then
		local ok, res = pcall(FR.traderComms)
		if ok then
			return true
		end
		print("[Frontier] trader comms error: " .. tostring(res))
	end
	local greeting = FR.shipGreeting(t)
	local ok, res, msg = FR.captureComms(commsShip)
	if not ok then
		print("[Frontier] utility ship comms error: " .. tostring(res))
		msg = "Go ahead."
	end
	if greeting ~= nil then
		setCommsMessage(string.format("%s: %s\n\n%s", t:getCallSign(), greeting, tostring(msg or "")))
	elseif not ok then
		setCommsMessage(msg)
	end
	return true
end

--------------------------------------------------------------------------
--	Trade traffic: buy from and sell to passing freighters
--------------------------------------------------------------------------
FR.TRADER_RANGE = 5000
local function goodLabel(good)
	if good_desc == nil and initializeGoodDescription ~= nil then
		pcall(initializeGoodDescription)
	end
	return good_desc ~= nil and good_desc[good] or good
end
--	Goods a trader will buy off you: anything ordinary (not contraband or contract cargo)
local function sellableGood(good)
	return good ~= "contraband" and good ~= "ledger" and string.sub(good, 1, 7) ~= "crates_"
end
--	Make sure the freighter has a manifest and a price it pays for goods
local function traderManifest(t)
	t.comms_data = t.comms_data or {friendlyness = 50}
	local cd = t.comms_data
	if cd.goods == nil then
		if goodsOnShip ~= nil then
			pcall(goodsOnShip, t)
		end
		cd.goods = cd.goods or {}
	end
	cd.fr_buys = cd.fr_buys or {}
	return cd
end
local function traderSellPrice(t, data)
	return math.max(1, math.floor((data.cost or 40) * 1.1 * FR.priceMult(t.fr_faction)))
end
--	What they pay you: always below what they'd sell the same good for
local function traderBuyPrice(t, good)
	local cd = traderManifest(t)
	if cd.fr_buys[good] == nil then
		cd.fr_buys[good] = math.random(18, 45)
	end
	local price = math.floor(cd.fr_buys[good] / FR.priceMult(t.fr_faction))
	if cd.goods[good] ~= nil then
		price = math.min(price, math.floor(traderSellPrice(t, cd.goods[good]) * 0.8))
	end
	return math.max(1, price)
end

function FR.traderComms()
	local t = comms_target
	local p = comms_source
	local cd = traderManifest(t)
	if p.maxCargo ~= nil then
		FR.recountCargo(p)
	end
	local stock = {}
	for good, data in pairs(cd.goods) do
		if (data.quantity or 0) > 0 then
			table.insert(stock, string.format("%s x%d (%d cr)", goodLabel(good), data.quantity, traderSellPrice(t, data)))
		end
	end
	table.sort(stock)
	local lines = {string.format("%s: %s", t:getCallSign(), FR.shipGreeting(t) or "\"Go ahead, we're listening.\"")}
	table.insert(lines, #stock > 0 and ("For sale: " .. table.concat(stock, ", ") .. ".") or "Their hold is empty.")
	table.insert(lines, string.format("Your hold: %d of %d free. Credits: %d.", math.floor(p.cargo or 0), math.floor(p.maxCargo or 0), FR.credits()))
	local close = distance(p, t) <= FR.TRADER_RANGE
	if not close then
		table.insert(lines, string.format("\nCome within %dU to transfer cargo.", math.floor(FR.TRADER_RANGE / 1000)))
	end
	setCommsMessage(table.concat(lines, "\n"))
	if not close then
		return
	end
	--	Buy from them
	for good, data in pairs(cd.goods) do
		if (data.quantity or 0) > 0 then
			local price = traderSellPrice(t, data)
			addCommsReply(string.format("Buy %s (%d credits)", goodLabel(good), price), function()
				FR.recountCargo(comms_source)
				if (comms_source.cargo or 0) < 1 then
					setCommsMessage("Your hold is full. Sell or jettison something first.")
				elseif (data.quantity or 0) < 1 then
					setCommsMessage(FR.sayQ("trader_soldout", "Sorry, just sold the last of it."))
				elseif not FR.spend(price) then
					setCommsMessage(FR.sayQ("trader_broke", "Come back when you can pay for it.") .. string.format("\n(It costs %d credits.)", price))
				else
					data.quantity = data.quantity - 1
					FR.addGoods(comms_source, good, 1)
					setCommsMessage(string.format("%s\nOne %s transferred. Hold: %d of %d free.", FR.sayQ("trader_sale", "Pleasure doing business."), goodLabel(good), math.floor(comms_source.cargo), math.floor(comms_source.maxCargo or 0)))
				end
				addCommsReply("Back", FR.traderComms)
			end)
		end
	end
	--	Sell to them
	local sellable = {}
	for good, qty in pairs(p.goods or {}) do
		if qty > 0 and sellableGood(good) then
			table.insert(sellable, good)
		end
	end
	table.sort(sellable)
	if #sellable > 0 then
		addCommsReply("Sell cargo", function()
			setCommsMessage(string.format("%s: %s", t:getCallSign(), FR.sayQ("trader_whatgot", "What've you got?")))
			for i, good in ipairs(sellable) do
				local price = traderBuyPrice(t, good)
				addCommsReply(string.format("Sell %s x%d (%d credits each)", goodLabel(good), FR.goodsCount(comms_source, good), price), function()
					if FR.goodsCount(comms_source, good) < 1 then
						setCommsMessage("You don't have any left.")
					else
						FR.addGoods(comms_source, good, -1)
						local d = cd.goods[good] or {quantity = 0, cost = math.ceil(price * 1.6)}
						d.quantity = (d.quantity or 0) + 1
						cd.goods[good] = d
						FR.addCredits(price, "sold " .. goodLabel(good) .. " to " .. t:getCallSign())
						setCommsMessage(FR.sayQ("trader_bought", "Done.") .. string.format("\nOne %s sold for %d credits.", goodLabel(good), price))
					end
					addCommsReply("Back", FR.traderComms)
				end)
			end
			addCommsReply("Back", FR.traderComms)
		end)
	end
end

local PARTING_BARK = {turnin = "hunter_turnin", cargo = "pirate_cargo", paid = "pirate_paid", bribed = "bounty_bribed", friends = "pirate_friends",
	threatened = "pirate_threatened", bluffed = "pirate_bluffed", deal = "ceasefire_deal"}
--	text: the words to show if there's no voice line (unquoted); after: narration that follows
--	group: a voice group other than the usual one for this result
local function partingShot(g, text, result, after, group)
	group = group or PARTING_BARK[result]
	if g.hunter_text ~= nil then
		if group == "pirate_paid" then
			group = "hunter_paid"
		elseif group == "pirate_threatened" then
			group = "hunter_threatened"
		end
	end
	setCommsMessage(FR.sayQ(group, text, {faction = g.faction}) .. (after or ""))
	FR.resolveGroup(g, result, "leaving")
end
FR.partingShot = partingShot

--	Fighter launch bonus for threats and intimidation
local function fighterBonus()
	local bonus = 0
	for i, e in ipairs(FR.hangar.fighters) do
		if FR.valid(e.ship) and FR.valid(FR.carrier) and not e.ship:isDocked(FR.carrier) then
			bonus = bonus + 8
		end
	end
	return bonus
end

--	Let a wanted target go for money (fails the contract)
local function takeBountyBribe(g, leader, amount)
	FR.addCredits(amount, "bribe from " .. leader:getCallSign())
	local c = leader.fr_wanted
	if c ~= nil then
		FR.failContract(c, "You let the target go for a bribe.", true)
	end
	FR.changeStanding(g.faction, 6, "let a wanted man go")
	if FR.chance(50) then
		FR.changeStanding("marshals", -10, "word got out you took a bribe")
	end
	partingShot(g, "Smart. Nobody needs to know.", "bribed", string.format("\n(+%d credits.)", amount))
end

--	Best non-contract cargo the carrier can offer, or nil
local function offerableCargo()
	if not FR.valid(FR.carrier) then
		return nil
	end
	local best, best_qty = nil, 0
	for good, qty in pairs(FR.carrier.goods or {}) do
		if qty > 0 and good ~= "contraband" and string.sub(good, 1, 7) ~= "crates_" and good ~= "ledger" then
			if qty > best_qty then
				best, best_qty = good, qty
			end
		end
	end
	return best, best_qty
end

--	A group called a ceasefire mid-battle and wants to deal
function FR.ceasefireComms(g)
	local leader = comms_target
	local cs = leader:getCallSign()
	local now = FR.now()
	g.cf_deadline = math.max(g.cf_deadline or now, now + 20)
	local function live(fn)
		return function()
			if g.state ~= "ceasefire" then
				setCommsMessage("The ceasefire is over. The only answer is weapons fire.")
				return
			end
			fn()
		end
	end
	--	group: what they say as the shooting starts again (default pirate_fight)
	local function resume(text, group)
		setCommsMessage(FR.sayQ(group or "pirate_fight", text, {faction = g.faction}))
		FR.endCeasefire(g, true)
	end
	local back = function() FR.pirateComms(g) end
	local frac = FR.groupStrength(g) / math.max(1, g.total_strength)
	if g.ceasefire == "winning" then
		g.cf_price = g.cf_price or math.floor(g.demand * 1.2)
		setCommsMessage(string.format("%s: %s\n(They want %d credits to break off.)", cs,
			FR.sayQ("ceasefire_hail", "Guns cold, Captain. You're bleeding air and we both know it.", {key = "cf" .. g.id, faction = g.faction}), g.cf_price))
		addCommsReply(string.format("Pay them to break off (%d credits)", g.cf_price), live(function()
			if FR.spend(g.cf_price) then
				FR.endCeasefire(g)
				partingShot(g, "Smart. We're gone.", "paid")
			else
				resume("You don't have it? Then this ceasefire's over.", "pirate_broke")
			end
		end))
		local best, qty = offerableCargo()
		if best ~= nil then
			local n = math.min(3, qty)
			addCommsReply(string.format("Offer cargo instead (%d %s)", n, best), live(function()
				FR.addGoods(FR.carrier, best, -n)
				FR.endCeasefire(g)
				partingShot(g, "That'll do. Don't follow us.", "cargo", string.format("\n(Handed over %d %s.)", n, best))
			end))
		end
		if g.hunter_text ~= nil and FR.hunterTurnInOptions ~= nil then
			FR.hunterTurnInOptions(g, function(gg, text, result, after, group)
				FR.endCeasefire(gg)
				partingShot(gg, text, result, after, group)
			end, back)
		end
		addCommsReply("\"No deal.\" (resume the fight)", live(function()
			resume("Your funeral.")
		end))
	elseif g.purpose == "bounty" then
		local bribe = math.floor(g.demand * 0.8)
		setCommsMessage(string.format("%s: %s\n(They'll surrender, or pay %d credits for you to forget them.)", cs,
			FR.sayQ("bounty_quiet_offer", "Alright! Keep those guns off me and I'll come quietly.", {key = "cf" .. g.id, faction = g.faction}), bribe))
		addCommsReply("Accept their surrender", live(function()
			FR.endCeasefire(g)
			setCommsMessage(FR.groupSurrender(g, true) .. "\nHail them again to lock them in the brig, or have them follow you in for trial (pays more).")
		end))
		addCommsReply(string.format("Take the bribe (+%d credits)", bribe), live(function()
			FR.endCeasefire(g)
			takeBountyBribe(g, leader, bribe)
		end))
		addCommsReply("\"No deal.\" (resume the fight)", live(function()
			resume("Then come and take me!", "bounty_refuse")
		end))
	else
		local offer = math.floor(g.total_strength * 1.5 + 20)
		setCommsMessage(string.format("%s: %s\n(They offer %d credits to be let go.)", cs,
			FR.sayQ("ceasefire_beg", "Enough! We're done. Let us limp home.", {key = "cf" .. g.id, faction = g.faction}), offer))
		addCommsReply(string.format("Take the payment and let them go (+%d credits)", offer), live(function()
			FR.addCredits(offer, "paid off by " .. cs)
			FR.endCeasefire(g)
			partingShot(g, "Pleasure... sort of. We're out.", "deal", string.format("\n(+%d credits.)", offer))
		end))
		addCommsReply("\"Not good enough. Surrender.\"", live(function()
			if FR.persuade((30 + (1 - frac) * 50 + fighterBonus()) * FR.enemy.surrender) then
				FR.endCeasefire(g)
				setCommsMessage(FR.groupSurrender(g, true))
			else
				resume("Then we fight to the last!", "pirate_refuse_surrender")
			end
		end))
		addCommsReply("\"No deal.\" (resume the fight)", live(function()
			resume("Have it your way!")
		end))
	end
end

--	Pirate / raider / outlaw parley. Re-renders itself after haggling.
function FR.pirateComms(g)
	local leader = comms_target
	local p = comms_source
	local key = g.faction
	local label = factionLabel(key)
	local ratio = FR.playerPower() / math.max(1, FR.groupStrength(g))
	if g.state == "ceasefire" then
		FR.ceasefireComms(g)
		return
	end
	if g.state == "leaving" then
		setCommsMessage(string.format("%s: %s", leader:getCallSign(), FR.sayQ("pirate_leaving", "We're going, we're going. Don't push your luck.", {key = "leave" .. g.id})))
		return
	end
	if g.state == "fight" or g.state == "flee" then
		setCommsMessage(string.format("%s: %s", leader:getCallSign(), g.state == "flee"
			and FR.sayQ("pirate_fleeing", "Can't talk, busy getting away!", {key = "busy" .. g.id})
			or FR.sayQ("pirate_busy", "Little busy shooting at you right now. What?", {key = "busy" .. g.id})))
		if (g.next_surrender_ask or 0) < FR.now() then
			addCommsReply("Demand their surrender", function()
				g.next_surrender_ask = FR.now() + 20
				local hull = leader:getHull() / math.max(1, leader:getHullMax())
				local lost = 1 - FR.groupStrength(g) / math.max(1, g.total_strength)
				local chance = (15 + (1 - hull) * 45 + lost * 35 + (ratio - 1) * 10) * FR.enemy.surrender
				if FR.persuade(chance) then
					setCommsMessage(FR.groupSurrender(g, true))
				else
					setCommsMessage(FR.sayQ("pirate_refuse_surrender", "Not while I've got hull left!") .. "\n(Damage them more and try again in a bit.)")
				end
			end)
		end
		local payoff = math.floor(g.demand * 1.5)
		addCommsReply(string.format("Pay them to break off (%d credits)", payoff), function()
			if FR.spend(payoff) then
				partingShot(g, "Pleasure doing business. Mostly.", "paid")
			else
				setCommsMessage(FR.sayQ("pirate_broke", "You don't have it. Shame."))
			end
		end)
		if g.hunter_text ~= nil and FR.hunterTurnInOptions ~= nil then
			FR.hunterTurnInOptions(g, partingShot, function() FR.pirateComms(g) end)
		end
		if g.purpose ~= "bounty" then
			addCommsReply("Threaten: \"Last chance to run.\"", function()
				local lost = 1 - FR.groupStrength(g) / math.max(1, g.total_strength)
				if FR.persuade(10 + (ratio - 1) * 30 + lost * 40) then
					partingShot(g, "This ain't worth it. Pull back!", "threatened")
				else
					setCommsMessage(FR.sayQ("pirate_threat_fail", "Big words from a smoking hull."))
				end
			end)
		end
		return
	end
	--	Parley (before shooting starts)
	--	What they say (spoken once per group, same words on every re-hail),
	--	then the numbers in brackets
	local cs = leader:getCallSign()
	local gk = {key = g.id}
	local msg
	if g.purpose == "bounty" and g.wanted ~= nil and g.wanted.w ~= nil then
		msg = string.format("%s: %s\n(%d credits says you never found them.)", cs,
			FR.sayQ("mw_" .. g.wanted.w.id, g.wanted.w.hail, {quiet = g.voiced}), g.demand)
		g.voiced = true
	elseif g.purpose == "bounty" then
		msg = string.format("%s: %s\n(%d credits says you never found them.)", cs,
			FR.sayQ("bounty_hail", "Well now. You looking for me? I'd hate for this to get bloody.", gk), g.demand)
	elseif g.purpose == "claim" then
		msg = string.format("%s: %s\n(They want %d credits, or they attack %s.)", cs,
			FR.sayQ(g.claim_voice or ("pirate_claim_" .. (g.claim_kind or "rig")), g.claim_text or "Pay up, or watch it burn.", gk),
			g.demand, g.claim_kind == "freighter" and "the freighter" or "the rig")
	elseif g.hunter_text ~= nil then
		msg = string.format("%s: %s\n(%s)", cs, FR.sayQ("hunter_hail", "Nothing personal. There's a price on your heads.", gk), g.hunter_text)
	else
		msg = string.format("%s: %s\n(%s toll: %d credits.)", cs,
			FR.sayQ("pirate_toll", "This lane's got a toll, friend. Pay up, or we take it out of your hull.", gk), label, g.demand)
	end
	local remain = (g.parley_deadline or FR.now()) - FR.now()
	if remain > 0 then
		msg = msg .. string.format("\n(They'll lose patience in about %d seconds.)", math.floor(remain))
	end
	setCommsMessage(msg)
	if g.purpose == "bounty" then
		addCommsReply(string.format("Take the bribe (+%d credits)", g.demand), function()
			takeBountyBribe(g, leader, g.demand)
		end)
		addCommsReply("Intimidate: \"Surrender and come quietly.\"", function()
			if FR.persuade(15 + (ratio - 1) * 30 + fighterBonus()) then
				setCommsMessage(FR.groupSurrender(g, true) .. "\nHail them again to lock them in the brig, or have them follow you in for trial (pays more).")
			else
				setCommsMessage(FR.sayQ("bounty_refuse", "Come and take me, then."))
				FR.resolveGroup(g, "refused", "fight")
			end
		end)
	else
		addCommsReply(string.format(g.hunter_text ~= nil and "Pay them off (%d credits)" or "Pay the toll (%d credits)", g.demand), function()
			if FR.spend(g.demand) then
				if key == "redjacks" then
					FR.changeStanding("redjacks", 2, "paid the toll")
				end
				FR.stats.tolls_paid = (FR.stats.tolls_paid or 0) + 1
				partingShot(g, "Pleasure doing business. Safe travels... for now.", "paid")
			else
				setCommsMessage(FR.sayQ("pirate_broke", "You're short. That's a problem."))
				addCommsReply("Back", function() FR.pirateComms(g) end)
			end
		end)
		if not g.negotiated then
			if g.hunter_text ~= nil and FR.hunterTurnInOptions ~= nil then
				FR.hunterTurnInOptions(g, partingShot, function() FR.pirateComms(g) end)
			end
			addCommsReply("Haggle", function()
				g.negotiated = true
				local stand = key == "redjacks" and FR.standing.redjacks or -30
				if FR.persuade(40 + stand / 4) then
					g.demand = math.floor(g.demand * 0.5)
					setCommsMessage(FR.sayQ("pirate_haggle_win", "Hah. Fine. Final offer.") .. string.format("\n(New price: %d credits.)", g.demand))
				else
					g.demand = math.floor(g.demand * 1.25)
					setCommsMessage(FR.sayQ("pirate_haggle_lose", "You're pushing your luck.") .. string.format("\n(New price: %d credits.)", g.demand))
				end
				addCommsReply("Back", function() FR.pirateComms(g) end)
			end)
		end
	end
	if not g.threatened then
		addCommsReply("Threaten them", function()
			g.threatened = true
			if FR.persuade(25 + (ratio - 1) * 35 + fighterBonus()) then
				FR.stats.threats_won = (FR.stats.threats_won or 0) + 1
				partingShot(g, "Not worth it. Let's go, boys.", "threatened", " They break off.")
			else
				setCommsMessage(FR.sayQ("pirate_threat_fail", "Big talk. Let's see you back it up."))
				FR.resolveGroup(g, "refused", "fight")
			end
		end)
	end
	if not g.bluffed then
		addCommsReply("Bluff: \"Marshals are thirty seconds out.\"", function()
			g.bluffed = true
			local bonus = 0
			local station, d = FR.nearestStation(leader, function(s) return s.fr_faction == "marshals" end)
			if d < 15000 then
				bonus = 30
			end
			for i, pg in pairs(FR.patrols) do
				local pl = pg ~= nil and FR.groupLeader(pg) or nil
				if pl ~= nil and distance(pl, leader) < 15000 then
					bonus = 45
				end
			end
			if FR.persuade(25 + bonus) then
				partingShot(g, "Not today. Scatter!", "bluffed")
			else
				g.demand = math.floor(g.demand * 1.5)
				setCommsMessage(FR.sayQ("pirate_bluff_fail", "Nice try. Price just went up.") .. string.format("\n(New price: %d credits.)", g.demand))
				addCommsReply("Back", function() FR.pirateComms(g) end)
			end
		end)
	end
	if FR.valid(FR.carrier) then
		local best, best_qty = nil, 0
		for good, qty in pairs(FR.carrier.goods or {}) do
			if qty > 0 and good ~= "contraband" and string.sub(good, 1, 7) ~= "crates_" and good ~= "ledger" then
				if qty > best_qty then
					best, best_qty = good, qty
				end
			end
		end
		if best ~= nil and g.purpose ~= "bounty" then
			local n = math.min(2, best_qty)
			addCommsReply(string.format("Offer cargo instead (%d %s)", n, best), function()
				FR.addGoods(FR.carrier, best, -n)
				partingShot(g, "That'll do. Move along.", "cargo", string.format("\n(Handed over %d %s.)", n, best))
			end)
		end
	end
	if key == "redjacks" and FR.standing.redjacks >= -15 then
		addCommsReply("\"We're friends of Mallory's. Check your list.\"", function()
			partingShot(g, "Yeah, you're on it. Go on through.", "friends")
		end)
	end
	if FR.storyPirateOptions ~= nil then
		FR.safe(FR.storyPirateOptions, g, leader)
	end
	if g.extra_options ~= nil then
		FR.safe(g.extra_options, g, leader)
	end
	addCommsReply("\"Not a chance.\" (fight)", function()
		setCommsMessage(FR.sayQ("pirate_fight", "Your funeral."))
		FR.resolveGroup(g, "refused", "fight")
	end)
end

--	Surrendered ships
function FR.surrenderedComms()
	local t = comms_target
	local p = comms_source
	if t.fr_prisoner ~= nil then
		setCommsMessage(FR.prisonerStatusText(t.fr_prisoner, FR.sayQ("prisoner_status", "Still behind you.",
			{key = "pris" .. t:getCallSign() .. math.floor(FR.now() / 60), faction = t.fr_original_faction or t.fr_faction})))
		addCommsReply("\"Change of plan. Prepare to be boarded.\" (brig, normal reward)", function()
			if distance(FR.carrier, t) > 2500 then
				setCommsMessage(string.format("(Bring the %s within 2.5U to take them aboard.)", FR.CARRIER_NAME))
				return
			end
			t.fr_prisoner.done = true
			t.fr_prisoner = nil
			FR.captureShip(t)
			setCommsMessage(FR.sayQ("boarded", "Don't shoot. We'll go peaceable.") .. "\nYour boarding party marches the prisoner into the brig.")
		end)
		return
	end
	setCommsMessage(string.format("%s: %s", t:getCallSign(), FR.sayQ("surrendered_plea", "We've surrendered! Weapons are cold. What happens to us?", {key = "plea" .. t:getCallSign()})))
	local wc = t.fr_wanted
	if wc ~= nil and wc.state == "active" and FR.startPrisonerEscort ~= nil then
		local dest = FR.prisonerDestination(t)
		addCommsReply(string.format("\"Follow us to %s. You'll stand trial.\" (escort for a bigger reward)", FR.valid(dest) and dest:getCallSign() or "the Marshals"), function()
			local d = FR.startPrisonerEscort(t)
			setCommsMessage(string.format("%s: %s\nThey fall in behind the %s. Fly them to %s (%s). Stay within %dU, and don't jump away, or they'll run. There's no deadline: the warrant can't expire now you have them.",
				t:getCallSign(), t.fr_follow_said or "\"Fine. I'll follow you in.\"", FR.CARRIER_NAME, FR.valid(d) and d:getCallSign() or "the Marshals", FR.valid(d) and FR.sector(d) or "?", math.floor(FR.PRISONER_LEASH / 1000)))
		end)
	end
	addCommsReply("\"Prepare to be boarded.\" (take prisoners)", function()
		if distance(FR.carrier, t) > 2500 then
			setCommsMessage(FR.sayQ("surrendered_hold", "We'll hold still.") .. string.format("\n(Bring the %s within 2.5U to take them aboard.)", FR.CARRIER_NAME))
			return
		end
		FR.captureShip(t)
		setCommsMessage(FR.sayQ("boarded", "Alright, alright. We're coming quietly.") .. "\nYour boarding party marches the crew into the brig.")
	end)
	addCommsReply("\"Get out of here. Don't come back.\"", function()
		local key = t.fr_original_faction or t.fr_faction
		if FR.standing[key] ~= nil then
			FR.changeStanding(key, 3, "showed mercy")
		end
		t.fr_surrendered = false
		t.fr_released = true
		local said = FR.sayQ("released", "Thank you. We won't forget this.")
		t.fr_comms = function() setCommsMessage(said) end
		local g = FR.newGroup("free", {t}, {purpose = "released", state = "leaving"})
		setCommsMessage(said)
	end)
end
function FR.captureShip(t)
	local bounty = math.floor(FR.bountyFor(t) * 1.5)
	local c = t.fr_wanted
	t.fr_on_destroyed = nil
	if c ~= nil and c.state == "active" and c.kind == "bounty" then
		c.captured = true
		FR.completeContract(c, c.wanted .. " is in your brig. The Marshals pay a premium for a live one.", 1.5)
	elseif c == nil then
		FR.addCredits(bounty, "prisoners delivered to the Marshals")
	end
	FR.changeStanding("marshals", 3, "took prisoners alive")
	FR.stats.prisoners = (FR.stats.prisoners or 0) + 1
	if t.fr_on_captured ~= nil then
		FR.safe(t.fr_on_captured, t)
	end
	t:destroy()
end

--	Marshal inspections
function FR.inspectionComms(g)
	local leader = comms_target
	local p = comms_source
	setCommsMessage(string.format("%s, Reach Marshals: %s", leader:getCallSign(),
		FR.sayQ("marshal_inspect", "Routine inspection. Cut your engines and open your hold.", {key = "insp" .. g.id .. "_" .. math.floor(FR.now() / 300)})))
	local function done(text)
		setCommsMessage(text)
		FR.endInspection(g)
	end
	addCommsReply("Comply with the inspection", function()
		local carrier = FR.carrier
		if FR.contrabandCount(carrier) > 0 then
			local find = FR.perks.hidden_hold and 40 or 85
			if FR.chance(find) then
				done(FR.seizeContraband(carrier, leader:getCallSign()))
			else
				done(FR.sayQ("marshal_clear", "Everything checks out. Carry on.") .. "\n(The hidden compartment held.)")
			end
		else
			FR.changeStanding("marshals", 1, "cooperated with an inspection")
			done(FR.sayQ("marshal_clear", "All clear. Thanks for your cooperation. Fly safe."))
		end
	end)
	local bribe = math.floor(30 + FR.contrabandCount(FR.carrier) * 15)
	addCommsReply(string.format("Offer a 'donation to the widows fund' (%d credits)", bribe), function()
		if not FR.spend(bribe) then
			setCommsMessage(FR.sayQ("marshal_broke", "You don't have it, and now I'm curious what's in that hold."))
			return
		end
		if FR.persuade(35 + FR.standing.marshals / 5) then
			done(FR.sayQ("marshal_bribe_ok", "Very generous. I don't see anything worth inspecting. Move along."))
		else
			FR.changeStanding("marshals", -6, "attempted to bribe a Marshal")
			if FR.contrabandCount(FR.carrier) > 0 then
				FR.seizeContraband(FR.carrier, leader:getCallSign())
			end
			done(FR.sayQ("marshal_bribe_fail", "Bribing an officer? That's going in my report.") .. "\n(They keep your 'donation' as evidence.)")
		end
	end)
	addCommsReply("\"We're on official Marshal business.\"", function()
		local official = false
		for i, c in ipairs(FR.contracts) do
			if c.faction == "marshals" then
				official = true
			end
		end
		if official then
			done(FR.sayQ("marshal_official", "Checks out. Go on.") .. "\n(They've seen your Marshal contract.)")
		elseif FR.persuade(25) then
			done(FR.sayQ("marshal_official", "Fine, but I'm checking with Fort Corrigan."))
		else
			setCommsMessage(FR.sayQ("marshal_doubt", "Funny, nobody told me. Open the hold."))
			addCommsReply("Back", function() FR.inspectionComms(g) end)
		end
	end)
	addCommsReply("Refuse and break away (they will pursue)", function()
		setCommsMessage("\"Don't you run from me!\"")
		FR.inspectionEvaded(g)
	end)
end

--------------------------------------------------------------------------
--	Contract-specific ship dialogs
--------------------------------------------------------------------------
function FR.escortComms(c)
	local f = c.freighter
	local hull = math.floor(100 * f:getHull() / math.max(1, f:getHullMax()))
	setCommsMessage(string.format("%s: %s\n(Hull %d%%. %.0fU to %s.)", f:getCallSign(),
		FR.sayQ("escort_status", "Hull's holding. Lead the way.", {key = "esc" .. c.id .. math.floor(FR.now() / 60)}),
		hull, FR.distU(f, c.dest), c.dest:getCallSign()))
	if c.phase == "moving" then
		addCommsReply("Hold position", function()
			c.phase = "holding"
			local x, y = f:getPosition()
			f:orderFlyTowardsBlind(x, y)
			setCommsMessage(FR.sayQ("escort_hold", "Holding. Tell us when it's clear."))
		end)
	elseif c.phase == "holding" then
		addCommsReply("Resume course", function()
			c.phase = "moving"
			f:orderDock(c.dest)
			setCommsMessage(FR.sayQ("escort_resume", "Moving out."))
		end)
	end
end
function FR.minerComms(c)
	local m = c.miner
	local hull = math.floor(100 * m:getHull() / math.max(1, m:getHullMax()))
	if c.phase == "transit" then
		setCommsMessage(string.format("%s: %s\n(Bound for the claim in %s. Hull %d%%.)", m:getCallSign(),
			FR.sayQ("miner_transit", "Heading for the claim. Stay close.", {key = "mine" .. c.id .. math.floor(FR.now() / 60)}), FR.sector(c.site.x, c.site.y), hull))
	else
		local paused = m:areEnemiesInRange(3500)
		setCommsMessage(string.format("%s: %s\n(Drill %d%%. Hull %d%%.%s)", m:getCallSign(),
			FR.sayQ(paused and "miner_paused" or "miner_status", paused and "Too much fire out there! We've stopped drilling!" or "Drill's turning. Don't let up.",
				{key = "mine" .. c.id .. math.floor(FR.now() / 60) .. tostring(paused)}),
			math.floor(c.progress), hull, paused and " Drilling stopped while enemies are within 3.5U." or ""))
	end
end
function FR.derelictComms(c)
	local d = c.derelict
	if c.phase == "transfer" or c.phase == "travel" then
		setCommsMessage(string.format("%s: %s\n(Get within 1.5U and they'll shuttle everyone across.)", d:getCallSign(),
			FR.sayQ("derelict_plea", "Thank the stars! Life support's failing. Please hurry.", {key = "derelict" .. c.id})))
	else
		setCommsMessage("Only the hiss of an open channel.")
	end
end
function FR.wreckComms(w)
	setCommsMessage(string.format("%s: %s\nNo life signs. The derelict's transponder identifies it as a %s-pattern fighter. The frame looks repairable.",
		FR.CARRIER_NAME, FR.sayQ("wreck_scan", "She's dead in the water. Looks salvageable.", {key = "wreck" .. w:getCallSign()}), w.fr_salvage_template))
	if distance(FR.carrier, w) > 2500 then
		addCommsReply("(Bring the " .. FR.CARRIER_NAME .. " within 2.5U to salvage)", function()
			setCommsMessage(FR.sayQ("wreck_far", "Too far for the tractor crew, Captain. Bring us in closer."))
		end)
		return
	end
	if FR.hangarSpace() > 0 then
		addCommsReply("Tow it into the hangar and rebuild it", function()
			local e = FR.addFighter(w.fr_salvage_template, nil, 0.35)
			w:destroy()
			FR.stats.salvaged = (FR.stats.salvaged or 0) + 1
			setCommsMessage(string.format("%s\nThe crew wrestles the wreck aboard. '%s' is in the hangar, battered but flyable. Docked fighters repair over time.",
				FR.sayQ("salvage", "Tractor crew's got it. Bringing her aboard."), e ~= nil and e.name or "It"))
			FR.saveGame("auto")
		end)
	end
	addCommsReply("Strip it for parts (+45 credits)", function()
		FR.addCredits(45, "salvaged parts")
		w:destroy()
		setCommsMessage(FR.sayQ("wreck_empty", "Stripped clean. Somebody beat us to it."))
	end)
end
function FR.haulerComms(c)
	local h = c.hauler
	local shield_frac = h:getShieldLevel(0) / math.max(1, h:getShieldMax(0))
	local hull_frac = h:getHull() / math.max(1, h:getHullMax())
	setCommsMessage(string.format("%s: %s", h:getCallSign(), FR.sayQ("hauler_hail", "This is Halvorsen Combine property. State your business.", {key = "haul" .. c.id})))
	addCommsReply("\"Dump your ore or we open you up.\"", function()
		local chance = 15
		if shield_frac < 0.2 then
			chance = chance + 45
		end
		if hull_frac < 0.7 then
			chance = chance + 25
		end
		if FR.persuade(chance) then
			c.looted = true
			local p = FR.carrier
			FR.recountCargo(p)
			local n = math.min(3, p.cargo)
			if n > 0 then
				FR.addGoods(p, FR.pick({"gold", "dilithium", "platinum"}), n)
			end
			FR.changeStanding("combine", -10, "robbed a Combine hauler")
			FR.changeStanding("marshals", -4, "piracy reported", true)
			FR.crimeBounty(35, "piracy", 60)
			setCommsMessage(FR.sayQ("hauler_dump", "Alright, alright! Ejecting the ore pods!") .. (n > 0 and " Your crew scoops up the pods." or " Your hold is full; the pods drift off."))
		else
			setCommsMessage(FR.sayQ("hauler_refuse", "Get lost.") .. "\n(Knock their shields down first.)")
		end
	end)
end
