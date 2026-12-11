--	Frontier Reach - core helpers
--	Settings, scheduler, messaging, geometry, JSON and save/load.
--	Everything lives in the global table FR so it can't collide with the
--	Xansta utilities, which use plenty of plain global names.

FR = FR or {}
FR.version = "1.0.0"
FR.save_key = "frontier_reach_campaign_v1"
FR.tasks = {}
FR.repeaters = {}
FR.msg_counter = 0
FR.STARTING_CREDITS = 250

--------------------------------------------------------------------------
--	Difficulty settings
--------------------------------------------------------------------------
--	All tuning numbers live here so balancing never needs a code hunt.
FR.ENEMY_PRESETS = {
	--	mult: fleet budget vs. the carrier's strength (fighters and hired wingmen
	--	don't count: they're optional help). util: the Xansta "difficulty" global.
	--	surrender: multiplier on the chance that beaten enemies give up.
	--	hail: chance that enemies call a ceasefire mid-battle to make a deal.
	Easy =		{mult = 0.45,	util = 0.5,	surrender = 1.3,	hail = 1.0,		label = "Easy"},
	Normal =	{mult = 0.7,	util = 1,	surrender = 1.0,	hail = 0.6,		label = "Normal"},
	Hard =		{mult = 1.05,	util = 2,	surrender = 0.8,	hail = 0.35,	label = "Hard"},
	Brutal =	{mult = 1.5,	util = 2,	surrender = 0.6,	hail = 0.15,	label = "Brutal"},
}
FR.DIPLOMACY_PRESETS = {
	--	loss/gain: multipliers on standing changes. chance: flat bonus (percent)
	--	to persuasion/bluff/bribe rolls. drift: forgiveness speed toward baseline.
	Lenient =	{loss = 0.6,	gain = 1.3,	chance = 15,	drift = 2.0,	label = "Lenient"},
	Normal =	{loss = 1.0,	gain = 1.0,	chance = 0,		drift = 1.0,	label = "Normal"},
	Harsh =		{loss = 1.5,	gain = 0.8,	chance = -15,	drift = 0.4,	label = "Harsh"},
}
FR.TIMER_PRESETS = {
	--	mult: deadlines and response windows. raid: time between ambient raids.
	Relaxed =	{mult = 1.5,	raid = 1.5,	label = "Relaxed"},
	Normal =	{mult = 1.0,	raid = 1.0,	label = "Normal"},
	Tight =		{mult = 0.7,	raid = 0.7,	label = "Tight"},
}

function FR.readSettings()
	local function setting(key, default)
		local ok, v = pcall(getScenarioSetting, key)
		if not ok or v == nil or v == "" then
			return default
		end
		return v
	end
	FR.settings = {
		enemies =	setting("Enemies", "Normal"),
		diplomacy =	setting("Diplomacy", "Normal"),
		timers =	setting("Timers", "Normal"),
		campaign =	setting("Campaign", "Continue"),
		story =		setting("Story", "On"),
		hangar =	setting("Hangar", "Empty"),
		voices =	setting("Voices", "On"),
		hails =		setting("Battle hails", "By Difficulty"),
	}
	FR.enemy =	FR.ENEMY_PRESETS[FR.settings.enemies] or FR.ENEMY_PRESETS.Normal
	FR.diplo =	FR.DIPLOMACY_PRESETS[FR.settings.diplomacy] or FR.DIPLOMACY_PRESETS.Normal
	FR.timer =	FR.TIMER_PRESETS[FR.settings.timers] or FR.TIMER_PRESETS.Normal
	--	Mid-battle ceasefire offers
	FR.hail_chance = FR.enemy.hail or 0.6
	if FR.settings.hails == "Often" then
		FR.hail_chance = 1.0
	elseif FR.settings.hails == "Off" then
		FR.hail_chance = 0
	end
	--	Globals read by place_station / comms utilities
	difficulty = FR.enemy.util
end

--------------------------------------------------------------------------
--	Scheduler
--------------------------------------------------------------------------
function FR.now()
	return getScenarioTime()
end
function FR.safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		print("[Frontier] script error: " .. tostring(err))
	end
	return ok, err
end
--	Run fn once after a delay (seconds of game time)
function FR.after(seconds, fn)
	table.insert(FR.tasks, {t = FR.now() + seconds, fn = fn})
end
--	Run fn repeatedly
function FR.every(seconds, fn, first_delay)
	table.insert(FR.repeaters, {interval = seconds, next = FR.now() + (first_delay or seconds), fn = fn})
end
function FR.runScheduler()
	local now = FR.now()
	for i = #FR.tasks, 1, -1 do
		local task = FR.tasks[i]
		if now >= task.t then
			table.remove(FR.tasks, i)
			FR.safe(task.fn)
		end
	end
	for i, r in ipairs(FR.repeaters) do
		if now >= r.next then
			r.next = now + r.interval
			FR.safe(r.fn)
		end
	end
end

