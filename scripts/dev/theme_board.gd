extends Control
## Every theme on one page, the one that cannot be played yet included, with all that
## data/themes.json says about it. Development only.
##   tools/gd.sh 600 res://scenes/dev/themes.tscn            to look at it
##   tools/gd.sh 30 --resolution 1280x1500 res://scenes/dev/themes.tscn -- <picture.png>


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = UiKit.INK
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(scroll)
	var page := UiKit.column(14)
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(page)
	for t in MatchTheme.all():
		page.add_child(_row(t))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0])
		get_tree().quit()


func _row(t: MatchTheme) -> Control:
	var r := UiKit.row(20)
	var picture := TextureRect.new()
	picture.texture = load(t.picture) if t.picture != "" else null
	picture.custom_minimum_size = Vector2(384, 216)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.add_child(picture)
	var col := UiKit.column(3)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_child(UiKit.label("%s   (%s, %s)" % [t.title, t.id, MapInfo.named(t.map).title], 20, 680))
	var where: Array = [] if not t.casual else ["casual"]
	if t.ranked:
		where.append("ranked, once it opens")
	col.add_child(UiKit.label("Played in: " + ", ".join(where) if t.casual else "Not played: " + t.needs, 14, 600, UiKit.GREEN if t.casual else UiKit.AMBER))
	var levels := t.pool().map(func(c: Dictionary) -> int: return int(c.level))
	for l: String in [t.line, "Direction: " + ", ".join(t.direction), "Concepts: " + " ".join(t.concepts), "Subjects: " + ", ".join(t.subjects), "Surroundings: " + ", ".join(t.surroundings),
			"%d objectives%s" % [levels.size(), ", difficulty %d to %d: %s" % [levels.min(), levels.max(), ", ".join(t.objectives)] if not levels.is_empty() else ""], "Picture: " + (t.alt if t.alt != "" else "none")]:
		var line := UiKit.label(l, 13, 460, UiKit.MUTED)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(line)
	r.add_child(col)
	return r
