@tool
class_name MixaBridgeImportConfigurator
extends RefCounted

const SKELETON_NAME := "GeneralSkeleton"
const ROOT_BONE_IMPORT_SCRIPT := "res://addons/mixabridge/root_bone_import.gd"
const RETARGET_BONE_MAP := "retarget/bone_map"
const RETARGET_KEY_PREFIX := "retarget/"
const IMPORT_SCRIPT_OPTION := "import_script/path"
const SUBRESOURCES_OPTION := "_subresources"
const NODES_SUBRESOURCE := "nodes"
const NODE_KEY_PREFIX := "PATH:"

const RETARGET_PARAMS: Dictionary = {
	"retarget/bone_renamer/rename_bones": true,
	"retarget/bone_renamer/unique_node/make_unique": true,
	"retarget/bone_renamer/unique_node/skeleton_name": SKELETON_NAME,
	"retarget/rest_fixer/apply_node_transforms": true,
	"retarget/rest_fixer/normalize_position_tracks": true,
	"retarget/rest_fixer/reset_all_bone_poses_after_import": true,
	"retarget/rest_fixer/retarget_method": 1,
}


func configure_model(
	model_path: String, bone_map_path: String, import_script_path: String = ""
) -> Error:
	return _apply_retarget_settings(
		model_path, bone_map_path, import_script_path
	)


func configure_animations(
	anim_paths: PackedStringArray,
	bone_map_path: String,
	import_script_path: String = ""
) -> Error:
	for anim_path: String in anim_paths:
		var err := _apply_retarget_settings(
			anim_path, bone_map_path, import_script_path
		)
		if err != OK:
			push_error(
				"MixaBridge: failed to configure import for " + anim_path
			)
			return err
	return OK


func reimport_model(model_path: String) -> void:
	var filesystem := EditorInterface.get_resource_filesystem()
	filesystem.reimport_files(PackedStringArray([model_path]))


func reimport_animations(anim_paths: PackedStringArray) -> void:
	if anim_paths.is_empty():
		return
	var filesystem := EditorInterface.get_resource_filesystem()
	filesystem.reimport_files(anim_paths)


func _apply_retarget_settings(
	file_path: String, bone_map_path: String, import_script_path: String
) -> Error:
	var import_path := file_path + ".import"
	var global_import_path := ProjectSettings.globalize_path(import_path)

	if not FileAccess.file_exists(import_path):
		push_error("MixaBridge: .import file not found at " + import_path)
		return ERR_FILE_NOT_FOUND

	var bone_map := load(bone_map_path) as BoneMap
	if not bone_map:
		push_error("MixaBridge: cannot load BoneMap at " + bone_map_path)
		return ERR_CANT_OPEN

	var config := ConfigFile.new()
	var err := config.load(global_import_path)
	if err != OK:
		push_error(
			"MixaBridge: cannot parse .import file at " + import_path
		)
		return err

	var node_key := _resolve_skeleton_node_key(file_path, config)
	if node_key.is_empty():
		return ERR_DOES_NOT_EXIST

	err = _apply_import_script(config, file_path, import_script_path)
	if err != OK:
		return err

	err = _write_retarget_settings(config, file_path, node_key, bone_map)
	if err != OK:
		return err

	err = config.save(global_import_path)
	if err != OK:
		push_error(
			"MixaBridge: cannot save .import file at " + import_path
		)
	return err


func _apply_import_script(
	config: ConfigFile, file_path: String, import_script_path: String
) -> Error:
	var current_script := String(
		config.get_value("params", IMPORT_SCRIPT_OPTION, "")
	)
	if import_script_path.is_empty():
		if current_script == ROOT_BONE_IMPORT_SCRIPT:
			config.set_value("params", IMPORT_SCRIPT_OPTION, "")
		return OK
	if not current_script.is_empty() and current_script != import_script_path:
		push_error(
			"MixaBridge: " + file_path + " already uses import script '"
			+ current_script + "'. Clear it in Advanced Import Settings to "
			+ "use the root bone import option."
		)
		return ERR_ALREADY_EXISTS
	config.set_value("params", IMPORT_SCRIPT_OPTION, import_script_path)
	return OK


