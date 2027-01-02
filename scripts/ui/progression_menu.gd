extends Control
## Career & Progression screen: Level/XP, Lifetime Stats, Achievements,
## Cosmetic Unlocks, and Optional Daily/Weekly Challenges.

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

@onready var back_button: Button = $RootPanel/VBox/Header/BackButton
@onready var level_label: Label = $RootPanel/VBox/LevelLabel
@onready var xp_bar: ProgressBar = $RootPanel/VBox/XPBar
@onready var content_box: VBoxContainer = $RootPanel/VBox/Scroll/ContentBox


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	AudioManager.ensure_menu_music(true)
	if back_button != null:
		back_button.pressed.connect(_on_back_pressed)
	_refresh()
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _refresh() -> void:
	var snap := ProgressionManager.get_snapshot()
	var lvl := int(snap["level"])
	var cur_xp := int(snap["xp"])
	var req_xp := int(snap["xp_needed"])
	if level_label != null:
		level_label.text = "OPERATOR LEVEL %d  —  %d / %d XP" % [lvl, cur_xp, req_xp]
	if xp_bar != null:
		xp_bar.value = ProgressionManager.get_level_progress_ratio() * 100.0

	if content_box == null:
		return
	for c in content_box.get_children():
		c.queue_free()

	var st: Dictionary = snap["stats"]
	var kd := float(st.get("eliminations", 0)) / maxf(1.0, float(st.get("deaths", 0)))
	_add_section("PERSONAL PERFORMANCE", [
		"Matches Played: %d   |   Wins: %d   |   MVPs: %d" % [int(st.get("matches_played", 0)), int(st.get("wins", 0)), int(st.get("mvps", 0))],
		"Eliminations: %d   |   Deaths: %d   |   K/D: %.2f   |   Best Match: %d" % [int(st.get("eliminations", 0)), int(st.get("deaths", 0)), kd, int(st.get("best_match_kills", 0))],
		"Double Eliminations: %d   |   Triple Eliminations: %d" % [int(st.get("double_kills", 0)), int(st.get("triple_kills", 0))],
	])

	var d_lines: Array[String] = []
	for dc: Dictionary in snap["daily"]:
		var status := "[DONE]" if bool(dc["done"]) else "%d/%d" % [int(dc["progress"]), int(dc["target"])]
		d_lines.append("%s  (%s)  +%d XP" % [str(dc["title"]), status, int(dc["xp"])])
	_add_section("OPTIONAL DAILY CHALLENGES (NO STREAK PENALTY)", d_lines)

	var w_lines: Array[String] = []
	for wc: Dictionary in snap["weekly"]:
		var status := "[DONE]" if bool(wc["done"]) else "%d/%d" % [int(wc["progress"]), int(wc["target"])]
		w_lines.append("%s  (%s)  +%d XP" % [str(wc["title"]), status, int(wc["xp"])])
	_add_section("OPTIONAL WEEKLY CHALLENGES", w_lines)

	var ach_lines: Array[String] = []
	var unlocked: Array = snap["achievements"]
	for aid: String in ProgressionManager.ACHIEVEMENTS.keys():
		var a: Dictionary = ProgressionManager.ACHIEVEMENTS[aid]
		var tag := "[UNLOCKED]" if unlocked.has(aid) else "[LOCKED]"
		ach_lines.append("%s %s — %s (+%d XP)" % [tag, str(a["name"]), str(a["desc"]), int(a["xp"])])
	_add_section("MATCH ACHIEVEMENTS", ach_lines)

	var cos_lines: Array[String] = []
	for key: String in ProgressionManager.COSMETIC_UNLOCK_RULES.keys():
		var parts := key.split(":")
		var ok := ProgressionManager.is_cosmetic_unlocked(parts[0], parts[1])
		var req := ProgressionManager.get_unlock_requirement_text(parts[0], parts[1])
		cos_lines.append("%s %s — %s" % ["[UNLOCKED]" if ok else "[LOCKED]", parts[1].replace("_", " ").capitalize(), req])
	_add_section("COSMETIC UNLOCKS", cos_lines)


func _add_section(title: String, lines: Array[String]) -> void:
	var hdr := Label.new()
	hdr.text = title
	hdr.modulate = Color(0.96, 0.72, 0.28)
	content_box.add_child(hdr)
	for ln: String in lines:
		var l := Label.new()
		l.text = "  " + ln
		l.modulate = Color(0.86, 0.90, 0.95)
		content_box.add_child(l)


func _on_back_pressed() -> void:
	InputManager.reset_inputs()
	await SceneManager.change_scene(MAIN_MENU_SCENE)
