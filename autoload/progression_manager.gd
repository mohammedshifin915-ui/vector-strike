extends Node
## Fair, non-monetized player progression: XP, levels, achievements,
## optional daily/weekly challenges, lifetime stats, and cosmetic unlocks.

signal progression_updated(summary: Dictionary)

const XP_PER_LEVEL_BASE := 250
const XP_PER_LEVEL_STEP := 100

const ACHIEVEMENTS := {
	"first_blood": {"id": "first_blood", "name": "First Blood", "desc": "Score your first elimination.", "xp": 50},
	"sharpshooter": {"id": "sharpshooter", "name": "Sharpshooter", "desc": "Score 5+ eliminations in one match.", "xp": 120},
	"hat_trick": {"id": "hat_trick", "name": "Hat Trick", "desc": "Earn a Triple Elimination.", "xp": 150},
	"team_player": {"id": "team_player", "name": "Team Player", "desc": "Win a Team Deathmatch.", "xp": 100},
	"mvp_honors": {"id": "mvp_honors", "name": "MVP Honors", "desc": "Finish a match as MVP.", "xp": 140},
	"veteran": {"id": "veteran", "name": "Field Veteran", "desc": "Complete 5 matches.", "xp": 150},
}

const COSMETIC_UNLOCK_RULES := {
	"outfit:outfit_crimson_elite": {"type": "level", "value": 2, "label": "Reach Level 2"},
	"face:goggles_nvg": {"type": "level", "value": 3, "label": "Reach Level 3"},
	"head:helmet_heavy": {"type": "achievement", "value": "sharpshooter", "label": "Unlock Sharpshooter"},
}

var xp: int = 0
var level: int = 1
var stats: Dictionary = {
	"matches_played": 0,
	"wins": 0,
	"eliminations": 0,
	"deaths": 0,
	"mvps": 0,
	"double_kills": 0,
	"triple_kills": 0,
	"best_match_kills": 0,
}
var unlocked_achievements: Array[String] = []
var daily_progress: Dictionary = {}
var weekly_progress: Dictionary = {}
var _daily_key: String = ""
var _weekly_key: String = ""
var _last_match_award: Dictionary = {}


func _ready() -> void:
	load_progression()


func get_xp_for_level(lvl: int) -> int:
	return XP_PER_LEVEL_BASE + maxi(0, lvl - 1) * XP_PER_LEVEL_STEP


func get_level_progress_ratio() -> float:
	var req := float(get_xp_for_level(level))
	return clampf(float(xp) / maxf(1.0, req), 0.0, 1.0)


func is_cosmetic_unlocked(category: String, item_id: String) -> bool:
	var key := "%s:%s" % [category, item_id]
	if not COSMETIC_UNLOCK_RULES.has(key):
		return true
	var rule: Dictionary = COSMETIC_UNLOCK_RULES[key]
	if str(rule.get("type", "")) == "level":
		return level >= int(rule.get("value", 1))
	if str(rule.get("type", "")) == "achievement":
		return unlocked_achievements.has(str(rule.get("value", "")))
	return true


func get_unlock_requirement_text(category: String, item_id: String) -> String:
	var key := "%s:%s" % [category, item_id]
	if not COSMETIC_UNLOCK_RULES.has(key):
		return ""
	return str(COSMETIC_UNLOCK_RULES[key].get("label", ""))


func _current_day_key() -> String:
	var d := Time.get_date_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


func _current_week_key() -> String:
	var unix_days := int(Time.get_unix_time_from_system() / 86400.0)
	return "W%d" % int(unix_days / 7)


func _refresh_challenge_windows() -> void:
	var dk := _current_day_key()
	if _daily_key != dk:
		_daily_key = dk
		daily_progress = {"matches": 0, "kills": 0, "wins": 0, "claimed": []}
	var wk := _current_week_key()
	if _weekly_key != wk:
		_weekly_key = wk
		weekly_progress = {"matches": 0, "kills": 0, "claimed": []}


