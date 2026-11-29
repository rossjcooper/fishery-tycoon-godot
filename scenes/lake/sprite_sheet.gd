class_name SpriteSheet
extends RefCounted
## One sprite sheet from assets/sprites: a PNG grid plus a JSON file naming each frame
## and the anchor point (where the sprite stands on its tile).
##
## Usage:
##   var trees := SpriteSheet.load_sheet("trees")
##   var oak := trees.make_sprite("oak_summer")   # a Sprite2D whose position is the anchor
##
## Sheets are drawn at 2 sprite pixels per game pixel, so sprites are shown at half
## scale; that keeps them sharp when the camera zooms in.

const SPRITE_FOLDER := "res://assets/sprites/"

static var _loaded_sheets: Dictionary = {}   ## name -> SpriteSheet, so each loads once

var name: String
var texture: Texture2D
var pixels_per_game_pixel: float = 2.0
var anchor := Vector2.ZERO
var frames: Dictionary = {}                  ## frame name -> the frame's JSON entry
var _atlas_cache: Dictionary = {}            ## frame name -> AtlasTexture


static func load_sheet(sheet_name: String) -> SpriteSheet:
	if _loaded_sheets.has(sheet_name):
		return _loaded_sheets[sheet_name]
	var sheet := SpriteSheet.new()
	sheet.name = sheet_name
	sheet.texture = load(SPRITE_FOLDER + sheet_name + ".png")
	var json_text := FileAccess.get_file_as_string(SPRITE_FOLDER + sheet_name + ".json")
	var data: Dictionary = JSON.parse_string(json_text)
	sheet.pixels_per_game_pixel = data.scale
	sheet.anchor = Vector2(data.anchor_x, data.anchor_y)
	sheet.frames = data.frames
	_loaded_sheets[sheet_name] = sheet
	return sheet


func has_frame(frame_name: String) -> bool:
	return frames.has(frame_name)


## The frame as a texture: an AtlasTexture is a window onto part of a bigger texture.
func frame_texture(frame_name: String) -> AtlasTexture:
	if _atlas_cache.has(frame_name):
		return _atlas_cache[frame_name]
	var frame: Dictionary = frames[frame_name]
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(frame.x, frame.y, frame.w, frame.h)
	_atlas_cache[frame_name] = atlas
	return atlas


## A Sprite2D showing a frame, set up so its position is the frame's anchor point.
func make_sprite(frame_name: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	set_frame(sprite, frame_name)
	return sprite


## Switches an existing sprite to another frame of this sheet.
func set_frame(sprite: Sprite2D, frame_name: String) -> void:
	sprite.texture = frame_texture(frame_name)
	sprite.centered = false
	sprite.offset = -anchor          # offset is in texture pixels, before scaling
	sprite.scale = Vector2.ONE / pixels_per_game_pixel


## Extra data stored with a frame (e.g. "bite_alarm_lights"), converted to game pixels
## relative to the anchor. Returns [] if the frame has none.
func frame_points(frame_name: String, key: String) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for point in frames[frame_name].get(key, []):
		points.append((Vector2(point[0], point[1])) / pixels_per_game_pixel)
	return points


## An animation built from several frames, for an AnimatedSprite2D.
func make_animated_sprite(frame_names: Array, frames_per_second: float) -> AnimatedSprite2D:
	var animation_frames := SpriteFrames.new()
	animation_frames.set_animation_speed("default", frames_per_second)
	for frame_name in frame_names:
		animation_frames.add_frame("default", frame_texture(frame_name))
	var animated := AnimatedSprite2D.new()
	animated.sprite_frames = animation_frames
	animated.centered = false
	animated.offset = -anchor
	animated.scale = Vector2.ONE / pixels_per_game_pixel
	animated.play()
	return animated
