extends "res://scripts/main.gd"

# Catch accidental persistence calls without reading or writing a player profile.
var save_calls := 0
var opened_urls: Array[String] = []

func _load() -> void:
	pass

func _save() -> void:
	save_calls += 1


func _open_project_link(url: String) -> void:
	opened_urls.append(url)
