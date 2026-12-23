class_name SamplePhotos
extends RefCounted
## Real photographs taken in the park (tools/shots.sh ... samples), reduced to what scoring uses.


static func load_all() -> Array[Dictionary]: # {id, photo, objective}
	var out: Array[Dictionary] = []
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://tests/photos/photos.json")):
		var p := Photo.new()
		p.small = Image.load_from_file("res://tests/photos/%s.png" % row.id)
		p.small.convert(Image.FORMAT_RGB8)
		p.pose = Framing.Pose.new()
		p.mirror = Vector2(row.mirror[0], row.mirror[1])
		for s: Dictionary in row.sightings:
			s.rect = Rect2(s.rect[0], s.rect[1], s.rect[2], s.rect[3])
			p.sightings.append(s)
		if row.subject >= 0:
			p.subject = p.sightings[row.subject]
		var o := Objective.new()
		o.kind = row.kind
		o.rule = int(row.rule) as Objective.Rule
		o.title = row.objective
		if row.objective != "":
			o.photo = p
			p.objective = 0
		out.append({"id": row.id, "photo": p, "objective": o})
	return out


static func score(sample: Dictionary, edit: PhotoEdit = null) -> PhotoScore:
	var p: Photo = sample.photo
	p.edit = edit if edit else PhotoEdit.new()
	return RoundScore.of([p] as Array[Photo], [sample.objective] as Array[Objective]).scores[0]
