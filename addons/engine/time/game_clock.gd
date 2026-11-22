class_name GameClock
extends RefCounted
## The estate's time of day: one real second is one game minute.

const DAY := 1440.0
const DUSK_START := 19.5 * 60.0
const DUSK_END := 20.5 * 60.0
const DAWN_START := 5.5 * 60.0
const DAWN_END := 6.5 * 60.0
## Sun elevation keypoints: [minute of day, degrees], linear in between.
const SUN := [[0.0, -10.0], [360.0, 0.0], [780.0, 55.0], [1200.0, 0.0], [1440.0, -10.0]]
## Sunset and sunrise colour peak with the sun this many degrees up and fade within DUSK_WIDTH_DEG of it.
const DUSK_PEAK_DEG := 3.0
const DUSK_WIDTH_DEG := 10.0

var minutes: float


func _init(start_minutes := 960.0) -> void:
	minutes = fposmod(start_minutes, DAY)


func tick(dt: float) -> void:
	minutes = fposmod(minutes + dt, DAY)


func hhmm() -> String:
	var m := int(minutes)
	return "%02d:%02d" % [m / 60, m % 60]


## 0 in daylight, 1 at night, blended through dusk and dawn.
func night_factor() -> float:
	if minutes >= DUSK_START and minutes < DUSK_END:
		return (minutes - DUSK_START) / (DUSK_END - DUSK_START)
	if minutes >= DAWN_START and minutes < DAWN_END:
		return 1.0 - (minutes - DAWN_START) / (DAWN_END - DAWN_START)
	return 1.0 if minutes >= DUSK_END or minutes < DAWN_START else 0.0


func sun_elevation_deg() -> float:
	for k in range(1, SUN.size()):
		if minutes <= SUN[k][0]:
			var t: float = (minutes - SUN[k - 1][0]) / (SUN[k][0] - SUN[k - 1][0])
			return lerpf(SUN[k - 1][1], SUN[k][1], t)
	return SUN[-1][1]


## 0 by day and deep night, 1 when the sun sits just above the horizon: how orange the light is.
func dusk_factor() -> float:
	return clampf(1.0 - absf(sun_elevation_deg() - DUSK_PEAK_DEG) / DUSK_WIDTH_DEG, 0.0, 1.0)
