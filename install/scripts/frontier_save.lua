--	Frontier Reach - saves, checkpoints and recovery
--
--	Slots (all in EmptyEpsilon's ScriptStorage file):
--		auto		every 2 minutes and after contracts / story missions
--		checkpoint	when a story mission starts, and when docking at a friendly
--					station (at most every 5 minutes)
--		slot1-3		manual saves from the "Captain's log" buttons
--	The Campaign scenario setting picks which one loads at start.
--	"Restore checkpoint" is also available mid-game from the Captain's log.

FR.SAVE_SLOTS = {"auto", "checkpoint", "slot1", "slot2", "slot3"}
FR.TOW_POSITIONS = {"Relay", "Operations", "Single", "CommsOnly", "AltRelay", "Helms"}
FR.last_checkpoint_time = -1000
FR.home_station_key = "lastchance"

function FR.slotKey(slot)
	return FR.save_key .. "_" .. slot
end

--	Snapshot of everything that persists
function FR.captureState(label)
	local c = FR.carrier
	local state = {
		version = FR.version,
		label = label,
		saved_at = os ~= nil and os.time ~= nil and os.time() or 0,
		playtime = (FR.playtime_offset or 0) + FR.now(),
		credits = FR.credits(),
		standing = {},
		overrides = {},
		carrier_levels = FR.valid(c) and FR.copyLevels(c) or nil,
		carrier_goods = FR.valid(c) and c.goods or {},
		fighters = {},
		hangar_capacity = FR.hangar.capacity,
		story = FR.story ~= nil and FR.storySaveData() or nil,
		stats = FR.stats,
		perks = FR.perks,
		home = FR.home_station_key,
		bounty = FR.bounty,
		most_wanted = FR.most_wanted_done,
		gang_kills = FR.gang_kills,
		settings = FR.settings,
		defences = FR.defence_funded,
		news = FR.news,
		mercs = FR.mercSaveData ~= nil and FR.mercSaveData() or nil,
	}
	for k, v in pairs(FR.standing) do
		state.standing[k] = math.floor(v * 10) / 10
	end
	for k, v in pairs(FR.relation_override) do
		state.overrides[k] = v
	end
	for i, e in ipairs(FR.hangar.fighters) do
		local levels = FR.valid(e.ship) and FR.copyLevels(e.ship) or e.levels
		table.insert(state.fighters, {name = e.name, template = e.template, levels = levels, mounts = e.mounts})
	end
	state.waypoints = FR.captureWaypoints()
	return state
end

--	Crew-placed waypoints on the carrier (script/mission markers are skipped)
function FR.captureWaypoints()
	local c = FR.carrier
	local list = {}
	if not FR.valid(c) then
		return list
	end
	pcall(function()
		for i = 1, c:getWaypointCount() do
			local x, y = c:getWaypoint(i)
			if x ~= nil and y ~= nil and not (FR.script_waypoints or {})[FR.waypointKey(x, y)] then
				table.insert(list, {x = math.floor(x + 0.5), y = math.floor(y + 0.5)})
			end
		end
	end)
	return list
end
function FR.restoreWaypoints(list)
	local c = FR.carrier
	if not FR.valid(c) then
		return
	end
	pcall(function()
		--	getWaypoint is 1-indexed but commandRemoveWaypoint is 0-indexed
		for i = c:getWaypointCount(), 1, -1 do
			c:commandRemoveWaypoint(i - 1)
		end
	end)
	FR.script_waypoints = {}
	for i, w in ipairs(list or {}) do
		if type(w) == "table" and tonumber(w.x) ~= nil and tonumber(w.y) ~= nil then
			pcall(function() c:commandAddWaypoint(tonumber(w.x), tonumber(w.y)) end)
		end
	end
end

function FR.saveGame(slot, label)
	slot = slot or "auto"
	if FR.loading then
		return false
	end
	local ok, encoded = pcall(FR.jsonEncode, FR.captureState(label or slot))
	if not ok then
		print("[Frontier] save failed: " .. tostring(encoded))
		return false
	end
	local stored = FR.storageSet(FR.slotKey(slot), encoded)
	if slot ~= "auto" and slot ~= "checkpoint" then
		FR.log(stored and ("Captain's log saved to " .. slot .. ".") or "Save failed: ScriptStorage unavailable.", stored and "Green" or "Red")
	end
	return stored
end
function FR.readSave(slot)
	local raw = FR.storageGet(FR.slotKey(slot))
	if raw == nil then
		return nil
	end
	local state = FR.jsonDecode(raw)
	if type(state) ~= "table" then
		return nil
	end
	return state
end
function FR.checkpoint(reason)
	FR.last_checkpoint_time = FR.now()
	FR.saveGame("checkpoint", reason)
	FR.log("Checkpoint saved: " .. (reason or ""), "Green")
end
--	Describe a slot for buttons
function FR.slotDescription(slot)
	local s = FR.readSave(slot)
	if s == nil then
		return slot .. ": empty"
	end
	local minutes = math.floor((s.playtime or 0) / 60)
	return string.format("%s: %s, %d credits, %dh%02dm played", slot, s.label or "", s.credits or 0, math.floor(minutes / 60), minutes % 60)
end

--	Apply a saved state. mid_game = true when restoring during play.
function FR.applyState(state, mid_game)
	FR.loading = true
	FR.playtime_offset = (state.playtime or 0) - FR.now()
	--	Standing
	for k, v in pairs(state.standing or {}) do
		if FR.standing[k] ~= nil then
			FR.standing[k] = v
		end
	end
	FR.relation_override = {}
	for k, v in pairs(state.overrides or {}) do
		FR.relation_override[k] = v
	end
	FR.applyAllRelations()
	FR.stats = state.stats or FR.stats
	FR.perks = state.perks or FR.perks
	if state.bounty ~= nil then
		FR.bounty = {law = state.bounty.law or 0, gang = state.bounty.gang or 0}
	end
	if state.most_wanted ~= nil then
		FR.most_wanted_done = state.most_wanted
	end
	FR.gang_kills = state.gang_kills or FR.gang_kills
	FR.defence_funded = {}
	FR.news = {}
	for i, n in ipairs(state.news or {}) do
		if type(n) == "table" and type(n.text) == "string" then
			table.insert(FR.news, {t = tonumber(n.t) or 0, text = n.text})
		end
	end
	for k, v in pairs(state.defences or {}) do
		if type(v) == "number" then
			FR.defence_funded[k] = v
		end
	end
	if FR.defenceCheck ~= nil then
		FR.safe(FR.defenceCheck)
	end
	FR.hangar.capacity = state.hangar_capacity or FR.hangar.capacity
	if state.home ~= nil and FR.stations[state.home] ~= nil then
		FR.home_station_key = state.home
	end
	--	Clear the current situation when restoring mid-game
	if mid_game then
		if FR.abortAllContracts ~= nil then
			FR.abortAllContracts(true)
		end
		if FR.storyAbortActive ~= nil then
			FR.storyAbortActive(true)
		end
		FR.clearHostilesNearPlayers()
		for i, pr in ipairs(FR.prisoners or {}) do
			if FR.valid(pr.ship) then
				pr.ship.fr_on_destroyed = nil
				pr.ship:destroy()
			end
			pr.done = true
		end
	end
	--	Carrier
	local c = FR.carrier
	if FR.valid(c) then
		if state.carrier_levels ~= nil then
			FR.applyLevels(c, state.carrier_levels, true)
		end
		c.goods = {}
		for good, qty in pairs(state.carrier_goods or {}) do
			c.goods[good] = qty
		end
		FR.recountCargo(c)
		if state.waypoints ~= nil then
			FR.restoreWaypoints(state.waypoints)
		end
		c:setHull(c:getHullMax())
		local home = FR.stations[FR.home_station_key]
		if FR.valid(home) then
			local hx, hy = home:getPosition()
			c:setPosition(hx + 1800, hy + 1200)
		end
		--	Credits: set exactly
		local diff = (state.credits or 0) - c:getReputationPoints()
		if diff > 0 then
			c:addReputationPoints(diff)
		elseif diff < 0 then
			c:takeReputationPoints(-diff)
		end
	end
	--	Fighters: remove current ones (crew go back aboard the carrier), respawn saved ones
	for i, e in ipairs(FR.hangar.fighters) do
		if FR.valid(e.ship) then
			if FR.valid(c) then
				e.ship:transferPlayersToShip(c)
			end
			e.ship:destroy()
		end
	end
	FR.hangar.fighters = {}
	for i, fd in ipairs(state.fighters or {}) do
		local entry = {name = fd.name, template = fd.template, levels = fd.levels, mounts = type(fd.mounts) == "table" and fd.mounts or nil}
		table.insert(FR.hangar.fighters, entry)
		FR.spawnFighter(entry)
	end
	--	Hired wingmen: the current ones go home quietly, the saved ones come back
	if FR.mercRestore ~= nil then
		FR.safe(FR.mercRestore, state.mercs)
	end
	--	Story
	if state.story ~= nil and FR.storyLoadData ~= nil then
		FR.storyLoadData(state.story)
	end
	FR.loading = false
end

function FR.loadAtStart()
	local campaign = FR.settings.campaign
	local slot = nil
	if campaign == "New" then
		FR.log("New campaign started.", "Green")
		return false
	elseif campaign == "Last Checkpoint" then
		slot = "checkpoint"
	elseif campaign == "Slot 1" then
		slot = "slot1"
	elseif campaign == "Slot 2" then
		slot = "slot2"
	elseif campaign == "Slot 3" then
		slot = "slot3"
	else
		slot = "auto"
	end
	local state = FR.readSave(slot)
	if state == nil and slot == "auto" then
		state = FR.readSave("checkpoint")
	end
	if state == nil then
		FR.log("No saved campaign found; starting fresh.", "Green")
		return false
	end
	FR.applyState(state, false)
	FR.log(string.format("Campaign loaded (%s). Welcome back to Kessick's Reach.", slot), "Green")
	return true
end

function FR.restoreCheckpoint()
	local state = FR.readSave("checkpoint")
	if state == nil then
		FR.popup("No checkpoint has been saved yet.", "Red")
		return
	end
	FR.applyState(state, true)
	FR.popup("Checkpoint restored: " .. (state.label or "") .. ". The Reach looks the way you remember it.", "Green")
end

--	Clears encounter groups (not patrols, not contract targets in their lairs)
function FR.clearHostilesNearPlayers()
	for i, g in ipairs(FR.groups) do
		if g.purpose ~= "patrol" and g.purpose ~= "bounty" and g.purpose ~= "convoy" and g.purpose ~= "hostage" then
			for j, s in ipairs(FR.groupShips(g)) do
				s:destroy()
			end
			g.done = true
		end
	end
end

--------------------------------------------------------------------------
--	Carrier "destruction": disabled and towed instead of game over
--------------------------------------------------------------------------
function FR.carrierDisabled()
	if FR.disabled_pending then
		return
	end
	FR.disabled_pending = true
	local c = FR.carrier
	c:setHull(math.max(2, c:getHullMax() * 0.1))
	FR.clearHostilesNearPlayers()
	local home = FR.nearestStation(c, function(s) return not s:isEnemy(c) end) or FR.stations.lastchance
	local hx, hy = home:getPosition()
	c:setPosition(hx + 1800, hy + 1200)
	FR.banner(string.format("The %s is crippled! A salvage tug from %s drags her into dock. %s", FR.CARRIER_NAME, home:getCallSign(),
		FR.sayQ("tow", "Easy now, we've got you. Tugging you in.", {ambient = true})), 10)
	FR.stats.times_towed = (FR.stats.times_towed or 0) + 1
	local bill = math.floor(math.max(30, FR.credits() * 0.25))
	local function clear()
		for i, pos in ipairs(FR.TOW_POSITIONS) do
			c:removeCustom("fr_tow_restore_" .. pos)
			c:removeCustom("fr_tow_pay_" .. pos)
		end
		FR.disabled_pending = false
	end
	for i, pos in ipairs(FR.TOW_POSITIONS) do
		c:addCustomButton(pos, "fr_tow_pay_" .. pos, string.format("Pay repairs (%d cr)", bill), function()
			if not FR.disabled_pending then
				return
			end
			local taken = math.min(bill, FR.credits())
			FR.addCredits(-taken, "salvage tug and repair bill")
			c:setHull(c:getHullMax() * 0.6)
			clear()
		end, 1)
		c:addCustomButton(pos, "fr_tow_restore_" .. pos, "Restore last checkpoint", function()
			if not FR.disabled_pending then
				return
			end
			clear()
			FR.restoreCheckpoint()
		end, 2)
	end
	FR.popup(string.format("Choose: pay the %d credit repair bill and carry on, or restore your last checkpoint.", bill), "Red", c)
end

--------------------------------------------------------------------------
--	Captain's log buttons (Relay / Operations / Single)
--------------------------------------------------------------------------
local LOG_SUB = {"fr_log_s1", "fr_log_s2", "fr_log_s3", "fr_log_restore", "fr_log_confirm", "fr_log_close"}
function FR.addSaveButtons(p, pos)
	p:addCustomButton(pos, "fr_log_" .. pos, "Captain's log...", function()
		FR.openCaptainsLog(p, pos)
	end, 52)
end
function FR.closeCaptainsLog(p, pos)
	for i, name in ipairs(LOG_SUB) do
		p:removeCustom(name .. "_" .. pos)
	end
end
function FR.openCaptainsLog(p, pos)
	FR.closeCaptainsLog(p, pos)
	for i = 1, 3 do
		local slot = "slot" .. i
		p:addCustomButton(pos, "fr_log_s" .. i .. "_" .. pos, "Save to slot " .. i, function()
			FR.saveGame(slot, "Manual save " .. i)
			p:addCustomMessage(pos, "fr_log_saved_" .. pos, FR.slotDescription(slot))
			FR.closeCaptainsLog(p, pos)
		end, 53 + i)
	end
	p:addCustomButton(pos, "fr_log_restore_" .. pos, "Restore checkpoint...", function()
		p:removeCustom("fr_log_restore_" .. pos)
		p:addCustomButton(pos, "fr_log_confirm_" .. pos, "CONFIRM restore", function()
			FR.closeCaptainsLog(p, pos)
			FR.restoreCheckpoint()
		end, 57)
		p:addCustomMessage(pos, "fr_log_restore_msg_" .. pos, "Restoring rewinds credits, standing, upgrades, fighters, cargo, waypoints and story to:\n" .. FR.slotDescription("checkpoint") .. "\nActive contracts will be cancelled. Press CONFIRM to proceed.")
	end, 57)
	p:addCustomButton(pos, "fr_log_close_" .. pos, "Close log", function()
		FR.closeCaptainsLog(p, pos)
	end, 58)
	local lines = {}
	for i, slot in ipairs(FR.SAVE_SLOTS) do
		table.insert(lines, FR.slotDescription(slot))
	end
	p:addCustomMessage(pos, "fr_log_info_" .. pos, "Saved games:\n" .. table.concat(lines, "\n") .. "\n\nTo load a slot at startup, pick it in the Campaign setting.")
end

--	Called every second: checkpoint on docking at a friendly station
function FR.dockCheckpointCheck()
	local c = FR.carrier
	if not FR.valid(c) then
		return
	end
	local docked = c:getDockedWith()
	if docked ~= nil and docked.typeName == "SpaceStation" and not docked:isEnemy(c) then
		if docked.fr_key ~= nil then
			FR.home_station_key = docked.fr_key
		end
		if FR.now() - FR.last_checkpoint_time > 300 then
			FR.checkpoint("docked at " .. docked:getCallSign())
		end
	end
end