--------------------------------------------------------------------------
--	Players
--------------------------------------------------------------------------
function FR.players()
	local list = {}
	for i, p in ipairs(getActivePlayerShips()) do
		if p ~= nil and p:isValid() then
			table.insert(list, p)
		end
	end
	return list
end
--	The carrier is the "main" ship. Falls back to any player ship.
function FR.mainShip()
	if FR.carrier ~= nil and FR.carrier:isValid() then
		return FR.carrier
	end
	return FR.players()[1]
end
function FR.isPlayerSide(obj)
	if obj == nil or not obj:isValid() then
		return false
	end
	if obj.typeName == "PlayerSpaceship" then
		return true
	end
	return FR.F ~= nil and FR.F.player ~= nil and obj:getFaction() == FR.F.player.name
end
function FR.credits()
	local p = FR.mainShip()
	if p == nil then
		return 0
	end
	return math.floor(p:getReputationPoints())
end
function FR.addCredits(amount, reason)
	local p = FR.mainShip()
	if p == nil then
		return
	end
	amount = math.floor(amount)
	if amount >= 0 then
		p:addReputationPoints(amount)
	else
		p:takeReputationPoints(-amount)
	end
	if reason ~= nil then
		FR.log(string.format("%s%d credits: %s", amount >= 0 and "+" or "", amount, reason), "Green")
	end
end
--	Returns true and deducts if affordable
function FR.spend(amount)
	local p = FR.mainShip()
	if p == nil then
		return false
	end
	amount = math.floor(amount)
	if p:getReputationPoints() >= amount then
		p:takeReputationPoints(amount)
		return true
	end
	return false
end
--	A rough strength number for the whole player side, used to size fleets.
--	Enemy fleets are sized against the carrier alone: launching fighters (or
--	hiring wingmen) makes a fight easier instead of making the enemy bigger.
function FR.playerPower()
	local p = FR.mainShip()
	return math.max(p ~= nil and (p.shipScore or 20) or 20, 20)
end

--------------------------------------------------------------------------
--	Messaging
--------------------------------------------------------------------------
--	Ship log for every player ship
function FR.log(text, color)
	for i, p in ipairs(FR.players()) do
		p:addToShipLog(text, color or "Yellow")
	end
end
--	Pop-up on the comms-type consoles of every player ship (and the log)
--	Every screen that talks to the outside world: Relay, Operations (3-4 crew),
--	Single Pilot, the separate Comms station and the Strategic Map
FR.COMMS_POSITIONS = {"Relay", "Operations", "Single", "CommsOnly", "AltRelay"}
FR.popup_positions = FR.COMMS_POSITIONS
function FR.popup(text, color, ship)
	FR.msg_counter = FR.msg_counter + 1
	local targets = ship ~= nil and {ship} or FR.players()
	for i, p in ipairs(targets) do
		p:addToShipLog(text, color or "Yellow")
		for j, pos in ipairs(FR.popup_positions) do
			p:addCustomMessage(pos, string.format("fr_msg_%d_%s", FR.msg_counter, pos), text)
		end
	end
end
--	Big main-screen banner for major story beats
function FR.banner(text, seconds)
	globalMessage(text, seconds or 8)
end

--------------------------------------------------------------------------
--	Geometry & random helpers
--------------------------------------------------------------------------
function FR.dist(a, b, c, d)
	return distance(a, b, c, d)
end
function FR.pointAround(x, y, min_r, max_r, angle)
	local a = angle or random(0, 360)
	local r = random(min_r, max_r)
	local dx, dy = vectorFromAngle(a, r)
	return x + dx, y + dy
