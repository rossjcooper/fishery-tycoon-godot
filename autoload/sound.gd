extends Node
## Sound effects, available everywhere as `Sound` (an autoload: Project Settings > Globals).
##
## Standing rules from Ross:
##   - Every building action plays the construction recording: call Sound.build().
##   - Every demolition or removal plays the fence-break recording: call Sound.demolish().
## Phase 7 adds the audio buses (Master, Music, Background, Weather, Effects) and the rest.

const CONSTRUCTION := preload("res://assets/audio/construction.mp3")
const FENCE_BREAK := preload("res://assets/audio/fence_break.mp3")

var _effects_player: AudioStreamPlayer


func _ready() -> void:
	_effects_player = AudioStreamPlayer.new()
	_effects_player.max_polyphony = 4
	add_child(_effects_player)
	# Standing rule: a tree breaking the fence counts as demolition. unbind(1) drops the
	# signal's fence section, which demolish() doesn't take.
	Events.tree_fell_on_fence.connect(demolish.unbind(1))


## Something was built: a swim, an aerator, and anything buildable in future.
func build() -> void:
	_play(CONSTRUCTION)


## Something was demolished or removed: a swim, an aerator, a tree breaking the fence, and anything removable in future.
func demolish() -> void:
	_play(FENCE_BREAK)


func _play(stream: AudioStream) -> void:
	_effects_player.stream = stream
	_effects_player.play()
