extends Node
## Sound effects, available everywhere as `Sound` (an autoload: Project Settings > Globals).
##
## Standing rules from Ross:
##   - Every building action plays the construction recording: call Sound.build().
##   - Every demolition or removal plays the fence-break recording: call Sound.demolish().
## The music plays through its own audio bus, "Music" (the Audio tab at the bottom of the
## editor, saved in default_bus_layout.tres), so its volume is separate. Phase 7 adds the
## Background, Weather and Effects buses and the rest.

const CONSTRUCTION := preload("res://assets/audio/construction.mp3")
const FENCE_BREAK := preload("res://assets/audio/fence_break.mp3")
const TITLE_MUSIC := preload("res://assets/audio/intro_loop.mp3")   # loops: set in its import settings
const MUSIC_FADE_IN_SECONDS := 1.5
const MUSIC_FADE_OUT_SECONDS := 1.2

var _effects_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _music_fade: Tween


func _ready() -> void:
	_effects_player = AudioStreamPlayer.new()
	_effects_player.max_polyphony = 4
	add_child(_effects_player)
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = TITLE_MUSIC
	_music_player.bus = &"Music"
	add_child(_music_player)
	Settings.changed.connect(_apply_music_settings)
	_apply_music_settings()
	# Standing rule: a tree breaking the fence counts as demolition. unbind(1) drops the
	# signal's fence section, which demolish() doesn't take.
	Events.tree_fell_on_fence.connect(demolish.unbind(1))


## Something was built: a swim, an aerator, and anything buildable in future.
func build() -> void:
	_play(CONSTRUCTION)


## Something was demolished or removed: a swim, an aerator, a tree breaking the fence, and anything removable in future.
func demolish() -> void:
	_play(FENCE_BREAK)


## Fades the title music in. It also plays, unheard, while music is turned off in Settings,
## so turning it on is instant.
func start_music() -> void:
	if not _music_player.playing:
		_music_player.volume_linear = 0.0
		_music_player.play()
	_fade_music_to(1.0, MUSIC_FADE_IN_SECONDS)


func stop_music() -> void:
	if not _music_player.playing:
		return
	_fade_music_to(0.0, MUSIC_FADE_OUT_SECONDS)
	_music_fade.tween_callback(_music_player.stop)


## The player's volume does the fades; the bus's volume is the player's setting.
func _fade_music_to(volume: float, seconds: float) -> void:
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween()
	_music_fade.tween_property(_music_player, "volume_linear", volume, seconds)


func _apply_music_settings() -> void:
	var music_bus := AudioServer.get_bus_index(&"Music")
	AudioServer.set_bus_mute(music_bus, not Settings.is_music_on)
	AudioServer.set_bus_volume_linear(music_bus, Settings.music_volume)


func _play(stream: AudioStream) -> void:
	_effects_player.stream = stream
	_effects_player.play()
