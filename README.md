# Frontier Reach

An EmptyEpsilon scenario set in a lawless frontier star system. Run it with one bridge crew: no Game Master needed.

Your crew flies the **Sundowner**, a Benedict-class carrier. Take jobs, build (or burn) your standing with six factions, talk your way out of trouble or shoot your way through it, and fill your hangar with fighters you buy, earn or salvage. Climb the Marshals' **Most Wanted** ladder, and watch your back if someone puts a price on *your* heads. An optional seven-chapter story, *The Starheart Claim*, unfolds alongside the sandbox.

- **Players:** one carrier crew (any number of stations), plus up to two single-pilot fighters
- **Length:** open-ended; the story takes several sessions, and progress saves automatically
- **EmptyEpsilon version:** built against the classic (pre-ECS) scripting API, as shipped on Steam in late 2026. Uses the stock scenario utilities that ship with the game.

---

## Installing

Only the computer that **hosts** the game needs the files. Clients just connect.

**Option A: script.** From this folder, run:

```
powershell -ExecutionPolicy Bypass -File deploy.ps1
```

If EmptyEpsilon isn't in the default Steam location, add `-EEPath "D:\path\to\EmptyEpsilon"`.

**Option B: by hand.** Everything the game needs is in the `install` folder, which is laid out like EmptyEpsilon's own folder:

```
install/
  scripts/                            the scenario and its frontier_*.lua files
  resources/audio/scenario/frontier/  the voice clips (fr_*.ogg)
```

Copy the **contents** of `install` (the `scripts` and `resources` folders) into your EmptyEpsilon folder, and let Windows merge them with the folders that are already there. Nothing in the game's own files gets replaced. Without the voice clips the scenario still works, just silently.

