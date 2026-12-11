--	Frontier Reach - the Kessick's Reach star system
--
--	Fixed geography (so the story always has the same landmarks) with random
--	filler (asteroid shapes, station services, goods).
--	1 unit (U) = 1000 world units. The map spans roughly 240U x 240U.

FR.stations = {}		--key -> station
FR.station_list = {}	--array of all stations
FR.mining_sites = {}	--{x, y} points in the Tinderbelt
FR.wild_spots = {}		--remote places for bounties, wrecks and hideouts

--	Upgrade templates for the player side
FR.PLAYER_TEMPLATES = {"Benedict", "MP52 Hornet", "ZX-Lindworm", "Striker"}

--	Station definitions.
--	caps: upgrade systems available here. "max" = top level, number = levels above stock
--	shipyard: fighter templates for sale here (needs standing >= shipyard_min)
FR.STATION_DEFS = {
	{key = "lastchance",	name = "Last Chance",		faction = "free",		template = "Large Station",	x = 14000,	y = 46000,
		desc = "Freeport, shipyard and saloon",
		general = "Last Chance is the Reach's freeport. No questions, fair prices, and the only licensed fighter yard this side of the belt.",
		history = "Built from a decommissioned ore barge by a card sharp named Lucky Abara, who won the hull in a game nobody remembers losing.",
		caps = {beam = 2, missiles = 2, shield = 2, hull = 2, impulse = 2, ftl = 1, sensors = 2},
		shipyard = {"MP52 Hornet", "ZX-Lindworm", "Striker"}, shipyard_min = -15, indestructible = true},
	{key = "fort",			name = "Fort Corrigan",		faction = "marshals",	template = "Large Station",	x = -26000,	y = 6000,
		desc = "Reach Marshals headquarters",
		general = "Headquarters of the Reach Marshals. Bounties posted daily. Wanted posters by the airlock.",
		history = "Fort Corrigan was the first permanent structure in the Reach, built to keep the peace during the ore rush of '87. It has been understaffed ever since.",
		caps = {shield = "max", hull = "max", sensors = "max"},
		shipyard = {"MP52 Hornet"}, shipyard_min = 25, indestructible = true},
	{key = "mesa",			name = "Mesa Skyport",		faction = "homestead",	template = "Medium Station",	x = -44000,	y = 24000,
		desc = "Homestead colony skyport above the planet Mesa",
		general = "Mesa Skyport is the heart of the homestead families. Hydroponic decks, the colony school, and Governor Calloway's office.",
		history = "Settled by forty families who pooled everything to buy a claim the Combine had written off as worthless.",
		caps = {hull = 1, impulse = 1}, indestructible = true},
	{key = "prairie",		name = "Prairie Dome",		faction = "homestead",	template = "Small Station",	x = -56000,	y = 2000,
		desc = "Farm habitat and clinic",
		general = "A farm habitat with the only clinic outside Mesa Skyport.",
		history = "Prairie Dome started as a quarantine hulk. The settlers planted wheat in the isolation wards and never left.",
		caps = {hull = 1}, indestructible = true},
	{key = "copper",		name = "Coppervein Rock",		faction = "homestead",	template = "Small Station",	x = -22000,	y = -58000,
		desc = "Homestead mining claim in the Tinderbelt",
		general = "A family-run mining claim. The ore's thin, but it's ours.",
		history = "The Hollow sits on a claim the Combine keeps trying to buy. The families keep saying no.",
		caps = {missiles = 1}, indestructible = true},
	{key = "bitter",		name = "Bitterfrost Depot",		faction = "homestead",	template = "Small Station",	x = -12000,	y = 26000,
		desc = "Water-ice refinery",
		general = "Bitterfrost Depot cracks comet ice into drinking water for half the Reach.",
		history = "Named for the taste of the first batch.", caps = {sensors = 1}},
	{key = "deadwood",		name = "Deadlight Post",		faction = "marshals",	template = "Small Station",	x = 42000,	y = 26000,
		desc = "Marshal outpost",
		general = "A two-deputy outpost watching the southern lanes.",
		history = "Deadlight Post was a toll station until the Marshals bought it for one credit and a promise.",
		caps = {shield = 1, sensors = 1}},
	{key = "prime",			name = "Halvorsen Prime",	faction = "combine",	template = "Huge Station",	x = 70000,	y = -34000,
		desc = "Halvorsen Combine headquarters",
		general = "Halvorsen Prime: corporate headquarters, refinery and private security base of the Halvorsen Mining Combine.",
		history = "Director Elias Halvorsen built the Combine from a single rented drill. He has never lost a claim dispute.",
		caps = {beam = "max", missiles = "max", impulse = "max", ftl = "max"},
		shipyard = {"Striker"}, shipyard_min = 25, indestructible = true},
	{key = "assay",			name = "Assay Office",		faction = "combine",	template = "Medium Station",	x = 40000,	y = -62000,
		desc = "Combine records and ore assay",
		general = "Every ounce of ore mined in the belt is weighed, graded and recorded here.",
		history = "The Assay Office keeps the official claim registry. Rumour says it keeps an unofficial one too.",
		caps = {sensors = 2}, indestructible = true},
	{key = "drillyard",		name = "Drill Yard Seven",	faction = "combine",	template = "Small Station",	x = 18000,	y = -60000,
		desc = "Combine drilling depot",
		general = "Drill Yard Seven services the Combine's mining fleet.",
		history = "Yards One through Six were 'decommissioned'. Nobody at Seven likes talking about it.",
		caps = {hull = 2, impulse = 1}},
	{key = "gasworks",		name = "Gasworks",			faction = "free",		template = "Medium Station",	x = -80000,	y = 42000,
		desc = "Gas giant refinery",
		general = "Gasworks skims fuel from Tumbleweed's upper atmosphere.",
		history = "The refinery has exploded twice. They rebuilt it bigger both times.",
		caps = {ftl = 2, impulse = 2}},
	{key = "whistle",		name = "Whistle Relay",		faction = "free",		template = "Small Station",	x = 0,		y = -94000,
		desc = "Remote waystation",
		general = "Last stop before the outer dark. Coffee's terrible.",
		history = "Whistle Relay was a comms relay until someone added a bar.",
		caps = {sensors = 1, shield = 1}},
	{key = "snakeeyes",		name = "Snake Eyes",		faction = "devils",		template = "Medium Station",	x = -86000,	y = -64000,
		desc = "Unregistered station",
		general = "If you have to ask what Snake Eyes is, you're in the wrong place.",
		history = "Snake Eyes has been 'destroyed' in Marshal reports four times.",
		caps = {beam = "max", missiles = "max"},
		shipyard = {"ZX-Lindworm"}, shipyard_min = -15, indestructible = true, black_market = true},
	{key = "roost",			name = "Jackal's Roost",	faction = "redjacks",	template = "Large Station",	x = 98000,	y = 76000,
		desc = "Red Jack Gang stronghold",
		general = "Home of the Red Jack Gang. Visitors are welcome to leave their cargo and their dignity at the door.",
		history = "Red Jack Mallory took the Roost from its previous owner in a knife fight. The previous owner was a Combine foreman.",
		caps = {beam = 3, missiles = 3}, indestructible = true},
}

