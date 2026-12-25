class_name Vitals
extends Control
## Health on the left, the weapon and its rounds on the right.

const SIZE: Vector2 = Vector2(440.0, 62.0)
const HEAL_ICON: Texture2D = preload("res://assets/touch/icon_heal.png")
const GUNS: Array[Texture2D] = [
	preload("res://assets/touch/gun_0.png"), preload("res://assets/touch/gun_1.png"),
	preload("res://assets/touch/gun_2.png"), preload("res://assets/touch/gun_3.png"),
]
const BAR: Rect2 = Rect2(46.0, 34.0, 146.0, 12.0)
## Health lost a moment ago stays visible for a while.
const FADE: float = 40.0

var _shown: Array = []
var _ghost: float = 0.0


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_state(health: int, weapon: int, rounds: int, spare: int, reloading: bool, low: bool, delta: float) -> void:
	_ghost = maxf(move_toward(_ghost, health, FADE * delta), health)
	var state: Array = [health, weapon, rounds, spare, reloading, low, roundi(_ghost)]
	if state != _shown:
		_shown = state
		queue_redraw()


func _draw() -> void:
	if _shown.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	var health: int = _shown[0]
	var share: float = float(health) / Referee.MAX_HEALTH
	var color: Color = Item.HEALTH_COLOR if share > 0.6 else (UiTheme.HEAD if share > SoldierModel.HURT / 100.0 else UiTheme.DANGER)
	draw_style_box(UiTheme.box(UiTheme.HUD_BACK, 8), Rect2(0.0, 0.0, 206.0, SIZE.y))
	draw_style_box(UiTheme.box(UiTheme.HUD_BACK, 8), Rect2(214.0, 0.0, 226.0, SIZE.y))
	draw_texture_rect(HEAL_ICON, Rect2(10.0, 16.0, 28.0, 28.0), false, color)
	draw_string(font, Vector2(45.0, 27.0), str(health), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 23, UiTheme.TEXT)
	draw_string(font, Vector2(92.0, 27.0), "/ %d" % Referee.MAX_HEALTH, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, UiTheme.MUTED)
	draw_rect(BAR, UiTheme.HUD_LINE)
	draw_rect(Rect2(BAR.position, BAR.size * Vector2(_ghost / Referee.MAX_HEALTH, 1.0)), Color(UiTheme.TEXT, 0.7))
	draw_rect(Rect2(BAR.position, BAR.size * Vector2(share, 1.0)), color)
	for i: int in range(1, 4): # Quarters are quicker to read.
		draw_rect(Rect2(BAR.position.x + BAR.size.x * i / 4.0, BAR.position.y, 1.5, BAR.size.y), Color(0.0, 0.0, 0.0, 0.5))
	var weapon: int = _shown[1]
	if weapon < GUNS.size():
		draw_texture_rect(GUNS[weapon], Rect2(222.0, 3.0, 112.0, 42.0), false, Color(UiTheme.TEXT, 0.92))
	draw_string(font, Vector2(222.0, 56.0), Weapon.of(weapon).title, HORIZONTAL_ALIGNMENT_CENTER, 112.0, 13, UiTheme.MUTED)
	if _shown[4]:
		draw_string(font, Vector2(338.0, 37.0), "Reload", HORIZONTAL_ALIGNMENT_CENTER, 98.0, 20, UiTheme.ACCENT)
		return
	draw_string(font, Vector2(338.0, 41.0), str(_shown[2]), HORIZONTAL_ALIGNMENT_RIGHT, 48.0, 34,
			UiTheme.DANGER if _shown[5] else UiTheme.TEXT)
	draw_string(font, Vector2(392.0, 41.0), "/ %s" % ("--" if _shown[3] < 0 else str(_shown[3])),
			HORIZONTAL_ALIGNMENT_LEFT, 46.0, 17, UiTheme.MUTED)