func get_daily_challenges() -> Array[Dictionary]:
	_refresh_challenge_windows()
	var claimed: Array = daily_progress.get("claimed", [])
	return [
		{"id": "d_matches", "title": "Play 2 Matches", "progress": mini(2, int(daily_progress.get("matches", 0))), "target": 2, "xp": 100, "done": claimed.has("d_matches")},
		{"id": "d_kills", "title": "Score 6 Eliminations", "progress": mini(6, int(daily_progress.get("kills", 0))), "target": 6, "xp": 120, "done": claimed.has("d_kills")},
		{"id": "d_wins", "title": "Win 1 Match", "progress": mini(1, int(daily_progress.get("wins", 0))), "target": 1, "xp": 150, "done": claimed.has("d_wins")},
	]


func get_weekly_challenges() -> Array[Dictionary]:
	_refresh_challenge_windows()
	var claimed: Array = weekly_progress.get("claimed", [])
	return [
		{"id": "w_matches", "title": "Complete 6 Matches", "progress": mini(6, int(weekly_progress.get("matches", 0))), "target": 6, "xp": 300, "done": claimed.has("w_matches")},
		{"id": "w_kills", "title": "Score 20 Eliminations", "progress": mini(20, int(weekly_progress.get("kills", 0))), "target": 20, "xp": 350, "done": claimed.has("w_kills")},
	]


func award_match_result(summary: Dictionary) -> Dictionary:
	_refresh_challenge_windows()
	var kills := maxi(0, int(summary.get("kills", 0)))
	var deaths := maxi(0, int(summary.get("deaths", 0)))
	var won := bool(summary.get("won", false))
	var is_mvp := bool(summary.get("is_mvp", false))
	var is_tdm := bool(summary.get("is_tdm", false))
	var dbl := maxi(0, int(summary.get("double_kills", 0)))
	var trp := maxi(0, int(summary.get("triple_kills", 0)))

	stats["matches_played"] = int(stats.get("matches_played", 0)) + 1
	if won:
		stats["wins"] = int(stats.get("wins", 0)) + 1
	stats["eliminations"] = int(stats.get("eliminations", 0)) + kills
	stats["deaths"] = int(stats.get("deaths", 0)) + deaths
	if is_mvp:
		stats["mvps"] = int(stats.get("mvps", 0)) + 1
	stats["double_kills"] = int(stats.get("double_kills", 0)) + dbl
	stats["triple_kills"] = int(stats.get("triple_kills", 0)) + trp
	stats["best_match_kills"] = maxi(int(stats.get("best_match_kills", 0)), kills)

	var gained_xp := 60 + kills * 25 + (80 if won else 0) + (50 if is_mvp else 0)
	var new_ach: Array[String] = []
	if int(stats["eliminations"]) >= 1:
		_try_unlock_ach("first_blood", new_ach)
	if kills >= 5:
		_try_unlock_ach("sharpshooter", new_ach)
	if trp >= 1:
		_try_unlock_ach("hat_trick", new_ach)
	if won and is_tdm:
		_try_unlock_ach("team_player", new_ach)
	if is_mvp:
		_try_unlock_ach("mvp_honors", new_ach)
	if int(stats["matches_played"]) >= 5:
		_try_unlock_ach("veteran", new_ach)
	for aid: String in new_ach:
		gained_xp += int(ACHIEVEMENTS[aid]["xp"])

	# Update optional daily & weekly challenges
	daily_progress["matches"] = int(daily_progress.get("matches", 0)) + 1
	daily_progress["kills"] = int(daily_progress.get("kills", 0)) + kills
	if won:
		daily_progress["wins"] = int(daily_progress.get("wins", 0)) + 1
	weekly_progress["matches"] = int(weekly_progress.get("matches", 0)) + 1
	weekly_progress["kills"] = int(weekly_progress.get("kills", 0)) + kills

	var completed_challenges: Array[String] = []
	var d_claimed: Array = daily_progress.get("claimed", [])
	for dc: Dictionary in get_daily_challenges():
		if not bool(dc["done"]) and int(dc["progress"]) >= int(dc["target"]):
			d_claimed.append(str(dc["id"]))
			gained_xp += int(dc["xp"])
			completed_challenges.append(str(dc["title"]))
	daily_progress["claimed"] = d_claimed

	var w_claimed: Array = weekly_progress.get("claimed", [])
	for wc: Dictionary in get_weekly_challenges():
		if not bool(wc["done"]) and int(wc["progress"]) >= int(wc["target"]):
			w_claimed.append(str(wc["id"]))
			gained_xp += int(wc["xp"])
			completed_challenges.append(str(wc["title"]))
	weekly_progress["claimed"] = w_claimed

	var prev_level := level
	xp += gained_xp
	while xp >= get_xp_for_level(level):
		xp -= get_xp_for_level(level)
		level += 1

	save_progression()
	_last_match_award = {
		"xp_gained": gained_xp,
		"level": level,
		"leveled_up": level > prev_level,
		"new_achievements": new_ach,
		"completed_challenges": completed_challenges,
		"is_mvp": is_mvp,
	}
	progression_updated.emit(get_snapshot())
	return _last_match_award.duplicate(true)


