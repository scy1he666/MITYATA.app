extends RefCounted
## Vehicle IDs are stable filenames. Only lightweight .tres specs are loaded here.
const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const PATH := "user://settings.cfg"
const CATALOG := "res://resources/vehicles/"
const Paint = preload("res://scripts/vehicle/paint.gd")

var cars := {}
var ids: Array[String] = []
var selected := "lada"
var _path: String
var _config := ConfigFile.new()
var _read_error := OK

func _init(path := PATH) -> void:
	_path = path
	for file in DirAccess.get_files_at(CATALOG):
		# Exported packs can expose remapped resource names.
		var name := file.trim_suffix(".remap")
		var id := name.get_basename()
		if not name.ends_with(".tres") or not id.is_valid_identifier() or cars.has(id):
			continue
		var spec := load(CATALOG + name) as Spec
		if not spec or not spec.validation_error().is_empty() or spec.title.is_empty() \
				or not ResourceLoader.exists(spec.visual_path, "PackedScene"):
			push_warning("Пропущена машина с неполной конфигурацией: " + name)
			continue
		cars[id] = spec
		ids.append(id)
	ids.sort()
	if ids.has("lada"):
		ids.erase("lada")
		ids.push_front("lada")
	if ids.is_empty():
		push_error("В гараже нет доступных машин")
		return
	_read_error = _config.load(_path)
	if _read_error != OK:
		_config.clear()
	var last := str(_config.get_value("garage", "car", "lada"))
	selected = last if cars.has(last) else ids[0]

func select(id: String) -> bool:
	if not cars.has(id):
		return false
	var next := _copy_config()
	next.set_value("garage", "car", id)
	if not _commit(next):
		return false
	selected = id
	return true

## Body paint index per car; Paint.ORIGINAL when never changed.
func paint_for(id: String) -> int:
	return clampi(int(_config.get_value("paint", id, Paint.ORIGINAL)), Paint.ORIGINAL, Paint.count() - 1)

func cycle_paint(id: String) -> bool:
	if not cars.has(id):
		return false
	var next_index := posmod(paint_for(id) + 2, Paint.count() + 1) - 1
	var next := _copy_config()
	next.set_value("paint", id, next_index)
	return _commit(next)

func load_tuning() -> Dictionary:
	var section := "tuning." + selected
	var values := {}
	if _config.has_section(section):
		for key in _config.get_section_keys(section):
			values[key] = _config.get_value(section, key)
	return values

## Drift score balance is shared by all cars, so it has its own section.
func load_score() -> Dictionary:
	var values := {}
	if _config.has_section("score"):
		for key in _config.get_section_keys("score"):
			values[key] = _config.get_value("score", key)
	return values

func save_score(overrides: Dictionary) -> bool:
	var next := _copy_config()
	if next.has_section("score"):
		next.erase_section("score")
	for key in overrides:
		next.set_value("score", key, overrides[key])
	return _commit(next)

func save_tuning(id: String, overrides: Dictionary) -> bool:
	if not cars.has(id):
		return false
	var next := _copy_config()
	var section := "tuning." + id
	if next.has_section(section):
		next.erase_section(section)
	for key in overrides:
		next.set_value(section, key, overrides[key])
	return _commit(next)

func _copy_config() -> ConfigFile:
	var result := ConfigFile.new()
	for section in _config.get_sections():
		for key in _config.get_section_keys(section):
			result.set_value(section, key, _config.get_value(section, key))
	return result

func _commit(next: ConfigFile) -> bool:
	# A file that exists but cannot be read (I/O, permissions) is never overwritten.
	# A corrupt file would otherwise block saving forever, so it is kept as .bad and replaced.
	if _read_error != OK and _read_error != ERR_FILE_NOT_FOUND and _read_error != ERR_PARSE_ERROR:
		return false
	var dest := ProjectSettings.globalize_path(_path)
	var temp := dest + ".tmp"
	if _read_error == ERR_PARSE_ERROR:
		DirAccess.copy_absolute(dest, dest + ".bad")
	if next.save(temp) != OK:
		return false
	# Some platforms refuse to rename over an existing file; fall back to a direct write.
	if DirAccess.rename_absolute(temp, dest) != OK:
		if next.save(dest) != OK:
			return false
		DirAccess.remove_absolute(temp)
	# Read back what reached the disk, so a silent write failure is reported as one.
	var check := ConfigFile.new()
	if check.load(dest) != OK:
		return false
	_config = next
	_read_error = OK
	return true
