extends RefCounted
## A single local v2 campaign, two generations. No legacy paths or object decoding.
const Run = preload("run.gd")
const R = Run.Rules
const MAX_BYTES := 32 * 1024 * 1024
const DIGEST_BYTES := 32
const INCOMPATIBLE := "Сохранение другой версии правил или контента. Файл оставлен без изменений."
const CORRUPT := "Не удалось проверить сохранение. Файлы оставлены без изменений."
const WRITE_FAILED := "Не удалось записать забег. Проверьте свободное место и права доступа."
var directory: String
var message := ""
var generation := 0
var locked := false
var _opened := false


func _init(path := R.SAVE_ROOT):
	directory = path


func path_for(number: int) -> String:
	return directory.path_join("campaign-%d.bin" % (number%2))


static func _digest(data: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish()


static func pack_run(run: Run, draft: Dictionary, tips: bool) -> Dictionary:
	var s := run.state
	return {"format": R.SLOT_VERSION, "profile": {"class": R.CLASS_ID, "pool": R.POOL, "tips": tips},
		"route": s.route.order, "blocked": s.route.blocked, "visual": s.streams.visual.a,
		"journal": run.journal(), "snapshot": s.snapshot(), "checks": run.checkpoints,
		"draft": draft}


static func valid_draft(run: Run, draft: Dictionary) -> bool:
	var s := run.state
	if draft.is_empty():
		return true
	if s.phase != Run.Phase.CHOICE or not draft.get("folded") is bool:
		return false
	if not draft.get("card") is int or not draft.get("pair") is String:
		return false
	if draft.card != -1 and not s.cards.offers.any(func(c): return c.id == draft.card):
		return false
	return draft.pair == "" or not s.evolution.find_pair(draft.pair).is_empty()


# Replay in isolation. No UI, audio, disk writes or spawns in the live scene.
# This also reconstructs shared references and typed arrays without trusting saved objects.
func verify(data: Dictionary, speed: int) -> Dictionary:
	message = CORRUPT
	var log_data = data.get("journal")
	var snap = data.get("snapshot")
	var profile = data.get("profile")
	if data.get("format") != R.SLOT_VERSION:
		message = INCOMPATIBLE
		return {}
	if not log_data is Dictionary or not snap is Dictionary or not profile is Dictionary:
		return {}
	if log_data.get("rules") != R.RULESET or log_data.get("version") != R.LOG_VERSION \
			or log_data.get("content") != R.CONTENT_VERSION or snap.get("version") != R.STATE_VERSION \
			or snap.get("rules") != R.RULESET or snap.get("content") != R.CONTENT_VERSION \
			or profile.get("pool") != R.POOL or profile.get("class") != R.CLASS_ID:
		message = INCOMPATIBLE
		return {}
	if not log_data.get("seed") is int or not log_data.get("short_run") is bool \
			or not data.get("visual") is int or not data.get("draft") is Dictionary \
			or not profile.get("tips") is bool or not data.get("checks") is Array:
		return {}
	var fresh := Run.new(log_data.seed, log_data.short_run)
	fresh.trace_enabled = true
	if not fresh.replay(log_data, speed):
		return {}
	if fresh.checkpoints.size() != data.checks.size():
		message = "Не совпало число контрольных точек."
		return {}
	for i in fresh.checkpoints.size():
		if fresh.checkpoints[i] != data.checks[i]:
			message = "Расхождение на такте %d, команд %d." % [fresh.checkpoints[i].tick, fresh.checkpoints[i].commands]
			return {}
	if fresh.state.snapshot() != snap or fresh.state.route.order != data.get("route") \
			or fresh.state.route.blocked != data.get("blocked") or not valid_draft(fresh,data.draft):
		return {}
	fresh.state.streams.visual.a = data.visual
	message = ""
	return {"run": fresh, "draft": data.draft, "tips": profile.tips}


static func read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length() <= DIGEST_BYTES or file.get_length() > MAX_BYTES:
		return {}
	var expected := file.get_buffer(DIGEST_BYTES)
	var bytes := file.get_buffer(file.get_length()-DIGEST_BYTES)
	file.close()
	if _digest(bytes) != expected:
		return {}
	var decoded = bytes_to_var(bytes)
	if not decoded is Dictionary or not decoded.get("generation") is int or decoded.generation < 1:
		return {}
	return decoded


func restore(speed := 4) -> Dictionary:
	var candidates := []
	var count := 0
	for i in 2:
		var path := path_for(i)
		if FileAccess.file_exists(path):
			count += 1
			var data := read_file(path)
			if not data.is_empty() and data.generation%2 == i:
				candidates.append(data)
	candidates.sort_custom(func(a,b): return a.generation>b.generation)
	_opened = true
	locked = count>0
	message = CORRUPT if locked else ""
	for data in candidates:
		var result := verify(data,speed)
		if not result.is_empty():
			generation = data.generation
			locked = false
			if count>candidates.size() or data!=candidates.front():
				message = "Восстановлена предыдущая исправная копия."
			return result
		if message==INCOMPATIBLE:
			break
	return {}


func save(run: Run, draft: Dictionary = {}, tips := true) -> bool:
	if not _opened or locked:
		return false
	message = WRITE_FAILED
	if not run.trace_enabled or not valid_draft(run,draft):
		return false
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	var record := pack_run(run,draft,tips)
	record.generation = generation+1
	var bytes := var_to_bytes(record)
	if bytes.size()+DIGEST_BYTES > MAX_BYTES:
		return false
	var path := path_for(generation+1)
	var temp := path+".tmp"
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(_digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	if not ok or read_file(temp).get("generation") != generation+1:
		return false
	# Only the inactive generation can be removed, including on Windows.
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path)!=OK:
		return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		return false
	generation += 1
	message = ""
	return true
