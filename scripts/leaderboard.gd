extends Node
## High scores of completed runs (autoloaded as `Leaderboard`).
##
## Saved per player in `user://leaderboard.json`. That's the browser's IndexedDB on
## the web build (cleared if the player clears site data; Safari may also expire it
## for a cross-site iframe) and the app's user data folder on desktop.
## Each entry is a Dictionary { "name": String, "score": int, "time": float, "level": int }.
##
## Ranking: more gold first; on equal gold the faster run wins, and on a full tie
## whoever got there first stays ahead.

signal changed

## Entries kept; anything ranked lower is dropped.
const MAX_ENTRIES := 10
## Longest name accepted (longer names are cut).
const MAX_NAME_LENGTH := 12
## Used when the player leaves the name empty.
const DEFAULT_NAME := "Player"
## Where the board is saved between sessions.
const SAVE_PATH := "user://leaderboard.json"
## Bump when the file format changes; files with another version are ignored.
const SAVE_VERSION := 1

## Best first. Read-only from outside; use add_entry() to change it.
var entries: Array[Dictionary] = []


func _ready() -> void:
	_load()


## Adds a run and returns its rank (0 = first), or -1 if it didn't make the list.
## level = the level the run reached (1 = the first).
func add_entry(player_name: String, score: int, time: float, level: int = 1) -> int:
	var rank := _insert(_make_entry(player_name, score, time, level))
	if rank == -1:
		return -1
	changed.emit()
	_save()
	return rank


## The best `count` entries.
func top(count: int) -> Array[Dictionary]:
	return entries.slice(0, count)


## Puts an entry in rank order and returns its rank, or -1 if it didn't make the list.
func _insert(entry: Dictionary) -> int:
	var rank := entries.size()
	for i in entries.size():
		if _ranks_above(entry, entries[i]):
			rank = i
			break
	if rank >= MAX_ENTRIES:
		return -1
	entries.insert(rank, entry)
	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)
	return rank


func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Leaderboard: can't write %s (error %d)" % [SAVE_PATH, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify({"version": SAVE_VERSION, "entries": entries}, "\t"))
	# Closing flushes the file; on web that's also when it syncs to IndexedDB.
	file.close()


func _load() -> void:
	entries.clear()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary or not _is_number(data.get("version")) \
			or int(data.version) != SAVE_VERSION or not data.get("entries") is Array:
		push_warning("Leaderboard: ignoring unreadable or outdated %s" % SAVE_PATH)
		return
	for item: Variant in data.entries:
		if item is Dictionary and item.get("name") is String and _is_number(item.get("score")) \
				and _is_number(item.get("time")) and _is_number(item.get("level")):
			# JSON stores every number as a float, so make the types concrete again.
			_insert(_make_entry(item.name, int(item.score), float(item.time), int(item.level)))


static func _make_entry(player_name: String, score: int, time: float, level: int) -> Dictionary:
	player_name = player_name.strip_edges().left(MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = DEFAULT_NAME
	return {"name": player_name, "score": score, "time": time, "level": level}


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## True if a ranks strictly above b (ties keep the older entry ahead).
static func _ranks_above(a: Dictionary, b: Dictionary) -> bool:
	if a.score != b.score:
		return a.score > b.score
	return a.time < b.time
