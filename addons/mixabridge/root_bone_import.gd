@tool
extends EditorScenePostImport

const ROOT_BONE_NAME := "Root"
const HIPS_BONE_NAME := "Hips"
const MIXAMO_PREFIXES: Array[String] = ["mixamorig:", "mixamorig_"]


func _post_import(scene: Node) -> Object:
	var skeleton := _find_skeleton(scene)
	if not skeleton:
		return scene
	if skeleton.find_bone(ROOT_BONE_NAME) != -1:
		return scene
	var hips_idx := _find_hips_bone(skeleton)
	if hips_idx == -1:
		return scene
	var hips_name := String(skeleton.get_bone_name(hips_idx))

	_rebuild_skeleton_with_root(skeleton)
	_shift_indexed_skin_binds(scene, {})
	_add_root_motion_tracks(scene, skeleton, hips_name)
	return scene


func _rebuild_skeleton_with_root(skeleton: Skeleton3D) -> void:
	var bone_count := skeleton.get_bone_count()
	var names: Array[StringName] = []
	var parents: Array[int] = []
	var rests: Array[Transform3D] = []
	var poses: Array[Transform3D] = []
	var enabled: Array[bool] = []
	var metadata: Array[Dictionary] = []

	for bone_idx: int in bone_count:
		names.append(skeleton.get_bone_name(bone_idx))
		parents.append(skeleton.get_bone_parent(bone_idx))
		rests.append(skeleton.get_bone_rest(bone_idx))
		poses.append(skeleton.get_bone_pose(bone_idx))
		enabled.append(skeleton.is_bone_enabled(bone_idx))
		var bone_metadata := {}
		for meta_key: StringName in skeleton.get_bone_meta_list(bone_idx):
			bone_metadata[meta_key] = skeleton.get_bone_meta(bone_idx, meta_key)
		metadata.append(bone_metadata)

	skeleton.clear_bones()
	var root_idx := skeleton.add_bone(ROOT_BONE_NAME)
	skeleton.set_bone_rest(root_idx, Transform3D.IDENTITY)
	skeleton.set_bone_pose(root_idx, Transform3D.IDENTITY)

	for bone_idx: int in bone_count:
		var new_idx := skeleton.add_bone(names[bone_idx])
		var new_parent := root_idx
		if parents[bone_idx] != -1:
			new_parent = parents[bone_idx] + 1
		skeleton.set_bone_parent(new_idx, new_parent)
		skeleton.set_bone_rest(new_idx, rests[bone_idx])
		skeleton.set_bone_pose(new_idx, poses[bone_idx])
		skeleton.set_bone_enabled(new_idx, enabled[bone_idx])
		for meta_key: StringName in metadata[bone_idx]:
			skeleton.set_bone_meta(new_idx, meta_key, metadata[bone_idx][meta_key])


func _find_hips_bone(skeleton: Skeleton3D) -> int:
	var parentless_bones := skeleton.get_parentless_bones()
	if parentless_bones.is_empty():
		return -1
	for bone_idx: int in parentless_bones:
		var bone_name := String(skeleton.get_bone_name(bone_idx))
		for prefix: String in MIXAMO_PREFIXES:
			if bone_name.begins_with(prefix):
				bone_name = bone_name.substr(prefix.length())
		if bone_name == HIPS_BONE_NAME:
			return bone_idx
	return parentless_bones[0]


func _shift_indexed_skin_binds(node: Node, shifted_skins: Dictionary) -> void:
	if node is MeshInstance3D or node is ImporterMeshInstance3D:
		var skin := node.get("skin") as Skin
		if skin and not shifted_skins.has(skin.get_instance_id()):
			shifted_skins[skin.get_instance_id()] = true
			for bind_idx: int in skin.get_bind_count():
				var bind_bone := skin.get_bind_bone(bind_idx)
				if bind_bone >= 0:
					skin.set_bind_bone(bind_idx, bind_bone + 1)
	for child: Node in node.get_children():
		_shift_indexed_skin_binds(child, shifted_skins)


func _add_root_motion_tracks(
	scene: Node, skeleton: Skeleton3D, hips_name: String
) -> void:
	var hips_idx := skeleton.find_bone(hips_name)
	if hips_idx == -1:
		return
	var motion_scale := skeleton.get_motion_scale()
	var rest_origin := skeleton.get_bone_rest(hips_idx).origin
	var rest_baseline := Vector3(rest_origin.x, 0.0, rest_origin.z) / motion_scale

	for player: AnimationPlayer in _find_animation_players(scene):
		for library_name: StringName in player.get_animation_library_list():
			var library := player.get_animation_library(library_name)
			for anim_name: StringName in library.get_animation_list():
				_add_root_motion_track(
					library.get_animation(anim_name), hips_name, rest_baseline
				)


func _add_root_motion_track(
	anim: Animation, hips_name: String, rest_baseline: Vector3
) -> void:
	var hips_track := _find_bone_position_track(anim, hips_name)
	if hips_track == -1:
		return
	var hips_path := anim.track_get_path(hips_track)
	var node_path := String(hips_path.get_concatenated_names())
	if node_path.is_empty():
		return
	var root_path := NodePath(node_path + ":" + ROOT_BONE_NAME)
	if anim.find_track(root_path, Animation.TYPE_POSITION_3D) != -1:
		return

	var root_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(root_track, root_path)
	anim.track_set_interpolation_type(
		root_track, anim.track_get_interpolation_type(hips_track)
	)
	anim.track_set_interpolation_loop_wrap(
		root_track, anim.track_get_interpolation_loop_wrap(hips_track)
	)
	anim.track_set_imported(root_track, anim.track_is_imported(hips_track))

	var key_count := anim.track_get_key_count(hips_track)
	for key_idx: int in key_count:
		var key_time := anim.track_get_key_time(hips_track, key_idx)
		var hips_key: Vector3 = anim.track_get_key_value(hips_track, key_idx)
		var root_key := Vector3(
			hips_key.x - rest_baseline.x, 0.0, hips_key.z - rest_baseline.z
		)
		var root_key_idx := anim.position_track_insert_key(
			root_track, key_time, root_key
		)
		anim.track_set_key_transition(
			root_track, root_key_idx,
			anim.track_get_key_transition(hips_track, key_idx)
		)
		anim.track_set_key_value(
			hips_track, key_idx,
			Vector3(rest_baseline.x, hips_key.y, rest_baseline.z)
		)


func _find_bone_position_track(anim: Animation, bone_name: String) -> int:
	for track_idx: int in anim.get_track_count():
		if anim.track_get_type(track_idx) != Animation.TYPE_POSITION_3D:
			continue
		var path := anim.track_get_path(track_idx)
		if path.get_subname_count() != 1:
			continue
		if String(path.get_subname(0)) == bone_name:
			return track_idx
	return -1


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child: Node in node.get_children():
		var result := _find_skeleton(child)
		if result:
			return result
	return null


func _find_animation_players(node: Node) -> Array[AnimationPlayer]:
	var players: Array[AnimationPlayer] = []
	_collect_animation_players(node, players)
	return players


func _collect_animation_players(
	node: Node, players: Array[AnimationPlayer]
) -> void:
	if node is AnimationPlayer:
		players.append(node)
	for child: Node in node.get_children():
		_collect_animation_players(child, players)
