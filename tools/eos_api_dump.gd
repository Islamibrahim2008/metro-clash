@tool
extends EditorScript
## Run from the Script Editor: File > Run (Ctrl+Shift+X).
## Writes res://eos_api_dump.txt with the real GD-EOS API for the classes we need.

const DETAIL := ["EOSMultiplayerPeer", "EOSMultiplayerMediator", "EOSConnect", "EOSProductUserId", "EOSPlatform"]


func _run() -> void:
	var f := FileAccess.open("res://eos_api_dump.txt", FileAccess.WRITE)
	if f == null:
		push_error("cannot write res://eos_api_dump.txt")
		return
	f.store_line("godot " + str(Engine.get_version_info()["string"]))
	f.store_line("EOSMultiplayerPeer present: " + str(ClassDB.class_exists("EOSMultiplayerPeer")))
	var names := PackedStringArray()
	for c in ClassDB.get_class_list():
		var s := String(c)
		if s.begins_with("EOSConnect") or s.begins_with("EOSMultiplayer") or s.contains("DeviceId"):
			names.append(s)
	names.sort()
	f.store_line("RELATED CLASSES: " + ", ".join(names))
	for c in DETAIL:
		_dump_class(f, c)
	for c in names:
		if c.begins_with("EOSConnect_") and (c.contains("Login") or c.contains("Credentials") or c.contains("DeviceId")):
			_dump_class(f, c)
	_dump_consts(f)
	f.close()
	print("Wrote res://eos_api_dump.txt")


func _type_name(d: Dictionary) -> String:
	var cn := str(d.get("class_name", ""))
	return cn if cn != "" else str(d.get("type", ""))


func _args(m: Dictionary) -> String:
	var args := PackedStringArray()
	for a in m.get("args", []):
		args.append("%s: %s" % [a["name"], _type_name(a)])
	return ", ".join(args)


func _dump_class(f: FileAccess, cls: String) -> void:
	f.store_line("\n== %s" % cls)
	if not ClassDB.class_exists(cls):
		f.store_line("MISSING")
		return
	f.store_line("parent: " + String(ClassDB.get_parent_class(cls)))
	for m in ClassDB.class_get_method_list(cls, true):
		var st := " [static]" if (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) else ""
		f.store_line("  %s(%s) -> %s%s" % [m["name"], _args(m), _type_name(m.get("return", {})), st])
	for s in ClassDB.class_get_signal_list(cls, true):
		f.store_line("  signal %s(%s)" % [s["name"], _args(s)])
	for p in ClassDB.class_get_property_list(cls, true):
		f.store_line("  prop %s: %s" % [p["name"], _type_name(p)])


func _dump_consts(f: FileAccess) -> void:
	f.store_line("\n== EOS constants (filtered)")
	for n in ClassDB.class_get_integer_constant_list("EOS", true):
		var u := String(n).to_upper()
		if u.contains("DEVICEID") or u.begins_with("ECT") or u.contains("EXTERNALCREDENTIAL"):
			f.store_line("  %s = %d" % [n, ClassDB.class_get_integer_constant("EOS", n)])