--	Where each kind of station shows up in contract generation
FR.STATION_ROLES = {
	homestead = {"mesa", "prairie", "copper", "bitter"},
	lawful = {"lastchance", "fort", "mesa", "prairie", "copper", "bitter", "deadwood", "prime", "assay", "drillyard", "gasworks", "whistle"},
}

function FR.buildWorld()
	FR.buildStar()
	FR.buildBelts()
	FR.buildNebulae()
	FR.buildStations()
	FR.buildWildSpots()
end

function FR.buildStar()
	FR.sun = Planet():setPosition(0, 0):setPlanetRadius(4500):setDistanceFromMovementPlane(-1500)
		:setPlanetAtmosphereTexture("planets/star-1.png"):setPlanetAtmosphereColor(1.0, 0.75, 0.45)
		:setCallSign("Corrigan")
	FR.planets = {}
	local mesa = Planet():setPosition(-38000, 16000):setPlanetRadius(3000):setDistanceFromMovementPlane(-1500)
		:setPlanetSurfaceTexture("planets/planet-2.png"):setPlanetCloudTexture("planets/clouds-2.png")
		:setPlanetAtmosphereTexture("planets/atmosphere.png"):setPlanetAtmosphereColor(0.8, 0.55, 0.35)
		:setCallSign("Mesa")
	mesa:setAxialRotationTime(400)
	FR.planets.mesa = mesa
	local bedrock = Planet():setPosition(62000, -44000):setPlanetRadius(4000):setDistanceFromMovementPlane(-1500)
		:setPlanetSurfaceTexture("planets/planet-4.png"):setPlanetAtmosphereTexture("planets/atmosphere.png")
		:setPlanetAtmosphereColor(0.5, 0.45, 0.4):setCallSign("Bedrock")
	bedrock:setAxialRotationTime(600)
	FR.planets.bedrock = bedrock
	local shard = Planet():setPosition(62000, -53000):setPlanetRadius(900):setDistanceFromMovementPlane(-300)
		:setPlanetSurfaceTexture("planets/moon-1.png"):setCallSign("Shard")
	shard:setOrbit(bedrock, 1500)
	local tumbleweed = Planet():setPosition(-94000, 52000):setPlanetRadius(7000):setDistanceFromMovementPlane(-2000)
		:setPlanetSurfaceTexture("planets/gas-1.png"):setPlanetAtmosphereTexture("planets/atmosphere.png")
		:setPlanetAtmosphereColor(0.9, 0.7, 0.4):setCallSign("Tumbleweed")
	tumbleweed:setAxialRotationTime(300)
	FR.planets.tumbleweed = tumbleweed
	local thistle = Planet():setPosition(-94000, 70000):setPlanetRadius(1100):setDistanceFromMovementPlane(-300)
		:setPlanetSurfaceTexture("planets/moon-2.png"):setCallSign("Thistle")
	thistle:setOrbit(tumbleweed, 2400)
