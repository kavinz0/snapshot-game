class_name Album
extends RefCounted
## The player's own finished photographs, kept on this device only. The picture is stored as it was
## taken, with the edit beside it, so nothing is ever baked in.

const MOST := 40
const WIDTH := 960

static var folder := "user://album/"


static func all() -> Array: ## newest first
	var parser := JSON.new() # JSON.parse_string would report a damaged file as an engine error
	if parser.parse(FileAccess.get_file_as_string(folder + "album.json")) != OK or parser.data is not Array:
		return []
	return parser.data.filter(func(e: Variant) -> bool: return e is Dictionary and e.has("id") and e.get("edit") is Dictionary)


static func _write(list: Array) -> void:
	var f := FileAccess.open(folder + "album.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list, "", true, true))


static func keep(picture: Image, edit: PhotoEdit, about: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var small := picture.duplicate() as Image
	small.clear_mipmaps()
	small.resize(WIDTH, WIDTH * picture.get_height() / picture.get_width(), Image.INTERPOLATE_BILINEAR)
	var id := "%d-%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
	if small.save_jpg(folder + id + ".jpg", 0.88) != OK:
		return # no room left in the browser's storage: the round goes on, the album stays as it was
	var entry := about.duplicate()
	entry.merge({"id": id, "day": Time.get_date_string_from_system(), "edit": OnlineMatch.pack_edit(edit)}, true)
	var list := all()
	list.push_front(entry)
	for old: Dictionary in list.slice(MOST):
		DirAccess.remove_absolute(folder + str(old.id) + ".jpg")
	_write(list.slice(0, MOST))


## The photo of an entry, or null when its picture is gone.
static func photo(entry: Dictionary) -> Photo:
	var path := folder + str(entry.id).get_file() + ".jpg"
	if not FileAccess.file_exists(path):
		return null
	var p := Photo.new()
	p.image = Image.load_from_file(path)
	if p.image == null:
		return null
	p.image.generate_mipmaps()
	p.texture = ImageTexture.create_from_image(p.image)
	p.edit = OnlineMatch.read_edit(entry.edit)
	return p


static func remove(id: String) -> void:
	DirAccess.remove_absolute(folder + id.get_file() + ".jpg")
	_write(all().filter(func(e: Dictionary) -> bool: return e.id != id))


static func clear() -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + f)
