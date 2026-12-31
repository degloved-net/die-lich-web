extends SceneTree

const FOLDER: String = "res://noise"

var paths: Dictionary[String, String]
var changed: Dictionary[String, String]


func _initialize() -> void :
	bake.call_deferred()


func bake() -> void :
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var files: PackedStringArray = find_files("res://")
	for file: String in files:
		if file.ends_with(".tres") && FileAccess.get_file_as_string(file).begins_with("[gd_resource type=\"NoiseTexture2D\""):
			paths[file] = await save_texture(load(file))
	for file: String in files:
		if !paths.has(file):
			await replace_textures(file)
	for file: String in changed:
		FileAccess.open(file, FileAccess.WRITE).store_string(changed[file])
	for file: String in paths:
		DirAccess.remove_absolute(file)
	print("baked %s noise textures in %s files" % [DirAccess.get_files_at(FOLDER).size(), changed.size()])
	quit()


func find_files(folder: String) -> PackedStringArray:
	var files: PackedStringArray
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() in ["tscn", "tres"]:
			files.append(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder):
		if !child.begins_with("."):
			files.append_array(find_files(folder.path_join(child)))
	return files


func save_texture(texture: NoiseTexture2D) -> String:
	while texture.get_image() == null:
		await process_frame
	var image: Image = texture.get_image()
	image.clear_mipmaps()
	var path: String = FOLDER.path_join(image.get_data().hex_encode().md5_text() + ".png")
	if !FileAccess.file_exists(path):
		image.save_png(path)
	return path


func replace_textures(file: String) -> void :
	var text: String = FileAccess.get_file_as_string(file)
	var original: String = text
	for path: String in paths:
		var reference: RegEx = RegEx.create_from_string("type=\"Texture2D\"( uid=\"[^\"]*\")? path=\"%s\"" % path)
		text = reference.sub(text, "type=\"Texture2D\" path=\"%s\"" % paths[path], true)

	var blocks: RegEx = RegEx.create_from_string("\\[sub_resource type=\"NoiseTexture2D\" id=\"([^\"]*)\"\\]\n(?:[^\\[\n].*\n)*\n")
	var matches: Array[RegExMatch] = blocks.search_all(text)
	if !matches.is_empty():
		var _scene: Resource = load(file)
		var baked: String = ""
		for found: RegExMatch in matches:
			var id: String = found.get_string(1)
			var path: String = await save_texture(load(file + "::" + id))
			baked += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"%s\"]\n" % [path, id]
			text = text.replace(found.get_string(), "").replace("SubResource(\"%s\")" % id, "ExtResource(\"%s\")" % id)
		var header: int = text.find("\n") + 1
		text = text.insert(header, "\n" + baked)

	if text != original:
		changed[file] = text
