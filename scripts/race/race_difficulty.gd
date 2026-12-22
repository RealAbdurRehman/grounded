class_name RaceDifficulty
extends RefCounted

enum Level {
	EASY,
	MEDIUM,
	HARD,
}

const NAMES: Array[String] = ["Easy", "Medium", "Hard"]

const SKILL: Array[Vector2] = [Vector2(0.78, 0.82), Vector2(0.84, 0.88), Vector2(0.90, 0.94)]


static func skill(level: int) -> float:
	var band: Vector2 = SKILL[level]

	return randf_range(band.x, band.y)
