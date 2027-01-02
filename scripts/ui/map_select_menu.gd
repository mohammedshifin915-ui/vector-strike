extends Control
## Map Selection screen for offline play (DUSTYARD / SNOW BASE / CITY ARENA / MILITARY BASE).

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

const CARD_MAP := {
	"arena_01": "DustyardCard",
	"arena_02": "SnowBaseCard",
	"arena_03": "CityArenaCard",
	"arena_04": "MilitaryBaseCard",
	"arena_05": "JungleRuinsCard",
	"arena_06": "SkyfallAirportCard",
}

@onready var cards_grid: GridContainer = $RootPanel/VBox/CardsGrid
@onready var back_button: Button = $RootPanel/VBox/FooterRow/BackButton
@onready var play_button: Button = $RootPanel/VBox/FooterRow/PlayButton

var _selected_map_id: String = "arena_01"
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _cards: Dictionary = {}

var dustyard_preview: TextureRect
var snowbase_preview: TextureRect
var dustyard_select_btn: Button
var snowbase_select_btn: Button


func _ready() -> void:
	TacticalCommandBackdrop.apply_menu_theme(self)
	_init_card_styles()
	for map_id: String in CARD_MAP.keys():
		var card_name: String = CARD_MAP[map_id]
		var card := cards_grid.get_node_or_null(card_name) as PanelContainer
		if card == null:
			continue
		var meta := MapRegistryScript.get_map_info(map_id)
		var title_lbl := card.get_node_or_null("VBox/TitleLabel") as Label
		var desc_lbl := card.get_node_or_null("VBox/DescLabel") as Label
		var preview := card.get_node_or_null("VBox/Preview") as TextureRect
		var btn := card.get_node_or_null("VBox/SelectButton") as Button

		if title_lbl != null:
			title_lbl.text = "%s (%s)" % [meta.get("name", map_id), map_id]
		if desc_lbl != null:
			desc_lbl.text = str(meta.get("description", ""))
		if preview != null and ResourceLoader.exists(str(meta.get("preview", ""))):
			preview.texture = ResourceLoader.load(str(meta["preview"])) as Texture2D
		if btn != null:
			btn.pressed.connect(func(): select_map(map_id))
		card.gui_input.connect(func(ev: InputEvent):
			if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
				select_map(map_id)
		)
		_cards[map_id] = {"card": card, "button": btn, "name": str(meta.get("name", map_id))}
		if map_id == "arena_01":
			dustyard_preview = preview
			dustyard_select_btn = btn
		elif map_id == "arena_02":
			snowbase_preview = preview
			snowbase_select_btn = btn

	if back_button != null:
		back_button.pressed.connect(_on_back_pressed)
	if play_button != null:
		play_button.pressed.connect(_on_play_pressed)

	var initial := GameStateManager.selected_map_id
	if not MapRegistryScript.is_valid_map(initial):
		initial = "arena_01"
	select_map(initial)
	AudioManager.call_deferred("bind_menu_ui_sounds", self)


func _init_card_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.09, 0.12, 0.17, 0.92)
	_style_normal.border_color = Color(0.32, 0.40, 0.50, 0.85)
	_style_normal.set_border_width_all(2)
	_style_normal.set_corner_radius_all(10)
	_style_normal.set_content_margin_all(8)

	_style_selected = StyleBoxFlat.new()
	_style_selected.bg_color = Color(0.11, 0.17, 0.24, 0.96)
	_style_selected.border_color = Color(0.95, 0.65, 0.18, 1.0)
	_style_selected.set_border_width_all(4)
	_style_selected.set_corner_radius_all(10)
	_style_selected.set_content_margin_all(8)


func select_map(map_id: String) -> bool:
	if not MapRegistryScript.is_valid_map(map_id):
		return false
	_selected_map_id = map_id
	GameStateManager.set_selected_map(map_id)
	_refresh_selection_visuals()
	return true


func get_selected_map_id() -> String:
	return _selected_map_id


func _refresh_selection_visuals() -> void:
	for map_id: String in _cards.keys():
		var entry: Dictionary = _cards[map_id]
		var card := entry["card"] as PanelContainer
		var btn := entry["button"] as Button
		var is_sel := map_id == _selected_map_id
		if card != null:
			card.add_theme_stylebox_override("panel", _style_selected if is_sel else _style_normal)
		if btn != null:
			btn.text = "SELECTED" if is_sel else ("SELECT %s" % str(entry["name"]))


func _on_back_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_play_pressed() -> void:
	var scene_path := MapRegistryScript.get_map_scene(_selected_map_id)
	if scene_path.is_empty():
		return
	GameStateManager.set_selected_map(_selected_map_id)
	await SceneManager.change_scene("res://scenes/ui/mode_settings_menu.tscn")