end

--	Scatter asteroids along an arc of a ring around the sun
local function asteroidArc(radius_min, radius_max, angle_start, angle_end, count, record_sites)
	for i = 1, count do
		local a = random(angle_start, angle_end)
		local r = random(radius_min, radius_max)
		local x, y = vectorFromAngle(a, r)
		Asteroid():setPosition(x, y):setSize(random(80, 450))
		if FR.chance(70) then
			local vx, vy = vectorFromAngle(random(0, 360), random(200, 1500))
			VisualAsteroid():setPosition(x + vx, y + vy):setSize(random(60, 300))
		end
		if record_sites and i % 12 == 0 then
			table.insert(FR.mining_sites, {x = x, y = y})
		end
	end
end
function FR.buildBelts()
	--	The Tinderbelt: two thick arcs around Corrigan
	asteroidArc(56000, 68000, 195, 345, 300, true)
	asteroidArc(56000, 66000, 15, 80, 120, true)
	--	Rocks around Jackal's Roost
	for i = 1, 70 do
		local x, y = FR.pointAround(98000, 76000, 3500, 12000)
		Asteroid():setPosition(x, y):setSize(random(100, 500))
	end
	--	A small field near Whistle Relay
	for i = 1, 35 do
		local x, y = FR.pointAround(9000, -100000, 1000, 9000)
		Asteroid():setPosition(x, y):setSize(random(80, 300))
	end
end
function FR.buildNebulae()
	local spots = {
		{-86000, -64000}, {-80000, -56000}, {-93000, -70000}, {-78000, -71000},	--around Snake Eyes
		{-4000, -104000}, {90000, 56000}, {-70000, 60000}, {30000, 80000}, {104000, -10000},
	}
	for i, s in ipairs(spots) do
		Nebula():setPosition(s[1] + random(-1500, 1500), s[2] + random(-1500, 1500))
	end
end

function FR.buildStations()
	for i, def in ipairs(FR.STATION_DEFS) do
		FR.makeStation(def)
	end
end

function FR.makeStation(def)
	local faction_name = FR.F[def.faction].name
	local pool = "RandomHumanNeutral"
	if def.faction == "devils" or def.faction == "redjacks" then
		pool = "Sinister"
	end
	local station = nil
	local ok, err = pcall(function()
		station = placeStation(def.x, def.y, pool, faction_name, def.template)
	end)
	if not ok or station == nil then
		station = SpaceStation():setTemplate(def.template):setFaction(faction_name):setPosition(def.x, def.y)
		station.comms_data = {}
	end
	station:setTemplate(def.template)
	station:setFaction(faction_name)
	station:setCallSign(def.name)
	station:setDescription(def.desc)
	station:setCommsScript(""):setCommsFunction(commsStation)
	local cd = station.comms_data
	cd.general = def.general
	cd.history = def.history
	cd.friendlyness = 50
	if cd.goods == nil then
		cd.goods = {}
	end
	if cd.trade == nil then
		cd.trade = {}
	end
	station.fr_key = def.key
	station.fr_faction = def.faction
	station.fr_def = def
	station:setRepairDocked(true)
	station:setSharesEnergyWithDocked(true)
	station:setRestocksScanProbes(true)
	--	All stations are indestructible so saves and contracts stay valid
	station:setCanBeDestroyed(false)
	--	place_station stores booleans here; the comms utility expects {avail, cost, max}
	local sr = {}
	for i, sys in ipairs({"reactor", "beamweapons", "missilesystem", "maneuver", "impulse", "warp", "jumpdrive", "frontshield", "rearshield"}) do
		local was = cd.system_repair ~= nil and cd.system_repair[sys] or nil
		local avail = was == true or (type(was) == "table" and was.avail == true)
		sr[sys] = {cost = math.random(3, 9), max = random(0.85, 0.99), avail = avail}
	end
	cd.system_repair = sr
	if cd.service_cost == nil then
		cd.service_cost = {}
	end
	--	Upgrade caps per player template
	cd.upgrade_path = {}
	if def.caps ~= nil and upgrade_path ~= nil then
		for t, tmpl in ipairs(FR.PLAYER_TEMPLATES) do
			if upgrade_path[tmpl] ~= nil then
				cd.upgrade_path[tmpl] = {}
				for sys, spec in pairs(def.caps) do
					local path = upgrade_path[tmpl][sys]
					if path ~= nil then
						local top = #path
						local start = path.start or 1
						local lvl = top
						if spec ~= "max" then
							lvl = math.min(top, start + spec)
						end
						cd.upgrade_path[tmpl][sys] = lvl
					end
				end
			end
		end
	end
	--	Faction flavour for goods
	if def.faction == "combine" then
		cd.goods.tritanium = cd.goods.tritanium or {quantity = 6, cost = math.random(35, 50)}
		cd.goods.dilithium = cd.goods.dilithium or {quantity = 4, cost = math.random(45, 60)}
	elseif def.faction == "homestead" then
		cd.goods.food = cd.goods.food or {quantity = 8, cost = math.random(8, 14)}
		cd.trade.medicine = true
	elseif def.faction == "devils" then
		cd.goods.luxury = cd.goods.luxury or {quantity = 5, cost = math.random(40, 60)}
	end
	FR.stations[def.key] = station
	table.insert(FR.station_list, station)
	return station
