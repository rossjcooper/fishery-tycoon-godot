class_name GameDefs
extends RefCounted
## The fixed tables and numbers behind the game rules, ported from the constants
## at the top of the web game's script. Nothing here changes during play.
## (Later these can move into Resource files so they're editable in the Inspector.)

# --- Map and time -----------------------------------------------------------
const MAP_SIZE := 28                    ## The map is MAP_SIZE x MAP_SIZE tiles.
const MAP_SEED := 20261128              ## Willow Pond is always generated from this seed.
const SWIM_COST := 250
const DAYS_PER_YEAR := 120
const DAYS_PER_SEASON := 30
const WEIGH_EVERY_DAYS := 10            ## Each fish's true weight is logged this often.
const YEAR_SCALE := 365.0 / 120.0       ## Per-day rates are scaled so a fish still gets a real year of growth per game year.
const SEASON_NAMES: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]
const WEEKDAY_NAMES: Array[String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

# --- The lake -----------------------------------------------------------------
const LAKE_ACRES := 1.5
const LAKE_GROWTH_CAP := 1.0            ## Multiplies every fish's growth potential.
const LAKE_CARRYING_LB_PER_ACRE := 600.0
const STARTING_STOCK_NAMED_LB := 22.0   ## A new lake has at most one carp this big.

# --- Carp varieties and fish names ---------------------------------------------
const CARP_VARIETIES := {
	"common": {"name": "Common", "colour": "#b08a3e"},
	"mirror": {"name": "Mirror", "colour": "#b8903f"},
	"linear": {"name": "Linear", "colour": "#a98a40"},
	"leather": {"name": "Leather", "colour": "#7d6a44"},
	"fully": {"name": "Fully scaled", "colour": "#b5853a"},
	"ghost": {"name": "Ghost", "colour": "#d6d2c6"},
}
## Weighted list a new carp's variety is picked from (common and mirror are most likely).
const CARP_VARIETY_ODDS: Array[String] = ["common", "common", "common", "mirror", "mirror", "mirror", "linear", "leather", "fully", "ghost"]

const FISH_NAMES: Array[String] = ["Scaly", "Half Lin", "Pearl", "Old Leather", "Smokey", "Blossom", "Shoulders", "Big Lips", "The Pet", "Scarface", "Two Tone", "Bramble", "Moss", "Jupiter", "Nelson", "Clover", "Patch", "Bertie", "Duchess", "Long Tom", "Bronze", "Treacle", "Buttons", "The Dark One", "Lucky", "Biscuit", "Marmalade", "Kingfisher", "Mallard", "Conker"]

# --- Feeding ------------------------------------------------------------------
## cost: £ a day per 150lb of pellet-eating fish. growth: carp growth multiplier.
## bite: how hungry fish are for anglers' baits. spawn: spawning multiplier.
const FEED_LEVELS: Array[Dictionary] = [
	{"name": "None", "cost": 0.0, "growth": 0.0, "bite": 1.4, "spawn": 0.4},
	{"name": "Light", "cost": 6.0, "growth": 1.0, "bite": 1.0, "spawn": 1.0},
	{"name": "Heavy", "cost": 15.0, "growth": 1.3, "bite": 0.75, "spawn": 1.6},
]
const DAYS_UNTIL_STARVING := 30

# --- Species --------------------------------------------------------------------
## Every species follows the same rules. Fish at or above track_lb are individual
## Fish objects; smaller ones live in bulk FishShoal groups until they grow.
##   price_per_lb      what the fish sells for when netted
##   specimen_lb       a "specimen" for anglers; also the weight it earns a name
##   track_lb          weight at which a shoal fish becomes an individual
##   potential_lb      range a new fish's growth potential is picked from
##   growth_rate       growth speed multiplier
##   adult_lb          weight at which it can spawn (and used to estimate age)
##   fecundity         spawning rate (carp use their own rule, so 0 here)
##   lifespan_years    after this, old age kicks in
##   mortality         background daily death chance
##   bite_rate         how readily each fish takes a bait
##   prey_limit_lb     predators only: eats fish lighter than this ...
##   prey_size_ratio   ... or, for pike, lighter than this share of its own weight
##   hunt_rate         predators only: chance of a successful hunt
const SPECIES := {
	"carp": {"name": "Carp", "price_per_lb": 15.0, "specimen_lb": 20.0, "name_at_lb": 20.0, "track_lb": 2.0, "potential_lb": [18.0, 30.0], "growth_rate": 1.0, "adult_lb": 5.0, "fecundity": 0.0, "lifespan_years": 28.0, "mortality": 0.0, "bite_rate": 1.0},
	"roach": {"name": "Roach", "price_per_lb": 4.0, "specimen_lb": 2.0, "name_at_lb": 2.0, "track_lb": 0.75, "potential_lb": [1.4, 2.2], "growth_rate": 0.5, "adult_lb": 0.3, "fecundity": 1.4, "lifespan_years": 10.0, "mortality": 0.0004, "bite_rate": 0.14},
	"rudd": {"name": "Rudd", "price_per_lb": 4.0, "specimen_lb": 2.5, "name_at_lb": 2.5, "track_lb": 0.9, "potential_lb": [1.8, 2.8], "growth_rate": 0.5, "adult_lb": 0.35, "fecundity": 1.1, "lifespan_years": 10.0, "mortality": 0.0004, "bite_rate": 0.12},
	"bream": {"name": "Bream", "price_per_lb": 3.0, "specimen_lb": 10.0, "name_at_lb": 10.0, "track_lb": 3.0, "potential_lb": [8.0, 12.0], "growth_rate": 0.45, "adult_lb": 2.0, "fecundity": 0.5, "lifespan_years": 16.0, "mortality": 0.0004, "bite_rate": 0.45},
	"perch": {"name": "Perch", "price_per_lb": 6.0, "specimen_lb": 3.0, "name_at_lb": 3.0, "track_lb": 1.0, "potential_lb": [2.5, 4.0], "growth_rate": 0.5, "adult_lb": 0.4, "fecundity": 0.7, "lifespan_years": 10.0, "mortality": 0.0004, "bite_rate": 0.35, "is_predator": true, "prey_limit_lb": 0.5, "hunt_rate": 0.06},
	"pike": {"name": "Pike", "price_per_lb": 5.0, "specimen_lb": 20.0, "name_at_lb": 20.0, "track_lb": 5.0, "potential_lb": [16.0, 26.0], "growth_rate": 0.6, "adult_lb": 4.0, "fecundity": 0.35, "lifespan_years": 15.0, "mortality": 0.0004, "bite_rate": 0.3, "is_predator": true, "prey_size_ratio": 0.2, "hunt_rate": 0.1},
	"barbel": {"name": "Barbel", "price_per_lb": 10.0, "specimen_lb": 12.0, "name_at_lb": 12.0, "track_lb": 4.0, "potential_lb": [10.0, 14.0], "growth_rate": 0.5, "adult_lb": 4.0, "fecundity": 0.0, "lifespan_years": 18.0, "mortality": 0.0004, "bite_rate": 0.9},
}

## Fish farm packs. Each mix entry is [species, how many, [min lb, max lb], optional [min, max] potential].
const STOCK_PACKS: Array[Dictionary] = [
	{"id": "singles", "name": "Carp · Singles", "description": "5 carp, 3–6lb. Cheap, and they grow quickly.", "cost": 450, "mix": [["carp", 5, [3.0, 6.0], [20.0, 28.0]]]},
	{"id": "doubles", "name": "Carp · Doubles", "description": "4 carp, 10–14lb. Bigger fish for anglers straight away.", "cost": 1400, "mix": [["carp", 4, [10.0, 14.0], [22.0, 30.0]]]},
	{"id": "premium", "name": "Carp · Premium strain", "description": "4 carp, 6–9lb, from a top farm. High growth potential.", "cost": 1600, "mix": [["carp", 4, [6.0, 9.0], [28.0, 34.0]]]},
	{"id": "silvers", "name": "Silvers", "description": "50 silver fish: 22 roach, 16 rudd and 12 bream. Lots of bites for anglers, and food for pike.", "cost": 300, "mix": [["roach", 22, [0.3, 0.45]], ["rudd", 16, [0.35, 0.5]], ["bream", 12, [2.0, 4.0]]]},
	{"id": "silvers100", "name": "Silvers × 100", "description": "A big batch: 45 roach, 32 rudd and 23 bream.", "cost": 550, "mix": [["roach", 45, [0.3, 0.45]], ["rudd", 32, [0.35, 0.5]], ["bream", 23, [2.0, 4.0]]]},
	{"id": "perch", "name": "Perch", "description": "5 perch, 1–2lb. They pick off tiny fish under 8oz.", "cost": 200, "mix": [["perch", 5, [1.0, 2.0]]]},
	{"id": "barbel", "name": "Barbel", "description": "3 barbel, 4–6lb. Hard-fighting and popular with anglers.", "cost": 650, "mix": [["barbel", 3, [4.0, 6.0]]]},
	{"id": "pike", "name": "Pike", "description": "2 pike, 6–9lb. Big predators: they eat smaller fish, small carp included.", "cost": 450, "mix": [["pike", 2, [6.0, 9.0]]]},
]

# --- Weather ------------------------------------------------------------------
## Chance of each kind of day, per season. Pairs of [weather type, chance].
const WEATHER_ODDS := {
	"Winter": [["Rain", 0.25], ["Showers", 0.15], ["Cloudy", 0.25], ["Fog", 0.1], ["Windy", 0.1], ["Sunny", 0.15]],
	"Spring": [["Showers", 0.3], ["Rain", 0.1], ["Cloudy", 0.2], ["Windy", 0.1], ["Sunny", 0.3]],
	"Summer": [["Sunny", 0.5], ["Cloudy", 0.2], ["Showers", 0.15], ["Rain", 0.05], ["Windy", 0.1]],
	"Autumn": [["Rain", 0.2], ["Showers", 0.2], ["Cloudy", 0.2], ["Fog", 0.12], ["Windy", 0.15], ["Sunny", 0.13]],
}
## How the weather changes bites.
const WEATHER_BITE_FACTOR := {"Sunny": 0.85, "Cloudy": 1.2, "Showers": 1.2, "Rain": 1.15, "Windy": 1.2, "Fog": 1.0}

# --- Lake management ------------------------------------------------------------
const NETTING_COST := 200
const NETTING_CLOSURE_HOURS := 24
const AERATOR_COST := 600
const AERATOR_RUNNING_COST_PER_HOUR := 0.5
const SECURITY_ITEMS := {
	"gate": {"name": "Locked gate", "cost": 300, "risk_multiplier": 0.75},
	"cctv": {"name": "CCTV cameras", "cost": 1200, "risk_multiplier": 0.5},
}
const BAILIFF_DAILY_WAGE := 40
const FENCE_SECTIONS := 16
const FENCE_GAP_BELOW := 25.0           ## A fence section under this condition (%) has a gap otters can use.
const FENCE_SIDES: Array[String] = ["North", "East", "South", "West"]

# --- Anglers and the business -----------------------------------------------------
const ANGLER_FIRST_NAMES: Array[String] = ["Dave", "Steve", "Gaz", "Mick", "Lee", "Tom", "Jack", "Rob", "Paul", "Chris", "Sam", "Ben", "Kev", "Andy", "Dan", "Mark", "Pete", "Rich", "Jo", "Emma", "Sophie", "Kate", "Al", "Terry", "Nick", "Wayne", "Jamie", "Ollie", "Craig", "Shaun", "Lou", "Bex"]
## Carp anglers fish two rods on bite alarms and book any ticket. Float anglers fish
## one stick float rod, day tickets only, and mostly catch silvers and perch.
## species_preference multiplies how likely each species is to take their bait (default 1).
const ANGLER_STYLES := {
	"carp": {"name": "Carp angler", "species_preference": {}},
	"float": {"name": "Float angler", "species_preference": {"roach": 3.0, "rudd": 3.0, "bream": 1.6, "perch": 2.5, "carp": 0.25, "barbel": 0.3, "pike": 0.15}},
}
const TICKET_TYPES := {
	"day": {"name": "Day ticket", "base_price": 15, "nights": 1},
	"h24": {"name": "24-hour session", "base_price": 25, "nights": 1},
	"h48": {"name": "48-hour session", "base_price": 45, "nights": 2},
}
const RECEPTIONIST_DAILY_WAGE := 25
const SEASON_DEMAND: Array[float] = [0.55, 0.8, 0.6, 0.25]
const LEDGER_CATEGORIES := {
	"tickets": "Ticket sales", "fish_sales": "Fish sold", "feed": "Feeding", "bills": "Rates, insurance and upkeep",
	"staff": "Staff wages", "equipment": "Equipment", "power": "Aerator power", "repairs": "Fence repairs",
	"stocking": "New stock", "netting": "Netting", "building": "Building",
}


static func ticket_price(ticket_type: String) -> int:
	return TICKET_TYPES[ticket_type].base_price


static func ticket_nights(ticket_type: String) -> int:
	return TICKET_TYPES[ticket_type].nights


## Oxygen the water can hold when full (mg/L) at a temperature in °C.
static func saturated_oxygen(water_temp: float) -> float:
	return 14.62 - 0.3898 * water_temp + 0.006969 * water_temp * water_temp - 0.00005896 * water_temp * water_temp * water_temp


## Bites by time of day: best at dawn and dusk, slow in the middle of the day.
static func time_of_day_bite_factor(hour: int) -> float:
	if (hour >= 4 and hour < 9) or (hour >= 18 and hour < 22):
		return 1.6
	if hour >= 22 or hour < 4:
		return 1.1
	if hour >= 11 and hour < 16:
		return 0.6
	return 1.0


## How well fish grow at a water temperature: nothing under 8°, best from 22° to 26°.
static func temperature_growth_factor(water_temp: float) -> float:
	if water_temp < 8.0:
		return 0.0
	if water_temp < 22.0:
		return (water_temp - 8.0) / 14.0
	if water_temp <= 26.0:
		return 1.0
	return maxf(0.0, 1.0 - (water_temp - 26.0) / 6.0)
