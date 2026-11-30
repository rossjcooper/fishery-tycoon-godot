extends Node2D
## The game screen: the lake (LakeView), the camera, and the HUD on top.
## A CanvasLayer draws its children in screen space, so the HUD doesn't move or zoom
## with the camera. This script joins the pieces up: they send signals, it decides what opens.

@onready var lake_view: LakeView = $LakeView
@onready var lake_camera: LakeCamera = $LakeCamera
@onready var header: HudHeader = $Hud/Header
@onready var bottom_bar: HudBottomBar = $Hud/BottomBar
@onready var title_screen: TitleScreen = $Hud/TitleScreen
@onready var toast: Toast = $Hud/Toast
@onready var rename_lake_dialog: RenameLakeDialog = $Hud/RenameLakeDialog
@onready var settings_menu: SettingsMenu = $Hud/SettingsMenu
@onready var sim_debug: Control = $Hud/SimDebug
@onready var sim_debug_button: Button = $Hud/SimDebugButton


func _ready() -> void:
	title_screen.new_game_started.connect(toast.show_message.bind("New game started"))
	lake_camera.tapped.connect(_on_map_tapped)
	Events.raid_started.connect(func(raid: PoachingRaid) -> void:
		lake_camera.pan_to(LakeGeometry.grid_to_world_on_land(raid.tile.x, raid.tile.y)))
	header.rename_requested.connect(rename_lake_dialog.open)
	header.lake_screen_requested.connect(_open_screen.bind("Lake"))
	bottom_bar.screen_requested.connect(_open_screen)
	rename_lake_dialog.lake_renamed.connect(func(new_name: String) -> void: toast.show_message("Renamed to %s" % new_name))
	rename_lake_dialog.rename_refused.connect(toast.show_message)
	settings_menu.debug_pane.fish_splash_requested.connect(lake_view.leaps.leap_soon)
	settings_menu.message.connect(toast.show_message)
	# The text screen from Phase 1 is still the only way to build and take bookings. It goes
	# when the real screens arrive, and only shows when the debug menu is on.
	sim_debug_button.toggled.connect(func(is_open: bool) -> void: sim_debug.visible = is_open)
	Settings.changed.connect(_show_sim_debug_button)
	_show_sim_debug_button()
	header.resized.connect(_fit_between_bars)
	bottom_bar.resized.connect(_fit_between_bars)
	_fit_between_bars()


func _on_map_tapped(world_position: Vector2) -> void:
	if not lake_view.poacher.is_tapped(world_position, lake_camera.zoom.x):
		return
	var cell := Game.simulation.state.raid.tile
	Game.simulation.threat_rules.chase_poacher()
	Game.save_game()
	toast.show_message("You chased the poachers off!")
	lake_view.pop_ups.add_pop_up_at(cell, LakePopUp.Kind.CASH, "Chased off!")


## The other screens are built in Phases 5 and 6.
func _open_screen(screen_name: String) -> void:
	if screen_name == "Settings":
		settings_menu.open()
		return
	toast.show_message("The %s screen isn't built yet" % screen_name)


func _show_sim_debug_button() -> void:
	sim_debug_button.visible = Settings.is_debug_menu_on()
	if not sim_debug_button.visible:
		sim_debug_button.button_pressed = false   # closes the screen too


func _fit_between_bars() -> void:
	sim_debug.offset_top = header.size.y
	sim_debug.offset_bottom = -bottom_bar.size.y
	sim_debug_button.offset_bottom = -bottom_bar.size.y - 10.0
	sim_debug_button.offset_top = sim_debug_button.offset_bottom - 44.0
	toast.offset_top = header.size.y + 10.0
