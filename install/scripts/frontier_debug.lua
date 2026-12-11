--	Frontier Reach - debug command channel (for testing without a GM)
--
--	The scenario polls the ScriptStorage key "frontier_debug_cmd". Anything that
--	can write ScriptStorage (e.g. EmptyEpsilon's HTTP API: httpserver=8080, POST
--	to /exec.lua) can trigger events and read state. The result is written to
--	"frontier_debug_result" as JSON. Does nothing unless a command is written.
--
--	Commands:
--		status							scenario state summary
--		pirates [redjacks|outlaws]		spawn a toll group on the carrier
--		raid							Red Jack raid on a settlement
--		hunter							Marshal posse (only if Marshals are Hostile)
--		salvage							derelict fighter sighting
--		credits <n>						add credits
--		story							start the next story chapter now
--		story_complete					force-complete the active chapter
--		contract <kind> <station_key>	generate and accept a contract
--		move <x> <y>					move the carrier
--		near <station_key>				move the carrier next to a station
--		dock <station_key>				move next to and dock at a station
--		talk <target> [i,j,k]			open comms and click replies by index;
--										target: station:<key> | group:<n> | enemy | ship:<callsign>
--		wanted							take the warrant for the next Most Wanted target
--		bounty <law|gang> <n>			post a bounty on the players
--		hunters							spawn bounty hunters on the carrier
--		save <slot> / restore			save, or restore the checkpoint
--		standing <faction> <value>		set standing

FR.DEBUG_KEY = "frontier_debug_cmd"
FR.DEBUG_RESULT = "frontier_debug_result"

local function words(s)
	local out = {}
	for w in string.gmatch(s, "%S+") do
		table.insert(out, w)
	end
	return out
end

function FR.debugStatus()
	local s = {
		time = math.floor(FR.now()),
		credits = FR.credits(),
		standing = {},
		contracts = {},
		groups = {},
		fighters = {},
		story = {stage = FR.story.stage, path = FR.story.path, offered = FR.story.offered,
			active = FR.story.active ~= nil and FR.story.active.def.title or nil,
			status = FR.storyStatusLine ~= nil and FR.storyStatusLine() or nil},
	}
	for k, v in pairs(FR.standing) do
		s.standing[k] = string.format("%s %.1f", FR.tier(k).name, v)
	end
	for i, c in ipairs(FR.contracts) do
		table.insert(s.contracts, FR.contractStatus(c))
	end
	local c = FR.carrier
	for i, g in ipairs(FR.groups) do
		local leader = FR.groupLeader(g)
		table.insert(s.groups, string.format("#%d %s %s/%s ships=%d leader=%s dist=%s", i, g.faction, g.purpose, g.state, #FR.groupShips(g),
			leader ~= nil and leader:getCallSign() or "-", (leader ~= nil and FR.valid(c)) and string.format("%.1fU", distance(leader, c) / 1000) or "-"))
	end
	for i, e in ipairs(FR.hangar.fighters) do
		table.insert(s.fighters, string.format("%s %s %s", e.name, e.template, FR.valid(e.ship) and (e.ship:isDocked(c) and "docked" or "flying") or "missing"))
	end
	if FR.valid(c) then
		local x, y = c:getPosition()
		s.carrier = string.format("%s hull %d/%d at %d,%d (%s) cargo free %d", c:getCallSign(), math.floor(c:getHull()), math.floor(c:getHullMax()), math.floor(x), math.floor(y), FR.sector(c), math.floor(c.cargo or -1))
	end
	return s
end

--	Run a comms function headlessly, capturing message and replies, then click a path
function FR.debugTalk(target, path)
	local p = FR.carrier
	local real_msg, real_reply = setCommsMessage, addCommsReply
	local message, replies = nil, {}
	setCommsMessage = function(m) message = m end
	addCommsReply = function(label, fn) table.insert(replies, {label = label, fn = fn}) end
	local clicked = {}
	local ok, err = pcall(function()
		comms_source = p
		comms_target = target
		local f = target.typeName == "SpaceStation" and commsStation or FR.shipComms
		f(p, target)
		for i, idx in ipairs(path) do
			local r = replies[idx]
			if r == nil then
				error("no reply #" .. idx)
			end
			table.insert(clicked, r.label)
			message, replies = nil, {}
			r.fn(p, target)
		end
	end)
	setCommsMessage, addCommsReply = real_msg, real_reply
	local labels = {}
	for i, r in ipairs(replies) do
		table.insert(labels, i .. ": " .. r.label)
	end
	return {ok = ok, error = not ok and tostring(err) or nil, clicked = clicked, message = message, replies = labels}
end

local function findTarget(spec)
	local kind, name = string.match(spec, "^(%a+):(.+)$")
	if spec == "enemy" then
		local best, bd = nil, math.huge
		for i, g in ipairs(FR.groups) do
			local active = g.state ~= "leaving" and g.state ~= "surrendered"
			for j, s in ipairs(active and FR.groupShips(g) or {}) do
				if s:isEnemy(FR.carrier) or g.purpose == "claim" or g.purpose == "bounty" then
					local d = distance(s, FR.carrier)
					if d < bd then
						best, bd = FR.groupLeader(g), d
					end
				end
			end
		end
		return best
	elseif kind == "station" then
		return FR.stations[name]
	elseif kind == "group" then
		local g = FR.groups[tonumber(name)]
		return g ~= nil and FR.groupLeader(g) or nil
	elseif kind == "ship" then
		for i, o in ipairs(getAllObjects()) do
			if o.typeName == "CpuShip" and o:getCallSign() == name then
				return o
			end
		end
	end
	return nil