func _try_unlock_ach(aid: String, out_new: Array[String]) -> void:
	if not ACHIEVEMENTS.has(aid) or unlocked_achievements.has(aid):
		return
	unlocked_achievements.append(aid)
	out_new.append(aid)


func get_last_match_award() -> Dictionary:
	return _last_match_award.duplicate(true)


func get_snapshot() -> Dictionary:
	return {
		"xp": xp,
		"level": level,
		"xp_needed": get_xp_for_level(level),
		"stats": stats.duplicate(),
		"achievements": unlocked_achievements.duplicate(),
		"daily": get_daily_challenges(),
		"weekly": get_weekly_challenges(),
	}


func save_progression() -> void:
	ConfigManager.set_value("progression", "xp", xp, false)
	ConfigManager.set_value("progression", "level", level, false)
	ConfigManager.set_value("progression", "stats", stats.duplicate(), false)
	ConfigManager.set_value("progression", "achievements", unlocked_achievements.duplicate(), false)
	ConfigManager.set_value("progression", "daily_key", _daily_key, false)
	ConfigManager.set_value("progression", "daily_progress", daily_progress.duplicate(true), false)
	ConfigManager.set_value("progression", "weekly_key", _weekly_key, false)
	ConfigManager.set_value("progression", "weekly_progress", weekly_progress.duplicate(true), true)


func load_progression() -> void:
	xp = maxi(0, int(ConfigManager.get_value("progression", "xp", 0)))
	level = maxi(1, int(ConfigManager.get_value("progression", "level", 1)))
	var saved_stats: Variant = ConfigManager.get_value("progression", "stats", {})
	if saved_stats is Dictionary:
		for k: String in stats.keys():
			if (saved_stats as Dictionary).has(k):
				stats[k] = int((saved_stats as Dictionary)[k])
	unlocked_achievements.clear()
	var saved_ach: Variant = ConfigManager.get_value("progression", "achievements", [])
	if saved_ach is Array:
		for a: Variant in saved_ach:
			var s := str(a)
			if ACHIEVEMENTS.has(s) and not unlocked_achievements.has(s):
				unlocked_achievements.append(s)
	_daily_key = str(ConfigManager.get_value("progression", "daily_key", ""))
	var dp: Variant = ConfigManager.get_value("progression", "daily_progress", {})
	daily_progress = (dp as Dictionary).duplicate(true) if dp is Dictionary else {}
	_weekly_key = str(ConfigManager.get_value("progression", "weekly_key", ""))
	var wp: Variant = ConfigManager.get_value("progression", "weekly_progress", {})
	weekly_progress = (wp as Dictionary).duplicate(true) if wp is Dictionary else {}
	_refresh_challenge_windows()
