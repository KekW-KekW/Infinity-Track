extends SceneTree
## BlendSwap search / download tool for the Pirate Map props (the game itself never goes online).
##   godot --headless --path . -s res://scripts/tools/blendswap_fetch.gd -- account
##   godot --headless --path . -s res://scripts/tools/blendswap_fetch.gd -- search "palm tree"
##   godot --headless --path . -s res://scripts/tools/blendswap_fetch.gd -- get 26464 17143
## Downloads land in "<project>/../Asset Packs/BlendSwap/<id> <title>/" with a CREDITS.txt. Export .blend files to .glb
## from Blender (File > Export > glTF 2.0), then copy the .glb into res://assets/pirate/models/.
## The key is looked up in this order and is never printed: `blendswap_api_key` set on island_car_1.tscn, the BLENDSWAP_API_KEY
## environment variable, "<project>/../Local Config/blendswap.env", user://blendswap.env.
## A download is refused once the day's free allowance is gone, so this tool cannot spend BlendSwap credits.

const API := "https://blendswap.com/api/v1"
const CAR_SCENE := "res://scenes/island_car_1.tscn"

var _key: String = ""

func _initialize() -> void:
	_run()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_key = _find_key()
	if _key == "":
		_fail("No BlendSwap key found (see the top of blendswap_fetch.gd for where to put it).")
		return
	var cmd := args[0] if args.size() > 0 else "account"
	match cmd:
		"account":
			var me := await _api("/me")
			print("Free downloads left today: %s, credits: %s" % [me.get("api_free_downloads_remaining_today"), me.get("credits")])
		"search":
			var q := args[1] if args.size() > 1 else "pirate"
			var r := await _api("/assets?license=cc0,cc_by&sort=downloads&per_page=40&q=" + q.uri_encode())
			for a: Dictionary in r.get("data", []):
				print("%d | %s | %s by %s | %.1f MB" % [a["id"], a["title"], a["license"]["name"], a["author"]["username"], float(a.get("size_bytes", 0)) / 1.0e6])
		"get":
			for i in range(1, args.size()):
				if not await _download(args[i].to_int()):
					quit(1)
					return
		_:
			_fail("Unknown command: " + cmd)
			return
	quit(0)

func _fail(msg: String) -> void:
	printerr(msg)
	quit(1)

func _find_key() -> String:
	if ResourceLoader.exists(CAR_SCENE):
		var st := (load(CAR_SCENE) as PackedScene).get_state()
		for p in st.get_node_property_count(0):
			if st.get_node_property_name(0, p) == &"blendswap_api_key" and str(st.get_node_property_value(0, p)) != "":
				return str(st.get_node_property_value(0, p))
	var from_env := OS.get_environment("BLENDSWAP_API_KEY")
	if from_env != "":
		return from_env
	for path in [_outside("Local Config/blendswap.env"), "user://blendswap.env"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.begins_with("BLENDSWAP_API_KEY="):
				return line.get_slice("=", 1).strip_edges()
	return ""

## A path next to the project folder (outside res://).
func _outside(rel: String) -> String:
	return ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join(rel)

func _api(path: String, body: Dictionary = {}) -> Dictionary:
	var http := HTTPRequest.new()
	root.add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + _key, "Content-Type: application/json"])
	await process_frame
	http.request(API + path, headers, HTTPClient.METHOD_GET if body.is_empty() else HTTPClient.METHOD_POST, "" if body.is_empty() else JSON.stringify(body))
	var res: Array = await http.request_completed
	http.queue_free()
	var parsed = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if int(res[1]) >= 300 or not parsed is Dictionary:
		printerr("BlendSwap answered %d: %s" % [res[1], parsed.get("message", "") if parsed is Dictionary else "no JSON"])
		return {}
	return parsed

func _download(id: int) -> bool:
	var me := await _api("/me")
	if int(me.get("api_free_downloads_remaining_today", 0)) < 1:
		_fail("No free downloads left today; stopping so no credits are spent.")
		return false
	var r := await _api("/downloads", {"asset_id": id})
	if not r.has("download_url"):
		return false
	var a: Dictionary = r["asset"]
	var title := str(a["title"]).strip_edges().validate_filename()
	var dir := _outside("Asset Packs/BlendSwap/%d %s" % [id, title])
	DirAccess.make_dir_recursive_absolute(dir)
	var file := dir.path_join(str(r["file"]["filename"]).validate_filename())
	var http := HTTPRequest.new()
	http.download_file = file
	root.add_child(http)
	await process_frame
	http.request(str(r["download_url"]))
	var res: Array = await http.request_completed
	http.queue_free()
	var credit := FileAccess.open(dir.path_join("CREDITS.txt"), FileAccess.WRITE)
	credit.store_string("\"%s\" by %s\n%s\nLicense (declared by the uploader): %s %s\n" % [a["title"], a["author"]["username"], a["url"], a["license"]["name"], a["license"]["url"]])
	credit.close()
	print("%s -> %s (HTTP %d, %d bytes, charged: %s)" % [a["title"], file, res[1], FileAccess.get_size(file), r.get("credits_spent")])
	return int(res[1]) == 200
