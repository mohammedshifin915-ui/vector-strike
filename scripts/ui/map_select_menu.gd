extends Control
## Map Selection screen for offline play (DUSTYARD / SNOW BASE).

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MapRegistryScript := preload("res://scripts/maps/map_registry.gd")

@onready var dustyard_card: PanelContainer = $RootPanel/VBox/CardsRow/DustyardCard
@onready var dustyard_preview: TextureRect = $RootPanel/VBox/CardsRow/DustyardCard/VBox/Preview
@onready var dustyard_title: Label = $RootPanel/VBox/CardsRow/DustyardCard/VBox/TitleLabel
@onready var dustyard_desc: Label = $RootPanel/VBox/CardsRow/DustyardCard/VBox/DescLabel
@onready var dustyard_select_btn: Button = $RootPanel/VBox/CardsRow/DustyardCard/VBox/SelectButton

@onready var snowbase_card: PanelContainer = $RootPanel/VBox/CardsRow/SnowBaseCard
@onready var snowbase_preview: TextureRect = $RootPanel/VBox/CardsRow/SnowBaseCard/VBox/Preview
@onready var snowbase_title: Label = $RootPanel/VBox/CardsRow/SnowBaseCard/VBox/TitleLabel
@onready var snowbase_desc: Label = $RootPanel/VBox/CardsRow/SnowBaseCard/VBox/DescLabel
@onready var snowbase_select_btn: Button = $RootPanel/VBox/CardsRow/SnowBaseCard/VBox/SelectButton

@onready var back_button: Button = $RootPanel/VBox/FooterRow/BackButton
@onready var play_button: Button = $RootPanel/VBox/FooterRow/PlayButton

var _selected_map_id: String = "arena_01"
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat


func _ready() -> void:
	_init_card_styles()
	var dy := MapRegistryScript.get_map_info("arena_01")
	var sb := MapRegistryScript.get_map_info("arena_02")

	if dustyard_title != null:
		dustyard_title.text = "%s (%s)" % [dy.get("name", "DUSTYARD"), dy.get("id", "arena_01")]
	if dustyard_desc != null:
		dustyard_desc.text = str(dy.get("description", ""))
	if dustyard_preview != null and ResourceLoader.exists(str(dy.get("preview", ""))):
		dustyard_preview.texture = ResourceLoader.load(str(dy["preview"])) as Texture2D

	if snowbase_title != null:
		snowbase_title.text = "%s (%s)" % [sb.get("name", "SNOW BASE"), sb.get("id", "arena_02")]
	if snowbase_desc != null:
		snowbase_desc.text = str(sb.get("description", ""))
	if snowbase_preview != null and ResourceLoader.exists(str(sb.get("preview", ""))):
		snowbase_preview.texture = ResourceLoader.load(str(sb["preview"])) as Texture2D

	if dustyard_select_btn != null:
		dustyard_select_btn.pressed.connect(func(): select_map("arena_01"))
	if snowbase_select_btn != null:
		snowbase_select_btn.pressed.connect(func(): select_map("arena_02"))
	if back_button != null:
		back_button.pressed.connect(_on_back_pressed)
	if play_button != null:
		play_button.pressed.connect(_on_play_pressed)

	var initial := GameStateManager.selected_map_id
	if not MapRegistryScript.is_valid_map(initial):
		initial = "arena_01"
	select_map(initial)


func _init_card_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.09, 0.12, 0.17, 0.92)
	_style_normal.border_color = Color(0.32, 0.40, 0.50, 0.85)
	_style_normal.set_border_width_all(2)
	_style_normal.set_corner_radius_all(10)
	_style_normal.set_content_margin_all(12)

	_style_selected = StyleBoxFlat.new()
	_style_selected.bg_color = Color(0.11, 0.17, 0.24, 0.96)
	_style_selected.border_color = Color(0.95, 0.65, 0.18, 1.0)
	_style_selected.set_border_width_all(4)
	_style_selected.set_corner_radius_all(10)
	_style_selected.set_content_margin_all(12)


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
	if dustyard_card != null:
		dustyard_card.add_theme_stylebox_override("panel", _style_selected if _selected_map_id == "arena_01" else _style_normal)
	if snowbase_card != null:
		snowbase_card.add_theme_stylebox_override("panel", _style_selected if _selected_map_id == "arena_02" else _style_normal)
	if dustyard_select_btn != null:
		dustyard_select_btn.text = "SELECTED" if _selected_map_id == "arena_01" else "SELECT DUSTYARD"
	if snowbase_select_btn != null:
		snowbase_select_btn.text = "SELECTED" if _selected_map_id == "arena_02" else "SELECT SNOW BASE"


func _on_back_pressed() -> void:
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.MAIN_MENU)
	await SceneManager.change_scene(MAIN_MENU_SCENE)


func _on_play_pressed() -> void:
	var scene_path := MapRegistryScript.get_map_scene(_selected_map_id)
	if scene_path.is_empty():
		return
	InputManager.reset_inputs()
	GameStateManager.transition_to(GameStateManager.State.PLAYING_OFFLINE)
	await SceneManager.change_scene(scene_path)
