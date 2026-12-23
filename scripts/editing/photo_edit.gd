class_name PhotoEdit
extends RefCounted
## Everything a player did to one photo, as plain numbers. The picture itself is never changed:
## shaders/develop.gdshader draws the result, and a server can recompute it from these numbers.
## Later tools (HSL, curves, split toning) become more entries here and more stages in the shader.

const SOURCE_ASPECT := Framing.ASPECT
const MIN_CROP := 0.25
const MAX_ANGLE := 45.0

## Order here is the order on screen. `span` turns the number on the slider into shader strength.
const ADJUSTMENTS := {
	"exposure": {"label": "Exposure", "min": -2.0, "max": 2.0, "step": 0.2, "fine": 0.1, "span": 1.0},
	"contrast": {"label": "Contrast", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"highlights": {"label": "Highlights", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"shadows": {"label": "Shadows", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"saturation": {"label": "Saturation", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"temperature": {"label": "Temperature", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"tint": {"label": "Tint", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"sharpness": {"label": "Sharpness", "min": 0.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"vignette": {"label": "Vignette", "min": -100.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
	"grain": {"label": "Grain", "min": 0.0, "max": 100.0, "step": 5.0, "fine": 1.0, "span": 100.0},
}
const ASPECTS := [["Original", SOURCE_ASPECT], ["Free", 0.0], ["4:3", 4.0 / 3.0], ["1:1", 1.0], ["4:5", 0.8]]

var look := {} ## adjustment id -> value; missing means untouched
var crop := Rect2(0, 0, 1, 1) ## what the player asked for, as shares of the photo
var aspect := SOURCE_ASPECT ## locked shape of the crop, 0 = free
var angle := 0.0 ## degrees, clockwise


# --- adjustments ----------------------------------------------------------------------------

func value(id: String) -> float:
	return look.get(id, 0.0)


func adjust(id: String, to: float) -> void:
	var v := clean(id, to)
	if v == 0.0:
		look.erase(id)
	else:
		look[id] = v


static func clean(id: String, v: float) -> float:
	var a: Dictionary = ADJUSTMENTS[id]
	return clampf(snappedf(v, a.fine), a.min, a.max) if is_finite(v) else 0.0


static func show_value(id: String, v: float) -> String:
	if v == 0.0:
		return "0"
	return signed("%+.1f" % v if ADJUSTMENTS[id].fine < 1.0 else "%+d" % roundi(v))


static func signed(text: String) -> String: # a real minus sign is as wide as the plus
	return text.replace("-", "−")


func set_look(to: Dictionary) -> void:
	look = clean_look(to)


## Accepts anything (a settings file, later a network message) and keeps only what is valid.
static func clean_look(from: Dictionary) -> Dictionary:
	var out := {}
	for id: String in ADJUSTMENTS:
		var v: Variant = from.get(id, 0.0)
		if (v is float or v is int) and clean(id, v) != 0.0:
			out[id] = clean(id, v)
	return out


func same_look(other: Dictionary) -> bool:
	for id: String in ADJUSTMENTS:
		if not is_equal_approx(value(id), other.get(id, 0.0)):
			return false
	return true


# --- crop and rotation ----------------------------------------------------------------------

func has_crop() -> bool:
	return angle != 0.0 or not crop.is_equal_approx(Rect2(0, 0, 1, 1))


func set_angle(degrees: float) -> void:
	angle = clampf(snappedf(degrees, 0.5), -MAX_ANGLE, MAX_ANGLE) if is_finite(degrees) else 0.0


## The largest crop of a shape, as shares of the photo.
static func largest(shape: float) -> Vector2:
	if shape <= 0.0:
		return Vector2.ONE
	return Vector2(1.0, SOURCE_ASPECT / shape) if shape >= SOURCE_ASPECT else Vector2(shape / SOURCE_ASPECT, 1.0)


func set_aspect(shape: float) -> void:
	var tight := crop_size()
	aspect = shape
	if shape > 0.0:
		_place(largest(shape) * tight, crop.get_center())


## 1 = as large as the shape allows.
func crop_size() -> float:
	var most := largest(aspect)
	return clampf(maxf(crop.size.x / most.x, crop.size.y / most.y), MIN_CROP, 1.0)


func set_crop_size(share: float) -> void:
	_place(crop.size * (clampf(share, MIN_CROP, 1.0) / crop_size()), crop.get_center())


func set_crop(rect: Rect2) -> void:
	_place(rect.size, rect.get_center())


func _place(size: Vector2, center: Vector2) -> void:
	size = size.clamp(largest(aspect) * MIN_CROP, Vector2.ONE)
	crop = Rect2((center - size * 0.5).clamp(Vector2.ZERO, Vector2.ONE - size), size)


## The crop that is really used. Rotating the photo pulls its corners inwards, so the crop moves,
## then shrinks, until no empty corner shows. The player's own crop returns when they rotate back.
func frame() -> Rect2:
	if angle == 0.0:
		return crop
	var unit := Vector2(SOURCE_ASPECT, 1.0)
	var half := crop.size * unit * 0.5
	var a := deg_to_rad(angle)
	var reach := Vector2(half.x * absf(cos(a)) + half.y * absf(sin(a)), half.x * absf(sin(a)) + half.y * absf(cos(a)))
	var fit := minf(1.0, minf(unit.x * 0.5 / reach.x, 0.5 / reach.y))
	half *= fit
	reach *= fit
	var room := (unit * 0.5 - reach).max(Vector2.ZERO)
	var center := ((crop.get_center() - Vector2(0.5, 0.5)) * unit).rotated(-a).clamp(-room, room).rotated(a)
	return Rect2((center - half) / unit + Vector2(0.5, 0.5), half * 2.0 / unit)


## Where a point of the original photo lands in the finished picture. Both are shares, counted
## from the top left; outside 0..1 means the crop removed it.
func finished(point: Vector2) -> Vector2:
	var unit := Vector2(SOURCE_ASPECT, 1.0)
	var f := frame()
	var at := ((point - Vector2(0.5, 0.5)) * unit).rotated(deg_to_rad(angle)) / unit + Vector2(0.5, 0.5)
	return (at - f.position) / f.size


## Width divided by height of the finished photo.
func shape() -> float:
	var f := frame()
	return f.size.x / f.size.y * SOURCE_ASPECT


# --- whole edits ----------------------------------------------------------------------------

func untouched() -> bool:
	return look.is_empty() and not has_crop()


func copy() -> PhotoEdit:
	var e := PhotoEdit.new()
	e.become(self)
	return e


func become(other: PhotoEdit) -> void:
	look = other.look.duplicate()
	crop = other.crop
	aspect = other.aspect
	angle = other.angle


func equals(other: PhotoEdit) -> bool:
	return same_look(other.look) and crop.is_equal_approx(other.crop) and is_equal_approx(aspect, other.aspect) and is_equal_approx(angle, other.angle)