**Option C: the zip.** Download `EmptyEpsilonFrontierReachSandbox.zip` from the [latest release](https://github.com/zaibach333/EmptyEpsilonFrontierReachSandbox/releases/latest) and unzip it into your EmptyEpsilon folder. (`deploy.ps1` also builds the same zip in `install` every time it runs.)

Then start EmptyEpsilon, start a server, and pick **[Custom] Frontier Reach** from the scenario list.

The scenario also uses several utility scripts that ship with EmptyEpsilon, such as `comms_scenario_utility.lua` and `place_station_scenario_utility.lua`. They're already in the game's `scripts` folder, so there's nothing extra to copy.

---

## Scenario settings

Choose these on the server screen before starting.

| Setting | Options | What it does |
|---|---|---|
| **Enemies** | Easy / **Normal** / Hard / Brutal | Size of hostile fleets, scaled to your carrier and its upgrades. Fighters and hired wingmen never make enemy fleets bigger: they're optional extra help. Also how readily beaten enemies surrender. |
| **Diplomacy** | Lenient / **Normal** / Harsh | How much standing you lose or gain, how often persuasion, bluffs and bribes work, and how fast grudges fade. |
| **Timers** | Relaxed / **Normal** / Tight | Contract deadlines, how long enemies wait during a parley, and how often raids happen. |
| **Campaign** | **Continue** / Last Checkpoint / Slot 1-3 / New | Which save to load. New starts fresh but keeps your save slots until you overwrite them. |
| **Story** | **On** / Off | Off gives a pure sandbox with no story chapters. |
| **Hangar** | **Empty** / One Fighter | Start a new campaign with an empty hangar or with one MP52 Hornet. |
| **Voices** | **On** / Off | Spoken radio comms. They play on the server computer only (see *Voices*). |
| **Battle hails** | **By Difficulty** / Often / Off | Whether enemies call a ceasefire mid-battle to make a deal (see *Mid-battle ceasefires*). By Difficulty means always on Easy, often on Normal, and rarely on Hard and Brutal. |

The economy (prices and payouts) is the same at every difficulty.

---

## Your ships

### The Sundowner (carrier)

A Benedict-class jump carrier with a 12-unit cargo hold and an internal hangar for two fighters. It gets its own weapons progression, so **fighters are optional**. Even without them, the carrier can hold its own:

- **Start:** 3 turreted beams (front, rear, forward turret), 2 forward tubes (homing/HVLI) and a rear mine tube
- **Fully upgraded:** 6 turreted beams with overlapping arcs, broadside tubes, EMPs and nukes

Hull, shields, impulse, jump drive and sensors all upgrade too. See *Upgrades* below.

**The carrier can't be destroyed.** If its hull hits zero it's crippled and towed to the nearest friendly station. You then choose to **pay a repair bill** (a quarter of your credits) or **restore your last checkpoint**.

### Fighters

| Fighter | Price | Role |
|---|---|---|
| MP52 Hornet | 260 | Fast interceptor |
| ZX-Lindworm | 330 | Missile bomber |
| Striker | 420 | Heavy fighter with its own jump drive |

- **Getting one:** buy at a shipyard while the carrier is docked, earn one, or **salvage** a derelict fighter hull. Salvaged hulls turn up during rescue jobs and as random sightings out in the wild. Bring the carrier within 2.5U and hail the wreck.
- **Shipyards:**
  - Last Chance sells all three types to anyone.
  - Fort Corrigan sells Hornets to friends of the Marshals.
  - Halvorsen Prime sells Strikers to friends of the Combine.
  - Snake Eyes sells Lindworms, no questions asked.
- **Flying one:** fighters are separate player ships, usually flown from the **Single Pilot** console. A fighter can also have its own engineer, gunner and so on.
- **Boarding:** press **Esc** to leave your station, then pick the fighter (for example "Sundowner Mustang") and a station on EmptyEpsilon's ship selection screen. This moves only you, never anyone else on the carrier.
- **Upgrading one:** see *Fighter workshop* below.
- **Launch and recall:**
  - Undock from the fighter's own screen, or use **"Launch \<fighter\>"** on the carrier's Relay, Operations or Comms screen.
  - To come home, request docking with the Sundowner. Docked fighters sit inside the hangar, where they're repaired, recharged and rearmed.
- **Returning to the carrier:** the same way: **Esc**, then pick the Sundowner and a station.
- **Losing one:** at near-zero hull the fighter is lost, but the pilot **ejects** and is put back aboard the carrier. Fighters can be sold back at a shipyard for 40% of list price.
- **Optional:** every fight is balanced for the carrier alone. Fighters are extra firepower, not a requirement.

### Fighter workshop

Stations that upgrade ships also work on your fighters. Dock the carrier with the fighter in its hangar (or dock the fighter itself), hail the station and pick **Fighter workshop**.

- **Upgrades:** beams, missiles, shields, hull, engines, jump/warp drive and sensors, paid in credits. Each station offers the same systems it offers the carrier, and the screen names the stations that can take the other systems further. Prices rise with the level and follow your standing.
- **Weapon refits:** turn a missile tube, or a side or rear beam, to face forward, left, right or rear, for 25 credits at list price. For example, the Striker's broadside tubes can be made to fire forward. Mine tubes can't be turned.
- Upgrades and refits are saved with the campaign. They're lost if the fighter is destroyed or sold.

### Hired wingmen

No pilots for your fighters? Hire mercenaries. Dock at a station with a **Hiring hall** and pick from:

| Wingman | Kind | Wage | Hiring halls |
|---|---|---|---|
| MU52 Hornet | Fighter | 8 cr/min | Last Chance, Fort Corrigan |
| WX-Lindworm | Fighter (bomber) | 10 cr/min | Last Chance, Snake Eyes |
| Adder MK5 | Escort gunboat | 4 cr/min | Last Chance, Snake Eyes, Mesa Skyport |
| Phobos T3 | Escort frigate | 6 cr/min | Last Chance, Fort Corrigan |

- **Paid by the minute while they're out working.** The first minute is paid when you sign them. Wages scale with your standing at the hall where you hired them.
  - **Fighters** cost more per minute, but they ride in your hangar for free: you only pay while they're launched. Hired fighters don't take a hangar slot.
  - **Escort ships** can't dock with you, so they're on the clock whenever the carrier isn't docked at a station.
- **Up to three wingmen** at a time. They fly under your colours, guard the carrier, and follow your jumps if they're within 8U.
- **Controls:** the carrier's Relay, Operations, Comms, Strategic Map and Single Pilot screens get a **Launch / Recall \<name\>** button for each hired fighter and a **Dismiss \<name\>** button for every wingman, plus a line showing how many you have and what they cost per minute. You can also hail a wingman for their status, to recall a fighter, or to end their contract.
- **Saying goodbye:** when you dismiss a wingman, or your credits can't cover their wages, they sign off ("Well, here's where I leave you. Nice doing business!"). An escort ship breaks away and jumps out. A fighter's mercenary tender jumps in, the fighter docks with it, and the tender jumps away.
- **Losses:** a wingman who's destroyed is gone, and so is their contract. No refunds, and no wages owed.
- Wingmen are saved with the campaign (fighters in the hangar stay in the hangar).

### Console buttons

On **Relay, Operations, Single Pilot, Comms and the Strategic Map** (the standalone Comms and Strategic Map stations get the same credits line, buttons and pop-ups as Relay):

- **Contracts:** active jobs, the current story objective, time left, and any optional calls (raids)
- **Standings:** credits, standing with every faction, hangar status, the bounty on your heads, and Most Wanted progress
- **Captain's log...:** save to slot 1-3, see what's in each slot, or restore the last checkpoint (with a confirmation step)
- **Inventory:** what's in your cargo hold

---

## Kessick's Reach

The system orbits the star **Corrigan**. The planets are Mesa (homestead world), Bedrock (Combine mining world, with its moon Shard) and the gas giant Tumbleweed. The **Tinderbelt** asteroid belt rings the inner system, and there are hideouts and nebulae out in the wild.

| Station | Faction | Notes |
|---|---|---|
| **Last Chance** | Free Traders | Freeport and starting point. Fighter shipyard, broad early upgrades. |
| **Fort Corrigan** | Reach Marshals | Marshal HQ. Bounties and patrols. Shield, hull and sensor upgrades. |
| **Deadlight Post** | Reach Marshals | Outpost on the southern lanes. |
| **Mesa Skyport** | Homesteaders | The homestead colony's skyport. Story hub. |
| **Prairie Dome** | Homesteaders | Farm habitat and clinic. |
| **Coppervein Rock** | Homesteaders | Family mining claim in the belt. |
| **Bitterfrost Depot** | Homesteaders | Water-ice refinery. |
| **Halvorsen Prime** | Halvorsen Combine | Corporate HQ. Top-tier beam, missile, impulse and jump upgrades. Striker shipyard. |
| **Assay Office** | Halvorsen Combine | Claim records. Important in the story. |
| **Drill Yard Seven** | Halvorsen Combine | Mining depot. |
| **Gasworks** | Free Traders | Fuel refinery at Tumbleweed. Has shady jobs. |
| **Whistle Relay** | Free Traders | Remote waystation. Has shady jobs. |
| **Snake Eyes** | Dust Devils | Smugglers' den in a nebula. Black market. |
| **Jackal's Roost** | Red Jack Gang | Pirate stronghold. Hostile at the start. |

Stations can't be destroyed, but they can be raided.

**Station defences.** Some stations are guarded by **defence platforms**: stationary, beam-armed and flying the station's colours. They fight raiders, and at a hostile station they fight you.

| Station | Platforms at the start |
|---|---|
| Fort Corrigan, Halvorsen Prime | 2 |
| Last Chance, Deadlight Post, Snake Eyes, Jackal's Roost | 1 |
| Everyone else | none |

- **Funding more:** Homestead, Free Trader and Marshal stations let you pay for more from the faction office, under **Station defences**, if your standing is at least Neutral. A station holds up to three platforms. They cost 200, 350 and 550 credits, and each one earns +6 standing with that faction. A defended colony shrugs off Red Jack raids far better.
- **Losses:** destroyed platforms are rebuilt after ten minutes.
- **Saving:** the platforms you've paid for are saved with the campaign.

---

## Factions and standing

| Faction | Who they are | Starting standing |
|---|---|---|
| Reach Marshals | The law, stretched thin | Neutral (+10) |
| Halvorsen Combine | The mining corporation | Neutral (0) |
| Homesteaders | Settler families | Neutral, leaning friendly (+20) |
| Free Traders | Independent haulers and freeports | Neutral (+10) |
| Dust Devils | Smugglers and fixers | Neutral (-10) |
| Red Jack Gang | The big pirate clan | **Hostile** (-55) |
| *Outlaws* | Unaffiliated bandits | Always hostile |

Standing runs from -100 to +100, in tiers:

| Tier | Standing | Effect |
|---|---|---|
| **Allied** | 60 and up | Friendly. Best prices. |
| **Friendly** | 25 to 59 | Friendly. Better prices. Opens shipyards. |
| **Neutral** | -15 to 24 | Normal service. |
| **Unfriendly** | -50 to -16 | Neutral, but poor prices and no jobs. |
| **Hostile** | below -50 | Their ships attack you and their stations won't let you dock. |

Hostile Marshals send posses after you.

**What changes standing:**

- Completing or failing jobs
- Destroying ships, or just shooting at non-hostile ones
- Paying tolls, smuggling, taking bribes
- Showing mercy or executing a surrendered crew

Changes ripple. Helping the Marshals annoys the Dust Devils, and cozying up to the Red Jacks makes the homesteaders and the law trust you less.

**Mending fences:**

- Faction offices take donations for +10 standing.
- Hostile stations accept reparations, which bring you back up to Unfriendly so you can dock again.
- A smooth talker can sometimes skip the payment.
- Snake Eyes sells a "clean transponder record" if the Marshals want your head.
- Grudges fade slowly over time (faster on Lenient).

---

## Diplomacy: talk first, shoot second

Most hostile encounters give you a choice. Answer the hail on **Relay** (or **Single Pilot**).

### Pirates and bandits

Raiders usually stop short and hail with a demand before attacking. You have a limited time to answer (shown in the message). Options:

- **Pay the toll.**
- **Haggle** (once). Might halve the price; might raise it.
- **Threaten them.** Odds depend on your strength versus theirs; launched fighters help.
- **Bluff** that the Marshals are coming. Much better odds if a Marshal patrol or station really is nearby.
- **Offer cargo** instead of credits.
- **Call in friendship** with the Red Jacks if your standing with them is high enough.
- **Refuse**, and the fight starts.

A deal holds. Raiders you pay, bluff, threaten or befriend fly off under a neutral flag, so your weapons stop auto-firing at them and theirs at you. Shots and missiles already in flight are forgiven for a few seconds. Open fire on them after that, though, and they'll call it a double-cross and turn on you.

Even mid-fight you can hail them:

- **Demand surrender.** Works better the more damaged they are.
- **Pay them to break off.**
- **Threaten them again.**

### Mid-battle ceasefires

Sometimes the other side calls a halt in the middle of a fight:

- **When they're winning** (your carrier's hull is below 60%), they offer to break off for a price. You can pay, offer cargo, demand their surrender instead, or refuse. Bounty hunters also offer to let you turn yourselves in.
- **When they're losing** (they've lost about half their strength), they offer to **pay you** to let them limp home. You can take the money, push for a full surrender, or refuse. A beaten bounty target offers to come quietly, or bribes you to forget them.