end
function FR.pick(list)
	if list == nil or #list == 0 then
		return nil
	end
	return list[math.random(1, #list)]
end
function FR.chance(percent)
	return random(0, 100) < percent
end
function FR.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end
function FR.sector(obj_or_x, y)
	if y ~= nil then
		return getSectorName(obj_or_x, y)
	end
	local x, yy = obj_or_x:getPosition()
	return getSectorName(x, yy)
end
function FR.valid(obj)
	return obj ~= nil and obj:isValid()
end
--	A CPU ship has "arrived" when it's docked, or parked right beside the station.
--	AI docking can stall when several ships jostle for the port, so don't rely on it alone.
FR.ARRIVE_RANGE = 3200
function FR.arrivedAt(ship, st)
	if not FR.valid(ship) or not FR.valid(st) then
		return false
	end
	return ship:isDocked(st) or distance(ship, st) < FR.ARRIVE_RANGE
end
function FR.fmtTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end
--	Persuasion roll used by every diplomatic option.
--	base: percent before modifiers. Returns success boolean.
function FR.persuade(base, extra)
	local pct = base + FR.diplo.chance + (extra or 0)
	pct = FR.clamp(pct, 5, 95)
	return FR.chance(pct), pct
end

--------------------------------------------------------------------------
--	Minimal JSON (numbers, strings, booleans, nested tables)
--------------------------------------------------------------------------
local function jsonEscape(s)
	s = string.gsub(s, '\\', '\\\\')
	s = string.gsub(s, '"', '\\"')
	s = string.gsub(s, '\n', '\\n')
	s = string.gsub(s, '\r', '\\r')
	s = string.gsub(s, '\t', '\\t')
	return s
end
local function isArray(t)
	local n = 0
	for k, v in pairs(t) do
		if type(k) ~= "number" then
			return false
		end
		n = n + 1
	end
	return n == #t
end
function FR.jsonEncode(v)
	local t = type(v)
	if t == "nil" then
		return "null"
	elseif t == "boolean" then
		return v and "true" or "false"
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return "0"
		end
		if math.floor(v) == v then
			return string.format("%d", v)
		end
		return string.format("%.4f", v)
	elseif t == "string" then
		return '"' .. jsonEscape(v) .. '"'
	elseif t == "table" then
		local parts = {}
		if isArray(v) and #v > 0 then
			for i, item in ipairs(v) do
				table.insert(parts, FR.jsonEncode(item))
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		for k, item in pairs(v) do
			local it = type(item)
			if it ~= "function" and it ~= "userdata" then
				table.insert(parts, '"' .. jsonEscape(tostring(k)) .. '":' .. FR.jsonEncode(item))
			end
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end
function FR.jsonDecode(str)
	local pos = 1
	local function ws()
		pos = string.find(str, "[^ \t\r\n]", pos) or (#str + 1)
	end
	local parseValue
	local function parseString()
		pos = pos + 1	--skip opening quote
		local out = {}
		while pos <= #str do
			local c = string.sub(str, pos, pos)
			if c == '"' then
				pos = pos + 1
				return table.concat(out)
			elseif c == '\\' then
				local n = string.sub(str, pos + 1, pos + 1)
				local map = {n = "\n", r = "\r", t = "\t", ['"'] = '"', ['\\'] = '\\', ['/'] = '/'}
				if n == "u" then
					table.insert(out, "?")
					pos = pos + 6
				else
					table.insert(out, map[n] or n)
					pos = pos + 2
				end
			else
				table.insert(out, c)
				pos = pos + 1
			end
		end
		error("unterminated string")
	end
	local function parseNumber()
		local s, e = string.find(str, "^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
		if s == nil then
			error("bad number at " .. pos)
		end
		local num = tonumber(string.sub(str, s, e))
		pos = e + 1
		return num
	end
	parseValue = function()
		ws()
		local c = string.sub(str, pos, pos)
		if c == "{" then
			local obj = {}
			pos = pos + 1
			ws()
			if string.sub(str, pos, pos) == "}" then
				pos = pos + 1
				return obj
			end
			while true do
				ws()
				local key = parseString()
				ws()
				pos = pos + 1	--colon
				obj[key] = parseValue()
				ws()
				local d = string.sub(str, pos, pos)
				pos = pos + 1
				if d == "}" then
					return obj
				end
			end
		elseif c == "[" then
			local arr = {}
			pos = pos + 1
			ws()
			if string.sub(str, pos, pos) == "]" then
				pos = pos + 1
				return arr
			end
			while true do
				table.insert(arr, parseValue())
				ws()
				local d = string.sub(str, pos, pos)
				pos = pos + 1
				if d == "]" then
					return arr
				end
			end
		elseif c == '"' then
			return parseString()
		elseif string.sub(str, pos, pos + 3) == "true" then
			pos = pos + 4
			return true
		elseif string.sub(str, pos, pos + 4) == "false" then
			pos = pos + 5
			return false
		elseif string.sub(str, pos, pos + 3) == "null" then
			pos = pos + 4
			return nil
		else
			return parseNumber()
		end
	end
	local ok, result = pcall(parseValue)
	if ok then
		return result
	end
	print("[Frontier] could not read save data: " .. tostring(result))
	return nil
end
--	Numeric keys come back from JSON as strings; this normalises a map.
function FR.numKeys(t)
	local out = {}
	if t == nil then
		return out
	end
	for k, v in pairs(t) do
		out[tonumber(k) or k] = v
	end
	return out
end

--------------------------------------------------------------------------
--	Persistent storage
--------------------------------------------------------------------------
--	A fresh storage object each time, so writes from elsewhere (other scripts,
--	the HTTP API) are never overwritten by a stale copy.
function FR.storage()
	if FR._storage_missing then
		return nil
	end
	local ok, s = pcall(getScriptStorage)
	if ok and s ~= nil then
		return s
	end
	print("[Frontier] ScriptStorage unavailable: campaign progress will not be saved")
	FR._storage_missing = true
	return nil
end
function FR.storageGet(key)
	local s = FR.storage()
	if s == nil then
		return nil
	end
	local ok, v = pcall(function() return s:get(key) end)
	if not ok or v == nil or v == "" then
		return nil
	end
	--	Storage may hand the value back JSON-quoted; unwrap if so.
	if string.sub(v, 1, 1) == '"' then
		local inner = FR.jsonDecode(v)
		if type(inner) == "string" then
			v = inner
		end
	end
	return v
end
function FR.storageSet(key, value)
	local s = FR.storage()
	if s == nil then
		return false
	end
	local ok = pcall(function() s:set(key, value) end)
	return ok
end
