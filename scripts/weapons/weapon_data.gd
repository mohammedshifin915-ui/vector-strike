class_name WeaponData
extends Resource
## Modular configuration resource for VECTOR STRIKE weapons.

enum WeaponType {
	ASSAULT_RIFLE,
	PISTOL,
	SHOTGUN,
	SMG,
	MARKSMAN,
	SNIPER,
}

@export var weapon_id: String = "assault_rifle"
@export var display_name: String = "VX-47 RIFLE"
@export var weapon_type: WeaponType = WeaponType.ASSAULT_RIFLE
@export var damage: float = 22.0
@export var fire_rate: float = 9.0
@export var magazine_size: int = 30
@export var starting_reserve: int = 120
@export var reload_time: float = 1.6
@export var max_range: float = 85.0
@export var pellet_count: int = 1
@export var spread_deg: float = 1.2
@export var recoil_pitch_deg: float = 1.35
@export var recoil_yaw_deg: float = 0.45
@export var recoil_recovery_speed: float = 10.0
@export var kickback_distance: float = 0.045
@export var is_automatic: bool = true
@export var model_scene: PackedScene
@export var model_scale: Vector3 = Vector3(50.0, 50.0, 50.0)
@export var model_offset: Vector3 = Vector3(0.0, 0.02, 0.06)
@export var model_rotation_deg: Vector3 = Vector3(0.0, 90.0, 0.0)
@export var fire_sfx: AudioStream
@export var reload_sfx: AudioStream
@export var hud_icon: Texture2D