While the ceasefire holds, both sides' weapons go quiet: their ships fly a neutral flag, so your beams stop auto-firing. Shots already in flight in the first 4 seconds are forgiven. After that, opening fire ends the ceasefire. So does ignoring the hail for about 30 seconds, but talking to them keeps it going. How often it happens follows the **Battle hails** setting. Story fights never pause.

### Surrender and prisoners

Beaten crews may give up on their own, or when you demand it. A surrendered ship stops and waits. Hail it to:

- **Take prisoners:** bring the carrier within 2.5U. You get a bounty worth more than a kill, plus Marshal standing.
- **Escort them in for trial** (wanted targets only: bounty contracts and the Most Wanted). The prisoner falls in behind the carrier. Fly them to the station that posted the warrant, and they're handed over automatically on arrival:
  - **Pay:** 1.75 times the bounty, instead of 1.5 times for the brig, plus extra Marshal standing.
  - **Stay close:** the prisoner stays in formation as long as the carrier stays within 9U. Stray further, or jump away, and you get a warning. After 45 seconds out of range, they **bolt** for a hideout.
  - **No deadline:** once a wanted target surrenders, the contract's timer stops for good. Take as long as you like getting them home.
  - **If they run:** knock a runaway's hull below 60% and they yield again. If they reach the hideout, they escape and the warrant fails.
  - **Changing your mind:** you can hail the prisoner to check on them, or lock them in the brig after all.
- **Let them go:** their faction remembers the mercy.

Destroying a ship that has surrendered is a serious crime.

### Marshal inspections and customs

Marshal patrols fly fixed routes. If you carry **contraband** near one, they hail you for an inspection (rarely, they inspect clean ships too). Options:

- **Comply.**
- **Offer a "donation."**
- **Claim official business.** Works automatically if you hold a Marshal contract.
- **Run.** The patrol turns hostile and chases you for a few minutes, and you lose standing.

Docking at a Marshal station with contraband risks a **customs search**. The black market's **hidden compartment** (150 credits at Snake Eyes) makes inspections and searches much less likely to find anything.