func _write_retarget_settings(
	config: ConfigFile, file_path: String, node_key: String, bone_map: BoneMap
) -> Error:
	var subresources_value: Variant = _read_config_dictionary(
		config, "params", SUBRESOURCES_OPTION, file_path
	)
	if subresources_value == null:
		return ERR_INVALID_DATA
	var subresources: Dictionary = subresources_value

	var nodes_value: Variant = _read_nested_dictionary(
		subresources, NODES_SUBRESOURCE, file_path, SUBRESOURCES_OPTION
	)
	if nodes_value == null:
		return ERR_INVALID_DATA
	var nodes: Dictionary = nodes_value

	var node_settings_value: Variant = _read_nested_dictionary(
		nodes, node_key, file_path, SUBRESOURCES_OPTION + "/" + NODES_SUBRESOURCE
	)
	if node_settings_value == null:
		return ERR_INVALID_DATA
	var node_settings: Dictionary = node_settings_value

	node_settings[RETARGET_BONE_MAP] = bone_map
	for key: String in RETARGET_PARAMS:
		node_settings[key] = RETARGET_PARAMS[key]

	nodes[node_key] = node_settings
	subresources[NODES_SUBRESOURCE] = nodes
	config.set_value("params", SUBRESOURCES_OPTION, subresources)

	_erase_flat_retarget_settings(config)
	return OK


func _erase_flat_retarget_settings(config: ConfigFile) -> void:
	if _has_flat_retarget_settings(config):
		config.erase_section_key("params", RETARGET_BONE_MAP)
	for key: String in RETARGET_PARAMS:
		if config.has_section_key("params", key):
			config.erase_section_key("params", key)


func _has_flat_retarget_settings(config: ConfigFile) -> bool:
	if not config.has_section("params"):
		return false
	if config.has_section_key("params", RETARGET_BONE_MAP):
		return true
	for key: String in RETARGET_PARAMS:
		if config.has_section_key("params", key):
			return true
	return false


func _resolve_skeleton_node_key(
	file_path: String, config: ConfigFile
) -> String:
	var subresources_value: Variant = _read_config_dictionary(
		config, "params", SUBRESOURCES_OPTION, file_path
	)
	if subresources_value == null:
		return ""
	var subresources: Dictionary = subresources_value

	var nodes_value: Variant = _read_nested_dictionary(
		subresources, NODES_SUBRESOURCE, file_path, SUBRESOURCES_OPTION
	)
	if nodes_value == null:
		return ""
	var nodes: Dictionary = nodes_value

	for node_key: String in nodes:
		var node_settings: Variant = nodes[node_key]
		if node_settings is Dictionary and _has_retarget_settings(node_settings):
			return node_key
	return _find_skeleton_node_key_in_scene(file_path)


func _has_retarget_settings(node_settings: Dictionary) -> bool:
	for key: String in node_settings:
		if key.begins_with(RETARGET_KEY_PREFIX):
			return true
	return false


func _find_skeleton_node_key_in_scene(file_path: String) -> String:
	var packed_scene := load(file_path) as PackedScene
	if not packed_scene:
		push_error("MixaBridge: cannot load scene at " + file_path)
		return ""
	var root := packed_scene.instantiate()
	var skeleton := _find_skeleton(root)
	var node_key := ""
	if skeleton:
		node_key = NODE_KEY_PREFIX + String(root.get_path_to(skeleton))
	root.free()
	if node_key.is_empty():
		push_error("MixaBridge: no Skeleton3D found in " + file_path)
	return node_key


func _read_config_dictionary(
	config: ConfigFile, section: String, key: String, source: String
) -> Variant:
	if not config.has_section_key(section, key):
		return {}
	var value: Variant = config.get_value(section, key)
	if value is Dictionary:
		return value
	push_error(
		"MixaBridge: " + source + " has a non-dictionary '" + key + "' option"
	)
	return null


func _read_nested_dictionary(
	parent: Dictionary, key: String, source: String, parent_name: String
) -> Variant:
	if not parent.has(key):
		return {}
	var value: Variant = parent[key]
	if value is Dictionary:
		return value
	push_error(
		"MixaBridge: " + source + " has a non-dictionary '"
		+ parent_name + "/" + key + "' option"
	)
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child: Node in node.get_children():
		var result := _find_skeleton(child)
		if result:
			return result
	return null
