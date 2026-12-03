class_name Settings
extends RefCounted
## Game settings from an .ini file (2026-12-03), until the game has a settings screen.
##
## ConfigFile reads and writes ini-style files ([section] key=value). The defaults ship with
## the game in res://settings.ini; the player's copy is user://settings.ini, made on the first
## run from the defaults. A value in the player's copy wins; a key missing there falls back to
## the default file, then to the `fallback` given in code.
##
## Static only, like SavedCards: Settings.value("rules", "capsule_max_depth", 32).
## Exported builds: res://settings.ini is not a resource, so export_presets.cfg lists it in
## include_filter, otherwise it would be left out of the .pck.

const DEFAULTS_PATH := "res://settings.ini"
static var user_path := "user://settings.ini"
## Tests: {"section/key": value} wins over both files.
static var overrides := {}

static var _defaults: ConfigFile
static var _user: ConfigFile


static func value(section: String, key: String, fallback: Variant) -> Variant:
	var o := section + "/" + key
	if overrides.has(o):
		return overrides[o]
	_load()
	if _user.has_section_key(section, key):
		return _user.get_value(section, key)
	return _defaults.get_value(section, key, fallback)


static func number(section: String, key: String, fallback: float) -> float:
	var v: Variant = value(section, key, fallback)
	return float(v) if (v is int or v is float) else fallback


## Read the files again (after editing user://settings.ini while the game runs).
static func forget_cache() -> void:
	_defaults = null
	_user = null


static func _load() -> void:
	if _defaults != null:
		return
	_defaults = ConfigFile.new()
	_defaults.load(DEFAULTS_PATH)  # missing = empty: the code fallbacks are used
	_user = ConfigFile.new()
	if FileAccess.file_exists(user_path):
		_user.load(user_path)
	elif FileAccess.file_exists(DEFAULTS_PATH):
		# First run: give the player a copy to edit (comments included).
		var f := FileAccess.open(user_path, FileAccess.WRITE)
		if f:
			f.store_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