### Neutral ships

- Shoot a Marshal and the patrol turns on you.
- Shoot a Combine ship and Combine Security returns fire.
- Anyone else flees and reports you.

### Bounty hunters

When there's a price on your heads (see *Bounty hunting* below), hunters hail before they open fire. You can **pay them off** (they still won't cancel the bounty), haggle, threaten, bluff or fight.

You can also **come quietly** and turn yourselves in, before or during the fight. It saves time and hull:

- **If you can cover the whole bounty,** pay it in full and every bounty on you is cleared.
- **If you can't,** it depends on the warrant:
  - **Dead or alive** (always for a Marshal warrant): they confiscate every credit you have, plus any contraband, and call it square. The bounty is cleared.
  - **Dead only** (often for a gang contract): they won't take you alive. That leaves paying them off or fighting.

---

## Contracts

Every station has a **Job board** (hail it or dock). Boards refresh every few minutes, and the jobs on offer depend on the station's faction. You can hold three contracts at once, and abandon one from the station menu ("Your active contracts"). Deadlines scale with the Timers setting.

| Job | Offered by | What you do |
|---|---|---|
| **Delivery** | Most lawful stations | Dock to load crates and deliver them before the deadline. Pirates sometimes ambush you en route. |
| **Smuggling** | Dust Devils, shady freeports | Carry contraband past Marshal patrols and customs. Big pay. Getting caught means a fine, confiscation and lost standing. |
| **Escort** | Freeports, homesteads, Combine | A freighter waits until you're within 5U, then heads out. One or two ambushes on the way. Hail it to hold position or resume. It flies at about 90% of your carrier's top impulse speed. Freighters have no jump drive of their own, but if you jump while it's within 8U of the carrier, your jump field carries it along. Jumping skips the flight, not the ambushes, which still come (at least a minute apart). |
| **Drill-rig protection** | Homesteads, Combine | A mining rig flies to a rock in the belt (keeping pace with your carrier and following your jumps on the way, if it's within 8U) and drills for about 4 minutes. **The drill stops whenever raiders get within 3.5U.** Waves of claim jumpers arrive and hail first, so you can negotiate with each wave. You get a share of the ore. |
| **Bounty** | Marshals, Combine | A wanted pirate with escorts is holed up at a remote spot. They'll offer you a bribe. Kill them for the bounty, or capture them alive for half again as much. Escort a live prisoner back to the station that posted the warrant for 1.75 times the bounty. |
| **Rescue** | Freeports, homesteads, Marshals | Reach a stranded hauler, hold within 1.5U for 25 seconds while survivors shuttle across, then bring them home. Sometimes it's a trap. Sometimes there's a salvageable fighter drifting nearby. |
| **Patrol** | Marshals | Fly past three remote waypoints and deal with whatever's there. |
| **Raid** | Dust Devils, Red Jacks | Rob a Combine ore hauler: knock its shields down, then hail it to make it dump its ore. Its escorts will fight. The Combine and the Marshals won't like it. |

Accepting a job adds a waypoint on the carrier's map.

---

## Bounty hunting

### The Most Wanted ladder

Every Marshal station (Fort Corrigan, Deadlight Post) has a **Most Wanted board**. It lists six named outlaws, from small-time to legendary. The Marshals issue one warrant at a time, and taking down a target puts the next one up.

| # | Target | Bounty (dead / alive) | What makes them different |
|---|---|---|---|
| 6 | **Rattler Vance** | 220 / 330 | Bolts for another hideout once he's hurt. Chase him. |
| 5 | **The Widow Marrow** | 320 / 480 | Her lair is ringed with mines. |
| 4 | **The Kettle Brothers** | 420 / 630 | Two flagships, Abel and Cain. You need both. |
| 3 | **Parson Ezekiel Thorne** | 520 / 780 | Can be talked into surrendering with the right scripture. |
| 2 | **"Duchess" Ilsa Kade** | 680 / 1020 | Accepts a one-on-one duel: her escorts withdraw. |
| 1 | **The Ghost of Gallows Drift** | 1000 / 1500 | Hides in a nebula behind a warp jammer, and reinforcements pour out mid-fight. His bounty includes a **Striker** for your hangar. |

- **Their hideouts:** each one is somewhere out in the wild, with escorts. The Ghost always holes up at Gallows Drift.
- **Diplomacy:** they hail when you arrive. They'll offer a bribe to let them go (taking it fails the warrant, and the Marshals may find out). You can also demand their surrender, threaten, bluff, or fight, plus the Parson's and the Duchess's special options.
- **Alive pays more:** damage them, or **intimidate** them into surrendering (the odds improve with your strength and launched fighters). Then bring the carrier within 2.5U and hail them to take them aboard, or escort them to the Marshal station that issued the warrant, for a little more (see *Surrender and prisoners*). A battered target may also call a ceasefire and offer to come quietly.
- **If they escape:** the warrant can be taken again from any Marshal station.
- **Revenge:** taking down a Most Wanted may get a gang bounty posted on you by their friends.
- **Progress saves.** Once the board is clear, your crew is a legend.

### A price on your heads

Crimes have a chance of getting a bounty posted on your crew by witnesses (a **law bounty**):

- Killing a Marshal, or murdering a neutral ship
- Executing a crew that surrendered
- Getting caught with contraband
- Running from an inspection
- Robbing a Combine hauler

Hurting the gangs can get you a **gang bounty**. Every so many Red Jack or Outlaw kills, they may decide you need dealing with. So can taking down a Most Wanted.

While a bounty of 40 credits or more stands, small crews of **licensed bounty hunters** sometimes intercept you out in the wild. They're smaller than proper fleets, but the bigger the bounty, the more often they come. They hail first (see *Diplomacy*).

**Clearing a bounty:**

- **Law bounty:** settle your warrant at Fort Corrigan, for the bounty plus 10%. This also earns a little Marshal standing.
- **Gang bounty:** dock at Snake Eyes and pay the broker to bury the contract, for 80% of the bounty.
- **Either:** turn yourselves in to the hunters who come for you (see *Bounty hunters* under *Diplomacy*).
- **Either:** bounties fade slowly on their own (faster on Lenient).

The current bounty shows under **Standings**.

---

## The living Reach (automation)

All of this runs by itself; no GM needed:

- **Marshal patrols:** three squads fly routes between stations. They fight pirates and inspect suspicious ships, and they respawn a few minutes after being destroyed.
- **Trade traffic:** freighters haul between stations. Hail one to see its cargo and prices. Within 5U you can buy goods from it (one unit at a time, if you have hold space) or sell it your ordinary goods. Contraband and contract cargo stay aboard. Prices follow your standing with the freighter's faction, and a freighter always pays less for a good than it charges.
- **Red Jack raids:** every 7-10 minutes (scaled by Timers), raiders hit a homestead or free station. The Marshals broadcast an **optional call** with the station, the sector and the reward. It stays listed under the **Contracts** button until the raid is over. The raiders take a few minutes to get there, then attack the station for up to five minutes before pulling out.
  - **Go and break the raid** (destroy them, make them surrender, or talk or pay them off) for 100 credits or more from the station (bigger raids pay more), standing with its faction and a little with the Marshals. Each raider you destroy also pays the usual bounty. If you fight them but they still get away, you're paid half.
  - **Stay away,** and it costs you nothing. The station's own defences may drive them off. If not, the Red Jacks loot half of the station's stock before they leave.
  - **Either way it makes the news:** *Local news and rumours* at any station opens with "Word around the Reach", the latest few events (raids, and who defended them; Most Wanted posters you've claimed). News fades after about 45 minutes of play and is saved with the campaign.
- **Highway tolls:** far from stations (18U or more), bandits or Red Jacks may intercept you. Red Jacks mostly work the east and south.
- **Wanted posses:** if the Marshals consider you Hostile, armed posses come looking for you.
- **Bounty hunters:** if there's a price on your heads, freelancers come to collect.
- **Salvage sightings:** now and then a derelict fighter hull turns up somewhere in the wild, and other people may be after it too.

---

## Voices

The Reach talks back. 866 pre-recorded lines, starting with a welcome from Last Chance traffic control, play over a crackly radio filter. What you hear is always word for word what's on screen.

Each faction has its own accent, so you can often tell who's calling before you read the name:

| Faction | Accent | Who |
|---|---|---|
| Reach Marshals | American | Marshal patrols, Marshal stations |
| Homesteaders | Scottish | Homestead station dispatch |
| Halvorsen Combine | Southern English | Combine dispatch and executives |
| Free Traders | Irish | Last Chance traffic control, freeport dispatch, independent traders |
| Dust Devils | South African | Snake Eyes and the Devils' fixers |
| Red Jack Gang | Northern English | Jackal's Roost, and every Red Jack pirate crew (they have their own copy of every pirate line) |
| Outlaws | American | Bandits and claim jumpers |
| Bounty hunters | Australian | Licensed hunter crews |

Story characters keep their own voices: Mallory is northern English like his gang, Halvorsen is British, and Calloway, Okafor, Kane and Reyes are American.


- **Story characters:** Governor Calloway, Marshal Okafor, Deputy Kane, Red Jack Mallory, Director Halvorsen, Tom Reyes and Sable Voss voice nearly all of their dialogue: chapter offers and your answer, confrontations, failed and successful persuasion, Mallory's taunts, Kane's denials, Okafor's verdict on Kane, the Paymaster courier, the Assay Office clerk, every ally's answer in *Rally the Reach* (Okafor, Lucky Abara and Sable each in their own voice), and the ending. In *Trouble on the Mesa Run* the freighters Hope and Patience call out the departure, the ambush and the jump home, and the Red Jack leader makes his own demand.
- **Most Wanted targets:** each greets you in their own voice, and some have extra lines (the Parson's surrender, the Duchess accepting a duel, the Ghost calling reinforcements).
- **Stations:** each faction has its own dispatcher voice. Stations greet you when you hail them, and react when you check the job board, take a contract, buy a fighter, make a donation or pay reparations. Their clerks also answer in that faction's voice when you're broke, sweet-talk a hostile station (win or lose), find the job board closed or empty, abandon a contract, visit the faction office, sell a fighter or trade goods. They also confirm a missile restock, pay you when a contract is done, scold you when one fails, and tell you when your standing with their faction moves up or down a tier. Defence platforms warn you off in their station's voice. Customs, the warrant office, the Snake Eyes broker and the black market have lines too.
- **Pirates and bandits:** about a dozen different toll demands, plus spoken reactions to every choice: paying, haggling (won or lost), threats and bluffs (working or not), offering cargo, refusing, fighting, surrendering, being boarded, fleeing, pulling out, laughing off your hail, and coming up short on a payoff. Interrogated Red Jacks confess (or don't) who's paying them.
- **Ceasefires and prisoners:** mid-battle ceasefire offers (gloating or begging), broken ceasefires, prisoners agreeing to follow you, griping on the way, bolting, and the Marshals receiving them. Hunters tell you whether the warrant is dead or alive.
- **Bounty hunters and Marshals:** hunters have their own pitch, pay-off and backing-down lines, and answer when you offer to turn yourselves in. Marshals have inspections (clean, caught, bribed, "official business"), pursuits (and giving up on one), patrol chatter, raid bulletins and wanted posses. When a bounty is posted on your crew, you hear it announced: by Marshal dispatch for a warrant, or by the Red Jacks for a gang contract.
- **Everyone else:** traders, homesteaders, Combine and Dust Devil ships answer hails, and freighters react when you buy from them, sell to them, find them sold out or can't pay (independent, homestead and Combine haulers each sound different). Civilian ships you open fire on cry for help. Escorted freighters report status, hold, move out and celebrate arriving. Drill rigs call out waves, pauses and success. Stranded haulers plead and thank you, Combine haulers refuse or give in, and your deck crew talks you through wrecks, salvage and towing. They also report a fighter lost (pilot recovered) and a failed story chapter.
- **Hired wingmen:** two mercenary voices sign on, launch, report in, head home, say goodbye (or quit when the money runs out), and their tender calls the pickup. Your crew reports a wingman lost.
- **Rumours:** the barkeep reads every rumour and story tip aloud from *Local news and rumours* (there are now 15 general rumours plus one per story chapter).

Most groups have several variants that rotate, so the same situation rarely sounds the same twice. Pirates demanding a cut of a drill rig and pirates jumping a freighter use different lines. Parley timeouts, double-crosses and ignored ceasefires each have their own.

Every line is performed with an emotion that fits the moment. Pirates who are about to open fire sound angry, and the ones refusing to surrender shout into overloaded mics. Bandits who are running or giving up sound panicked and shaky. Toll demands and bounty targets are low and menacing. Combine staff are flat and cold, the Dust Devils are sly and hushed, Marshals bark orders at an inspection but sound friendly once you're clean. Rescued crews tremble with gratitude, and the Ghost is a slow, close whisper.

How it behaves:

- **Words on screen match the voice.** Whatever a character says is shown in quotes, exactly as spoken, even when one of several variants was picked at random. Everything else (prices, distances, sectors, hull and instructions) follows in plain text or brackets, because spoken lines never include numbers. Popups and log entries that speak (contract paid, standing changes, ambushes, surrenders, bulletins) work the same way. With **Voices** off, the text still rotates through the same variants.
- **One voice at a time.** Story lines take priority over chatter, and chatter is throttled so it never piles up. Answering a comms choice drops any chatter still waiting, so you hear the reply to what's on screen. Reopening the same pirate's comms shows and keeps the same words, without repeating the line. A throttled line still shows its text; it just isn't spoken.
- **Server only.** EmptyEpsilon plays scenario audio only on the computer running the server. Run the server on the main-screen PC (the one with the speakers) so the whole crew hears it. Turn the **Voices** setting off for a text-only game.

### Changing or adding lines

The voices are generated offline with [Piper](https://github.com/OHF-Voice/piper1-gpl), a free text-to-speech engine. The scenario only needs the finished `.ogg` files, so players and hosts never need Piper.

To change what someone says, recast a character, or add lines:

1. **Install once:**
   ```
   python -m pip install piper-tts numpy scipy soundfile praat-parselmouth
   python -m piper.download_voices --download-dir voice/models en_US-lessac-high en_GB-vctk-medium en_US-hfc_female-medium en_US-ryan-medium en_GB-northern_english_male-medium en_GB-alan-medium en_US-joe-medium en_US-libritts_r-medium en_GB-cori-medium en_US-kristin-medium
   ```
2. **Edit `voice/lines.json`.**
   - The `voices` section maps each character to a voice model. You can also give a `speaker` number (for the multi-speaker `libritts_r` and `vctk` models; `vctk` speakers have British, Irish, Scottish, American, Australian and South African accents), a `length_scale` (higher is slower), and a `pitch` in semitones.
   - The `emotions` section holds performance presets: `angry`, `furious`, `menace`, `threat`, `fear`, `pleading`, `nervous`, `urgent`, `command`, `smug`, `sly`, `taunt`, `cold`, `formal`, `calm`, `bored`, `weary`, `grim`, `grudging`, `warm`, `friendly`, `grateful`, `excited`, `joy`, `proud`, `gossip`, `eerie` and `neutral`. Piper has no emotion control, so each preset builds the emotion from the cues speech research links to it. Sad lines (`weary`) are slower, lower and flatter, sentences sink at the end, the voice is softer, darker and a little breathy, and there are longer pauses between sentences. Angry lines are faster, higher and swing widely, with a brighter, harsher tone. Fear adds an irregular, trembling pitch. The keys are: `speed`; `pitch` (mean shift, in semitones); `range` (pitch swing: below 1 is flatter, above 1 is livelier); `fall` (semitones each sentence drops at its end; negative rises); `declination` (drift down across a sentence); `jitter` and `vibrato` (shaky or trembling pitch); `breath`; `tilt` (negative is darker and softer, positive is brighter and tenser); `pause` (seconds between sentences); `peak` (loudness); `drive` (mic overdrive for shouting); `tremolo` (volume wobble); `lowboost` (close-mic); `noise` and `noise_w` (Piper's expressiveness and rhythm variation); and `exclaim` and `drawl` (turn full stops into `!` or `...`). Pitch changes go through Praat (`praat-parselmouth`), which keeps the voice's timbre and tempo. A character's own `pitch` in `voices` still resamples, which makes the whole voice deeper or higher. Tweak a preset to change every line that uses it.
   - The `lines` section holds the script, and it is also the on-screen text: the game shows each line's `text` exactly. Lines with a `group` are rotating chatter. Give each line an `emotion` from the presets. To add a variant, add a line with the same `group`, a new `id` (such as `pirate_toll_13`) and an emotion. No code change is needed; it joins the rotation automatically.
3. **Run `python voice/generate_voices.py`.** It regenerates only lines whose text, voice or emotion changed, then rewrites `frontier_voice_clips.lua` (durations, groups and the spoken text). Add `--force` to rebuild everything, or `--dry` to hear voices without the radio filter.
4. **Hook it up:** a new line needs a call where it should appear. `FR.sayQ("id or group", "fallback words")` speaks the line and returns its words in quotes for the comms message or popup (`FR.say` returns them without quotes). The fallback is only shown if the clip table is missing. Options: `key` (re-hails show the same words and don't repeat them), `faction` (prefer `<group>_<faction>`; in comms it defaults to the faction of whoever you're talking to, so `FR.sayQ("st_broke")` at a Marshal station plays `st_broke_marshals`), `ambient = true` for popups and log lines nobody asked for (throttled, never cuts other lines), `quiet` and `once`. Adding a variant to an existing group, or changing existing lines, needs no code changes.
5. **Run `deploy.ps1`.**

Space:

- **The voice pack** is about 22 MB.
- **The downloaded voice models** in `voice/models/` take about 680 MB. They're only needed for regenerating, so you can delete them and download them again later.

---

## Credits and upgrades

**Credits** are your faction's reputation points, shared by the carrier and all fighters. A new campaign starts with 250. Spend them on:

- Fighters
- Upgrades
- Repairs and restocking. Any station that will talk to you refills your missiles to your full magazine size. Stations you aren't allied with charge more.
- Bribes, tolls and donations
- Goods: stations buy and sell them, and some barter

**Upgrades** are under **Enhance ship** at docked stations. Each station offers different systems up to different levels:

| Where | What |
|---|---|
| Last Chance | A bit of everything (two levels above stock) |
| Fort Corrigan | Shields, hull and sensors to max |
| Halvorsen Prime | Beams, missiles, impulse and jump to max |
| Snake Eyes | Beams and missiles to max |
| Jackal's Roost | Beams and missiles, three levels up |
| Smaller stations | One or two systems, a level or two above stock |

**Sensors and short-range radar.** Helm, Weapons, Tactical and Single Pilot only see out to the short-range radar; Science and Relay see the long range. Every ship starts at **6.5U** short range (enemy missiles reach about 5.4U), and every sensor upgrade adds **0.5U** more, on top of whatever long-range boost the level gives. A carrier with fully upgraded sensors sees 10U on the pilot screens.

Fighters upgrade the same way. Stations can also repair damaged system maximums while you're docked.

---

## The story: *The Starheart Claim*

Chapters are offered one at a time. A character hails the carrier, and the offer stays open at their station if you're busy. Each chapter saves a checkpoint when it starts. Every chapter has a diplomatic route, and your choices change later chapters and the ending.

<details>
<summary>Chapter list (light spoilers)</summary>

1. **Trouble on the Mesa Run:** escort two homestead supply freighters from Last Chance to Mesa Skyport. They keep pace with your carrier, follow your jumps, and once you've dealt with the Red Jack ambush they jump the rest of the way home. Fully scan the raiders, or ask them who's paying.
2. **Claim Jumpers:** protect Old Tom Reyes's drill rig at Coppervein Rock through several waves.
3. **The Ledger:** get the Combine's payment ledger: bribe a clerk, pose as auditors, or intercept the Paymaster courier. Then decide who gets it: the Marshals (**law** path), the Dust Devils (**outlaw** path), or Halvorsen himself (**mercenary** path).
4. **Tin Star:** a crooked deputy comes for you. Turn his own squad against him, fight, or surrender. Then catch him before he reaches Jackal's Roost.
5. **Sanctuary:** the Red Jacks seize Prairie Dome. Pay the ransom, trade a prisoner, threaten them, assault the blockade, or convince Mallory he's being played.
6. **Rally the Reach:** recruit allies against the coming assault before time runs out. Who answers depends on your standing and earlier choices.
7. **Showdown at Mesa Skyport:** the final battle. Win it with guns, with evidence, or by forcing a surrender.

</details>

If a chapter fails, it's offered again after a few minutes, or you can restore its checkpoint. After the finale the sandbox carries on.

---

## Saving

Saves live in EmptyEpsilon's script storage file on the host computer.

| Save | When |
|---|---|
| **Auto** | Every 2 minutes, plus after every contract, story chapter, fighter purchase or loss |
| **Checkpoint** | When a story chapter starts, and when you dock at a friendly station (at most every 5 minutes) |
| **Slots 1-3** | Whenever you press *Captain's log... > Save to slot N* |

**What's saved:**

- Credits and faction standings
- Carrier and fighter upgrades
- Fighters in the hangar
- Cargo and perks (such as the hidden compartment)
- Bounties on your crew and Most Wanted progress
- Story progress, path and allies
- Your home station (where you restart)
- Waypoints your crew placed on the map (Relay). Waypoints added for a job or story chapter aren't saved, because those missions don't carry over.

**What's not saved:** active contracts and whatever ships were flying at that moment. The Reach repopulates when you load.

**Made a blunder?** Use *Captain's log... > Restore checkpoint...*, then **CONFIRM restore**. It rewinds credits, standing, upgrades, fighters, cargo, waypoints and story to the checkpoint, cancels active contracts, clears nearby enemies, and puts you back at the checkpoint's station. No restart needed.

**Loading:** pick the save in the **Campaign** setting when you start the scenario.

---

## Tips

- Answer hails. Most pirate fights can be avoided, or at least made cheaper.
- Damaged enemies surrender more often. Prisoners pay better than wreckage.
- On drill-rig jobs, keep raiders away from the rig. Every second they're within 3.5U, the drill stands still.
- Smuggling pays very well. The hidden compartment pays for itself.
- Last Chance is the place to start upgrading the carrier's weapons, and to buy your first fighter when you can afford it.
- A Striker can jump on its own, which makes it a good scout.
- Keep an eye on the bounty under Standings. A few hundred credits on your heads means regular company.
- Rattler Vance is a good first Most Wanted target. Bring something fast, because he runs.

---

## Optional GM buttons

You don't need a GM. If someone opens the GM screen anyway, there are test buttons:

- **+500 credits**
- **Save now**
- **Story: next chapter**
- **Spawn pirates**
- **Raid a colony**
- **Spawn salvage**
- **Show standings**

---

## Tuning

All difficulty numbers live at the top of `frontier_core.lua` (`ENEMY_PRESETS`, `DIPLOMACY_PRESETS`, `TIMER_PRESETS`). Other numbers to look at:

| File | What's there |
|---|---|
| `frontier_fleets.lua` | Ship rosters and strength scores per faction |
| `frontier_contracts.lua` | Contract payouts |
| `frontier_hangar.lua` | Fighter prices, the carrier's weapon progression, short-range radar (`SHORT_RADAR_BASE`, `SHORT_RADAR_PER_LEVEL`) |
| `frontier_world.lua` | Station upgrade caps and shipyards |
| `frontier_tactics.lua` | Starting defences, platform prices, ceasefire timings, prisoner leash and payout |
| `frontier_mercs.lua` | Wingman types, wages, hiring halls, how many you can hire |

## Files

The game files live in `install/scripts/` (Lua) and `install/resources/audio/scenario/frontier/` (voice clips). The tools that build them stay outside `install`.

| File | Contents |
|---|---|
| `scenario_70_frontier_reach.lua` | Scenario header and settings, `init()`, `update()` |
| `frontier_core.lua` | Settings, scheduler, messaging, JSON, storage helpers |
| `frontier_factions.lua` | Factions, standing, tiers, kill and assault consequences |
| `frontier_world.lua` | Star system layout, stations, upgrade caps |
| `frontier_fleets.lua` | Fleet spawning, encounter groups, patrols, inspections, raids, traffic |
| `frontier_hangar.lua` | Carrier, fighters, upgrade levels, console buttons |
| `frontier_workshop.lua` | Fighter upgrades and weapon refits |
| `frontier_contracts.lua` | Job boards and the eight contract types |
| `frontier_save.lua` | Saves, checkpoints, restore, carrier towing |
| `frontier_comms.lua` | Station and ship conversations |
| `frontier_story.lua` | The seven story chapters |
| `frontier_wanted.lua` | Most Wanted ladder, bounties on the crew, bounty hunters |
| `frontier_tactics.lua` | Station defences, mid-battle ceasefires, prisoner escorts, turning yourselves in |
| `frontier_mercs.lua` | Hired wingmen: hiring halls, wages, launch and recall, dismissal and pickup |
| `frontier_voice.lua` | Voice playback queue and chatter throttling |
| `frontier_voice_clips.lua` | Generated table of clip durations and chatter groups (don't edit by hand) |
| `voice/lines.json` | The voice script and casting |
| `voice/generate_voices.py` | Builds the voice clips with Piper and the radio filter |
| `deploy.ps1` | Builds the zip and copies `install` into an EmptyEpsilon folder |
| `install/resources/audio/scenario/frontier/` | The generated `.ogg` clips (the voice pack) |
| `frontier_debug.lua` | Debug command channel for testing (see below) |

## Making a release

Push a tag, and GitHub builds the zip from `install` and publishes a release with it (see `.github/workflows/release.yml`):

```
git tag v1.0.0
git push origin v1.0.0
```

## Testing without a crew

`frontier_debug.lua` lets a script drive a running game. Start EmptyEpsilon with its HTTP API turned on (`httpserver=8080`; to run it headless from a Steam install, `steam_appid.txt` containing `1907040` must be in the game folder). Then write a command to the ScriptStorage key `frontier_debug_cmd`, for example by POSTing this to `http://127.0.0.1:8080/exec.lua`:

```lua
getScriptStorage():set("frontier_debug_cmd", "pirates redjacks")
```

Within 2 seconds the scenario runs the command and writes JSON to `frontier_debug_result`. Commands:

- `status`
- `pirates [redjacks|outlaws]`, `raid`, `hunter`, `salvage`
- `ceasefire [winning|losing]`: pirates beside the carrier call a mid-battle ceasefire
- `credits <n>`, `standing <faction> <value>`
- `story`, `story_complete`
- `contract <kind> <station>`
- `wanted` (take the next Most Wanted warrant), `bounty <law|gang> <n>`, `hunters`
- `move <x> <y>`, `near <station>`, `dock <station>`
- `talk <station:key|group:n|enemy> [i,j,...]`: opens a comms screen, clicks replies by number, and returns the text and options
- `save <slot>`, `restore`

The channel does nothing unless something writes that key.

## Known limitations

- **Mock testing:** every comms menu, every contract type, all seven chapters, and save/load at every difficulty. Also ceasefires (both kinds, grace period, timeout, the Off setting), prisoner escorts (delivery, bolting, recapture, escape), turning yourselves in (paid, confiscated, dead only) and funding and rebuilding defences. Also trading with freighters (buying, selling, full hold, out of range), a full missile restock at a non-allied station, that every spoken line (about 245 per run) appears word for word on screen, hired wingmen (hiring, billing only while launched or away from port, launch, recall, dismissal and tender pickup, running out of pay, saving), raid news, the Comms-station buttons, and that fighters no longer enlarge enemy fleets.
- **Real-game testing** (headless EmptyEpsilon): world setup, factions, the carrier's loadout, buying a fighter into the hangar, pirate parley, threats, tolls, surrender and prisoners, Marshal patrols and traffic, the story offer, a full drill-rig job, auto-save, and continuing across a restart. Also the Most Wanted board, Rattler Vance's escape, bounty hunters, station defence platforms, a mid-battle ceasefire timing out, and voice playback: the engine loaded and played pirate tolls, a haggle outcome, a station greeting, a story offer, a Most Wanted greeting, the barkeep's rumours and a faction-office clerk.
- **Early playtesting.** Expect more tuning of fleet sizes, payouts and timings.
- When a fighter is lost or sold, or a checkpoint is restored, its crew is moved to the same console on the carrier.
- If an EmptyEpsilon build refuses to create new factions, the scenario falls back to renamed built-in factions. Gameplay is unchanged, but faction names in some menus may differ.
