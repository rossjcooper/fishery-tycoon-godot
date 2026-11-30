class_name GameState
extends RefCounted
## Everything that makes up one saved game. Pure data: the rules that change it
## live in sim/rules/. Field-by-field this matches the web game's save (v7), with
## descriptive names; SaveCodec maps between the two.

const SAVE_VERSION := 8               ## 1 to 7 are the web game's; see SaveMigrations.

# --- Time and money ---------------------------------------------------------------
var map_seed: int = GameDefs.MAP_SEED
var stock_seed: int = 0                ## Picks this game's starting fish.
var day: int = 0                       ## Days since the game started.
var minute_of_day: float = 360.0       ## 0-1439. New games start at 6am.
var money: float = 5000.0
var speed: int = 1
var ledger: Dictionary = {}            ## season number -> {category: total}. Last 12 seasons.
var year_stats: Dictionary = {}        ## year -> YearStats
var lake_name: String = ""

# --- Building ----------------------------------------------------------------------
var swims: Array[Swim] = []
var aerators := AeratorState.new()

# --- Fish --------------------------------------------------------------------------
var fish: Array[Fish] = []
var shoals: Array[FishShoal] = []
var next_fish_id := 1
var next_shoal_id := 1
var feed_level := 1                    ## Index into GameDefs.FEED_LEVELS.
var days_unfed := 0
var spawn_year := 0                    ## Year the carp last spawned.
var last_netted_day := -1
var netting_closure: HourSpan = null   ## Lake shut while it's being netted.
var closed_by_owner_since := -1        ## Absolute hour the player closed the lake, or -1 if open.

# --- Anglers and business ------------------------------------------------------------
var reputation: float = 30.0           ## 0-100
var anglers: Array[Angler] = []
var next_angler_id := 1
var records := LakeRecords.new()
var ticket_prices: Dictionary = {"day": 15, "h24": 25, "h48": 45}
var peak_percent: float = 20.0         ## Extra charged in summer and at weekends.
var bookings: Array[Booking] = []
var requests: Array[Booking] = []
var reviews: Array[Review] = []
var inbox: Array[InboxMessage] = []
var next_message_id := 1
var has_receptionist := false          ## Auto-accepts booking requests for a daily wage.

# --- The lake ------------------------------------------------------------------------
var water := WaterState.new()
var fence: Array[float] = []           ## Condition of each of the 16 sections, 0-100.
var otter := OtterState.new()
var security := {"gate": false, "cctv": false, "bailiff": false}
var poach_warning_day := -99
var incidents: Array[Incident] = []
var raid: PoachingRaid = null
var snow_cover := 0.0                  ## 0-1
