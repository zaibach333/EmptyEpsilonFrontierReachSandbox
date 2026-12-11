-- Name: [Custom] Frontier Reach
-- Description: An open frontier star system for one carrier crew. Take jobs (hauling, smuggling, escorts, drill-rig protection, bounties, rescues, patrols, or outlaw raids), build standing with six factions, talk your way out of trouble or shoot your way through it, and buy, earn or salvage fighters for your hangar.
---
--- An optional seven-chapter story, "The Starheart Claim", unfolds as you play. Progress saves automatically, with checkpoints and three manual save slots.
---
--- No Game Master needed. Crew: one Benedict-class carrier ("Sundowner") plus up to two single-pilot fighters.
-- Type: Replayable Mission
-- Author: Frontier Reach
-- Setting[Enemies]: Size and strength of hostile fleets, scaled to your carrier (fighters and hired wingmen are extra help and don't count)
-- Enemies[Easy]: Smaller, weaker fleets; enemies surrender more readily
-- Enemies[Normal|Default]: Fleets roughly match your strength
-- Enemies[Hard]: Larger fleets; enemies hold out longer
-- Enemies[Brutal]: Much larger fleets; enemies rarely give up
-- Setting[Diplomacy]: How forgiving factions are and how often talking works
-- Diplomacy[Lenient]: Smaller standing losses, persuasion succeeds more often, grudges fade fast
-- Diplomacy[Normal|Default]: Balanced
-- Diplomacy[Harsh]: Big standing losses, persuasion is harder, grudges last
-- Setting[Timers]: Deadlines, response windows and how often raids happen
-- Timers[Relaxed]: Longer deadlines, fewer raids
-- Timers[Normal|Default]: Standard pacing
-- Timers[Tight]: Short deadlines, frequent raids, less time to talk
-- Setting[Campaign]: Which saved campaign to load
-- Campaign[Continue|Default]: Continue the auto-saved campaign (or start fresh if none)
-- Campaign[Last Checkpoint]: Load the last checkpoint (story chapter start or last docking)
-- Campaign[Slot 1]: Load manual save slot 1
-- Campaign[Slot 2]: Load manual save slot 2
-- Campaign[Slot 3]: Load manual save slot 3
-- Campaign[New]: Start a new campaign (saved slots are kept until overwritten)
-- Setting[Story]: The optional story campaign
-- Story[On|Default]: Story chapters are offered as you play
-- Story[Off]: Pure sandbox
-- Setting[Hangar]: Fighters at the start of a new campaign
-- Hangar[Empty|Default]: Start with an empty hangar (buy, earn or salvage fighters)
-- Hangar[One Fighter]: Start with one MP52 Hornet
-- Setting[Voices]: Spoken radio comms (plays on the server computer only)
-- Voices[On|Default]: Characters, pirates, Marshals and hunters speak their lines
-- Voices[Off]: Text only
-- Setting[Battle hails]: Whether enemies call a ceasefire mid-battle to offer a deal (pay to leave, or pay you to let them go)
-- Battle hails[By Difficulty|Default]: Always on Easy, often on Normal, rarely on Hard and Brutal
-- Battle hails[Often]: Every eligible battle
-- Battle hails[Off]: Enemies only talk before the shooting starts

require("utils.lua")
require("place_station_scenario_utility.lua")
require("cpu_ship_diversification_scenario_utility.lua")
require("generate_call_sign_scenario_utility.lua")
require("player_ship_upgrade_downgrade_path_scenario_utility.lua")
require("comms_scenario_utility.lua")
require("frontier_core.lua")
require("frontier_factions.lua")
require("frontier_world.lua")
require("frontier_fleets.lua")
require("frontier_hangar.lua")
require("frontier_contracts.lua")
require("frontier_save.lua")
require("frontier_comms.lua")
require("frontier_story.lua")
require("frontier_wanted.lua")
require("frontier_tactics.lua")
require("frontier_mercs.lua")
require("frontier_workshop.lua")
require("frontier_voice.lua")
pcall(require, "frontier_voice_clips.lua")	--optional: voices are skipped if the clip table is missing
require("frontier_debug.lua")

function init()
	print(string.format("    ----    Scenario: Frontier Reach    ----    Version %s    ----", FR.version))
	if _VERSION ~= nil then
		print("Lua version:", _VERSION)
	end
	FR.readSettings()
	FR.stats = {}
	FR.perks = {}
	FR.tick_acc = 0
	FR.configureCommsUtility()
	playerShipUpgradeDowngradeData()
	FR.tuneCarrierPath()
	initializeGoodDescription()
	FR.registerGood("contraband", "sealed crates (contraband)")
	FR.createFactions()
	FR.applyAllRelations()
	FR.buildWorld()
	--	The crew's carrier, parked off Last Chance
	local lx, ly = FR.stations.lastchance:getPosition()
	FR.spawnCarrier(lx + 1800, ly + 1200)
	onNewPlayerShip(function(p)
		if not p.fr_initialized then
			FR.safe(FR.initPlayerShip, p)
		end
	end)
	local loaded = FR.loadAtStart()
	if not loaded then
		FR.addCredits(FR.STARTING_CREDITS)
		if FR.settings.hangar == "One Fighter" then
			FR.addFighter("MP52 Hornet")
		end
	end
	FR.applyAllRelations()
	for i = 1, #FR.PATROL_ROUTES do
		FR.spawnPatrol(i)
	end
	FR.scheduleAmbient()
	FR.addGMButtons()
	FR.after(3, function()
		local said = FR.sayQ(loaded and "welcome_back" or "welcome_new", nil, {ambient = true})
		FR.popup((said ~= "" and ("Radio: " .. said .. "\n\n") or "") .. FR.welcomeText(loaded), "Cyan")
	end)
end

function FR.configureCommsUtility()
	--	Flags read by comms_scenario_utility.lua
	stations_sell_goods = true
	stations_buy_goods = true
	stations_trade_goods = true
	stations_repair_ships = true
	stations_improve_ships = true
	upgrade_downgrade_path = true
	include_goods_for_sale_in_status = true
	include_ordnance_in_status = true
	station_general_information = true
	station_history = true
	max_repeat_loop = 50
	if base_upgrade_cost == nil then
		base_upgrade_cost = 5
	end
end

function FR.scheduleAmbient()
	FR.every(120, function() FR.saveGame("auto") end)
	FR.every(60, FR.standingDrift)
	FR.every(30, FR.wildernessCheck, 240)
	FR.every(20, FR.trafficCheck, 5)
	FR.every(30, FR.patrolCheck, 30)
	FR.every(480, FR.hunterCheck, 300)
	FR.every(900, FR.ambientSalvage, 600)
	FR.every(5, FR.updatePlayerWidgets, 2)
	FR.every(2, FR.debugPoll, 2)
	FR.every(60, FR.bountyHunterCheck, 300)
	FR.every(60, FR.bountyDecay, 60)
	FR.every(1, FR.updatePrisoners, 1)
	FR.every(1, FR.updateTandemJumps, 1)
	FR.every(1, function() FR.safe(FR.updateMercs) end, 1)
	FR.every(30, FR.defenceCheck, 1)
	local function nextRaid()
		FR.after(random(420, 600) * FR.timer.raid, function()
			FR.raidCheck()
			nextRaid()
		end)
	end
	nextRaid()
	FR.next_wild_encounter = FR.now() + 300 * FR.timer.raid
end

function FR.updatePlayerWidgets()
	for i, p in ipairs(FR.players()) do
		if not p.fr_initialized then
			FR.initPlayerShip(p)
		end
		if updatePlayerInventoryButtonUtility ~= nil then
			FR.safe(updatePlayerInventoryButtonUtility, p)
		end
		local summary = string.format("Credits: %d", FR.credits())
		if p.fr_credit_info ~= summary then
			p.fr_credit_info = summary
			for j, pos in ipairs(FR.COMMS_POSITIONS) do
				p:addCustomInfo(pos, "fr_credits_" .. pos, summary, 49)
			end
		end
	end
end

function FR.welcomeText(loaded)
	local t = {
		loaded and "Welcome back to Kessick's Reach." or "Welcome to Kessick's Reach, Captain.",
		"",
		string.format("Your carrier, the %s, is parked off Last Chance, the freeport. You have %d credits.", FR.CARRIER_NAME, FR.credits()),
		"Hail or dock at stations: the Job board has contracts, the Faction office shows your standing, and Last Chance's Shipyard sells fighters.",
		"Pirates will usually talk before they shoot. Answer their hails.",
		"Contracts, Standings and the Captain's log (saves) are buttons on Relay, Operations and Single Pilot.",
	}
	return table.concat(t, "\n")
end

--	Optional GM helpers. The scenario never needs a GM; these are for testing.
function FR.addGMButtons()
	clearGMFunctions()
	addGMFunction("+500 credits", function() FR.addCredits(500, "GM gift") end)
	addGMFunction("Save now", function() FR.saveGame("auto") addGMMessage("Saved.") end)
	addGMFunction("Story: next chapter", function()
		if FR.story.active ~= nil then
			FR.storyComplete("Skipped by GM.", 0, 5)
		else
			FR.story.next_offer = 0
		end
	end)
	addGMFunction("Spawn pirates", function()
		local p = FR.mainShip()
		if p ~= nil then
			FR.spawnTollGroup("redjacks", p)
		end
	end)
	addGMFunction("Raid a colony", function() FR.raidCheck() end)
	addGMFunction("Spawn salvage", function() FR.ambientSalvage() end)
	addGMFunction("Show standings", function() addGMMessage(FR.standingSummary()) end)
end

function update(delta)
	FR.runScheduler()
	FR.updateVoice()
	FR.tick_acc = (FR.tick_acc or 0) + delta
	if FR.tick_acc < 1 then
		return
	end
	FR.tick_acc = 0
	FR.safe(FR.updateGroups)
	FR.safe(FR.updateContracts)
	FR.safe(FR.updateHangar)
	FR.safe(FR.storyUpdate)
	FR.safe(FR.dockCheckpointCheck)
	FR.safe(FR.stationSystemRepairs)
end