end

function FR.buildWildSpots()
	--	Remote places used for bounty hideouts, wrecks, ambushes
	FR.wild_spots = {
		{x = 105000, y = 20000,	name = "the Badlands"},
		{x = -60000, y = -90000,	name = "Gallows Drift"},
		{x = 60000, y = 100000,	name = "Rattlesnake Reach"},
		{x = -110000, y = -20000,	name = "the Western Dark"},
		{x = 30000, y = -100000,	name = "Boneyard Gap"},
		{x = -40000, y = 90000,	name = "Coyote Run"},
		{x = 85000, y = -80000,	name = "Halfway Shoals"},
	}
	--	A few rocks at each so hideouts feel like hideouts
	for i, spot in ipairs(FR.wild_spots) do
		for j = 1, 12 do
			local x, y = FR.pointAround(spot.x, spot.y, 1500, 7000)
			Asteroid():setPosition(x, y):setSize(random(100, 400))
		end
	end
end

--	Max-health repairs bought through the comms utility happen while docked
function FR.stationSystemRepairs()
	for i, st in ipairs(FR.station_list) do
		local svc = st.player_system_repair_service
		if svc ~= nil and FR.valid(st) then
			for p, systems in pairs(svc) do
				if FR.valid(p) and p:isDocked(st) then
					for sys, on in pairs(systems) do
						if on then
							local cap = st.comms_data.system_repair[sys] ~= nil and st.comms_data.system_repair[sys].max or 1
							local cur = p:getSystemHealthMax(sys)
							if cur >= cap then
								systems[sys] = nil
							else
								p:setSystemHealthMax(sys, math.min(cap, cur + 0.01))
							end
						end
					end
				end
			end
		end
	end
end

--	Helpers
function FR.stationsOf(faction_key)
	local list = {}
	for i, s in ipairs(FR.station_list) do
		if FR.valid(s) and s.fr_faction == faction_key then
			table.insert(list, s)
		end
	end
	return list
end
--	Stations the players can currently use (not hostile)
function FR.friendlyStations()
	local list = {}
	local p = FR.mainShip()
	for i, s in ipairs(FR.station_list) do
		if FR.valid(s) and (p == nil or not s:isEnemy(p)) then
			table.insert(list, s)
		end
	end
	return list
end
function FR.nearestStation(obj, filter)
	local best, best_d = nil, math.huge
	for i, s in ipairs(FR.station_list) do
		if FR.valid(s) and (filter == nil or filter(s)) then
			local d = distance(obj, s)
			if d < best_d then
				best, best_d = s, d
			end
		end
	end
	return best, best_d
end
function FR.randomStationExcept(list, exclude)
	local options = {}
	for i, s in ipairs(list) do
		if FR.valid(s) and s ~= exclude then
			table.insert(options, s)
		end
	end
	return FR.pick(options)
end
function FR.lawfulStations()
	local list = {}
	for i, key in ipairs(FR.STATION_ROLES.lawful) do
		if FR.valid(FR.stations[key]) then
			table.insert(list, FR.stations[key])
		end
	end
	return list
end
function FR.homesteadStations()
	local list = {}
	for i, key in ipairs(FR.STATION_ROLES.homestead) do
		if FR.valid(FR.stations[key]) then
			table.insert(list, FR.stations[key])
		end
	end
	return list
end