end

function FR.debugRun(cmd)
	local w = words(cmd)
	local op = w[1]
	local c = FR.carrier
	if op == "status" then
		return FR.debugStatus()
	elseif op == "pirates" then
		local g = FR.spawnTollGroup(w[2] or "redjacks", c)
		--	bring them in close so the parley starts right away
		local x, y = c:getPosition()
		for i, s in ipairs(FR.groupShips(g)) do
			s:setPosition(x + 6500 + i * 300, y)
		end
		return "spawned group with " .. #g.ships .. " ships, demand " .. g.demand
	elseif op == "ceasefire" then
		--	ceasefire [winning|losing]: pirates next to the carrier call a ceasefire mid-fight
		local g = FR.spawnTollGroup("redjacks", c)
		local x, y = c:getPosition()
		for i, s in ipairs(FR.groupShips(g)) do
			s:setPosition(x + 3000 + i * 300, y)
		end
		FR.resolveGroup(g, "refused", "fight")
		g.player_engaged = true
		FR.startCeasefire(g, w[2] or "winning")
		local leader = FR.groupLeader(g)
		return {state = g.state, kind = g.ceasefire, faction = leader:getFaction(), hostile = leader:isEnemy(c)}
	elseif op == "raid" then
		FR.raidCheck()
		return "raid launched"
	elseif op == "hunter" then
		FR.hunterCheck()
		return "hunter check run"
	elseif op == "salvage" then
		FR.ambientSalvage()
		return "salvage roll done"
	elseif op == "credits" then
		FR.addCredits(tonumber(w[2]) or 500, "debug")
		return FR.credits()
	elseif op == "story" then
		if FR.story.active == nil then
			FR.storyStart()
		end
		return FR.story.active ~= nil and FR.story.active.def.title or "no chapter"
	elseif op == "story_complete" then
		FR.storyComplete("debug", 0, 5)
		return "stage " .. FR.story.stage
	elseif op == "contract" then
		local st = FR.stations[w[3] or "lastchance"]
		local gen = FR.CT[w[2] or "delivery"]
		if st == nil or gen == nil then
			return "unknown station or kind"
		end
		local con = gen.gen(st)
		if con == nil then
			return "generator returned nil"
		end
		local ok, msg = FR.acceptContract(con, c)
		return {ok = ok, msg = msg}
	elseif op == "move" then
		c:commandUndock()
		c:setPosition(tonumber(w[2]), tonumber(w[3]))
		return "moved"
	elseif op == "near" or op == "dock" then
		local st = FR.stations[w[2]]
		if st == nil then
			return "unknown station"
		end
		local x, y = st:getPosition()
		c:setPosition(x + 1500, y)
		if op == "dock" then
			c:commandDock(st)
		end
		return op .. " " .. st:getCallSign()
	elseif op == "talk" then
		local target = findTarget(w[2] or "enemy")
		if target == nil then
			return "no such target"
		end
		local path = {}
		for n in string.gmatch(w[3] or "", "%d+") do
			table.insert(path, tonumber(n))
		end
		return FR.debugTalk(target, path)
	elseif op == "wanted" then
		local w = FR.nextMostWanted()
		if w == nil then
			return "board is clear"
		end
		local con = FR.CT.mostwanted.gen(FR.stations.fort, w)
		local ok, msg = FR.acceptContract(con, c)
		return {ok = ok, target = w.name, msg = msg}
	elseif op == "bounty" then
		FR.addBounty(w[2] or "law", tonumber(w[3]) or 100, "debug")
		return FR.bountyText()
	elseif op == "hunters" then
		local g = FR.spawnBountyHunters(c)
		local x, y = c:getPosition()
		for i, s in ipairs(FR.groupShips(g)) do
			s:setPosition(x + 6500 + i * 300, y)
		end
		return "hunters spawned: " .. #g.ships
	elseif op == "save" then
		FR.saveGame(w[2] or "slot1", "debug save")
		return "saved"
	elseif op == "restore" then
		FR.restoreCheckpoint()
		return "restored"
	elseif op == "standing" then
		FR.standing[w[2]] = tonumber(w[3]) or 0
		FR.applyRelation(w[2])
		return FR.standingText(w[2])
	end
	return "unknown command: " .. tostring(op)
end

function FR.debugPoll()
	local cmd = FR.storageGet(FR.DEBUG_KEY)
	if cmd == nil or cmd == "" then
		return
	end
	FR.storageSet(FR.DEBUG_KEY, "")
	local ok, res = pcall(FR.debugRun, cmd)
	if not ok then
		print("[Frontier] debug command error: " .. tostring(res))
	end
	FR.storageSet(FR.DEBUG_RESULT, FR.jsonEncode({cmd = cmd, ok = ok, result = res, t = math.floor(FR.now())}))
end
