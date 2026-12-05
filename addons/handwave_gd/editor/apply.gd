@tool
extends RefCounted
## The editor's side of a promotion: operations on node paths, applied to the scene open in the editor as one undo
## action. cli/editor.py makes the operations from the edit cli/tscn.py would write into the file (ops_between), so
## nothing here knows a patch, a key or a pin: there is one promote engine, and it is in Python.
##
## All or nothing. run() checks every operation against the live scene first (the node is there, the value reads,
## the class exists) and only then registers them; one that fails changes nothing and names itself.
##
##   set     {node, prop, value | load | new, [world]}   one property; `world` is the node's world transform, and the
##                                                      local one is worked out through its live parents here
##   unset   {node, prop}                               the property's default again (a metadata entry leaves)
##   add     {parent, name, type | instance, props}     a new node, owned by the scene's root
##   remove  {node}                                     a node the scene owns, with what is under it
##   swap    {node, instance}                           another scene in an instance's place
##   env     {prop, value}                              the scene's own Environment
##
## `ur` is the editor's EditorUndoRedoManager, or a plain UndoRedo (apply_check.gd runs on one, with no editor):
## Apply.new().run(ur, root, ops).

var _root: Node
var _made := {}  # path -> Node: what this request adds or swaps in, before any of it is in the tree
var _under := {}  # path -> Node: the parent each of those goes under
var _steps: Array[Callable] = []  # each registers one operation's do and undo on `ur`


func run(ur: Object, root: Node, ops: Array, action := "handwave.gd: promote") -> Dictionary:
	## {ok, message, ops}. On a failure nothing was registered and nothing changed. One instance, one request.
	_root = root
	if root == null or ops.is_empty():
		return {"ok": false, "message": "no scene is open, or the request holds no operation", "ops": 0}
	for i in ops.size():
		var op: Variant = ops[i]
		var kind := String((op as Dictionary).get("op", "")) if op is Dictionary else ""
		var err := "it is not one of set, unset, add, remove, swap, env"
		if has_method("_plan_" + kind):
			err = call("_plan_" + kind, op)
		if err != "":
			for node: Node in _made.values():
				if not node.is_inside_tree():
					node.free()
			_steps.clear()  # each step holds this object: let go, or neither is ever freed
			return {"ok": false, "message": "operation %d (%s): %s" % [i + 1, kind if kind != "" else "?", err], "ops": 0}
	if ur.get_class() == "EditorUndoRedoManager":
		ur.call("create_action", action, UndoRedo.MERGE_DISABLE, _root)  # the scene's own history: its Ctrl+Z, its unsaved mark
	else:
		ur.call("create_action", action)
	for step in _steps:
		step.call(ur)
	ur.call("commit_action")
	_steps.clear()
	return {"ok": true, "message": "", "ops": ops.size()}


# --- what an operation names

func _node(path: String) -> Node:
	if _made.has(path):
		return _made[path]
	return _root if path in [".", ""] else _root.get_node_or_null(NodePath(path))


func _value(spec: Dictionary) -> Array:
	## [error, value] of a property's value: a resource to load, a new built-in resource, or the .tscn's own text.
	if spec.has("load"):
		var path := String(spec.load)
		var res: Resource = load(path) if ResourceLoader.exists(path) else null
		return ["no resource at %s" % path, null] if res == null else ["", res]
	if spec.has("new"):
		var want: Dictionary = spec["new"] if spec["new"] is Dictionary else {}
		var type := String(want.get("type", ""))
		if not (ClassDB.class_exists(type) and ClassDB.is_parent_class(type, "Resource") and ClassDB.can_instantiate(type)):
			return ["%s is no resource class" % type, null]
		var made: Resource = ClassDB.instantiate(type)
		for name: String in (want.get("props", {}) as Dictionary):
			var got := _value({"value": want.props[name]})
			if got[0] != "":
				return got
			made.set(name, got[1])
		return ["", made]
	if not spec.has("value"):
		return ["no value", null]
	var text := String(spec.value).strip_edges()
	for word: String in ["Object(", "Resource(", "SubResource(", "ExtResource("]:  # a value is data: nothing in it is loaded or built
		if text.contains(word):
			return ["%s is not a plain value" % text.left(60), null]
	var value: Variant = str_to_var(text)
	if value == null and text != "null":
		return ["%s is no value" % text.left(60), null]
	return ["", value]


func _local(node: Node, prop: String, world_text: String, parent: Node, value: Variant) -> Variant:
	## A `transform` or `position` that puts a 3D node at a world transform, through the parents it has in the editor
	## now (an unsaved move of one of them is in that). `parent` is where a new node goes; null: the node is in the tree.
	if not (node is Node3D) or not (prop in ["transform", "position"]):
		return value
	var world: Variant = str_to_var(world_text)
	if not (world is Transform3D):
		return value
	var up := Transform3D.IDENTITY
	if parent != null:
		if parent is Node3D and parent.is_inside_tree():
			up = (parent as Node3D).global_transform
		elif parent is Node3D:
			return value  # under a node this request adds: the file's local value is the answer
	elif node.is_inside_tree() and absf((node as Node3D).transform.basis.determinant()) > 1e-9:
		up = (node as Node3D).global_transform * (node as Node3D).transform.affine_inverse()
	else:
		return value
	if absf(up.basis.determinant()) < 1e-9:
		return value
	var local: Transform3D = up.affine_inverse() * (world as Transform3D)
	return local if prop == "transform" else local.origin


# --- the six operations: each returns "" or what is wrong, and adds one step

func _plan_set(op: Dictionary) -> String:
	var path := String(op.get("node", ""))
	var node := _node(path)
	if node == null:
		return "no node %s in the open scene (renamed, moved or removed there since it was saved?)" % path
	var prop := String(op.get("prop", ""))
	if not prop.begins_with("metadata/") and not (prop in node):
		return "%s (%s) has no property %s" % [path, node.get_class(), prop]
	var got := _value(op)
	if got[0] != "":
		return "%s of %s: %s" % [prop, path, got[0]]
	var value: Variant = _local(node, prop, String(op.get("world", "")), _under.get(path), got[1]) if op.has("world") else got[1]
	var old: Variant = node.get(prop)
	if _brought(path):
		_put(node, prop, value)
	else:
		_steps.append(func(ur: Object) -> void: _change(ur, node, prop, value, old))
	return ""


func _plan_unset(op: Dictionary) -> String:
	var path := String(op.get("node", ""))
	var node := _node(path)
	if node == null:
		return "no node %s in the open scene (renamed, moved or removed there since it was saved?)" % path
	var prop := String(op.get("prop", ""))
	if not prop.begins_with("metadata/") and not (prop in node):
		return ""  # nothing to take back
	# Limit: the class default, not the value an instanced scene gives its own node. They differ only where a
	# sub-scene hides or disables its own root; read the instance's SceneState if that is ever met.
	var value: Variant = null if prop.begins_with("metadata/") else ClassDB.class_get_property_default_value(node.get_class(), prop)
	var old: Variant = node.get(prop)
	if _brought(path):
		_put(node, prop, value)
	else:
		_steps.append(func(ur: Object) -> void: _change(ur, node, prop, value, old))
	return ""


func _plan_add(op: Dictionary) -> String:
	var parent_path := String(op.get("parent", "."))
	var parent := _node(parent_path)
	if parent == null:
		return "no node %s in the open scene to put it under" % parent_path
	var name := String(op.get("name", ""))
	var path := name if parent_path in [".", ""] else parent_path + "/" + name
	if name == "" or _node(path) != null:
		return "the open scene already has a node %s" % path if name != "" else "a new node needs a name"
	var node: Node
	if op.has("instance"):
		var packed := load(String(op.instance)) as PackedScene if ResourceLoader.exists(String(op.instance)) else null
		if packed == null:
			return "%s is no scene to instance" % op.instance
		node = packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	else:
		var type := String(op.get("type", ""))
		if not (ClassDB.class_exists(type) and ClassDB.is_parent_class(type, "Node") and ClassDB.can_instantiate(type)):
			return "%s is no node class" % type
		node = ClassDB.instantiate(type)
	node.name = name
	_made[path] = node
	_under[path] = parent
	for spec: Variant in op.get("props", []):
		var prop := String((spec as Dictionary).get("prop", "")) if spec is Dictionary else ""
		if prop == "" or (not prop.begins_with("metadata/") and not (prop in node)):
			return "%s (%s) has no property %s" % [path, node.get_class(), prop]
		var got := _value(spec)
		if got[0] != "":
			return "%s of %s: %s" % [prop, path, got[0]]
		node.set(prop, _local(node, prop, String(spec.get("world", "")), parent, got[1]) if (spec as Dictionary).has("world") else got[1])
	_steps.append(func(ur: Object) -> void:
		_method(ur, false, parent, &"add_child", [node, true])
		_method(ur, false, node, &"set_owner", [_root])
		ur.call("add_do_reference", node)
		_method(ur, true, parent, &"remove_child", [node]))
	return ""


func _plan_remove(op: Dictionary) -> String:
	var path := String(op.get("node", ""))
	var node := _node(path)
	if node == null:
		return "no node %s in the open scene (renamed, moved or removed there since it was saved?)" % path
	if node == _root:
		return "the scene's root cannot be deleted"
	if node.owner != _root and not _made.has(path):
		return "%s belongs to an instanced scene: delete it in that scene's own file" % path
	var parent := node.get_parent()
	var index := node.get_index()
	var owned := _owned(node)
	_steps.append(func(ur: Object) -> void:
		_method(ur, false, parent, &"remove_child", [node])
		_method(ur, true, self, &"_put_back", [parent, node, index, owned])
		ur.call("add_undo_reference", node))
	return ""


func _plan_swap(op: Dictionary) -> String:
	var path := String(op.get("node", ""))
	var node := _node(path)
	if node == null or node == _root:
		return "no node %s in the open scene to swap" % path
	if node.scene_file_path == "":
		return "%s is no scene instance: there is no asset to swap" % path
	if _root.is_editable_instance(node):
		return "%s has editable children: what they override cannot be carried to another scene. Swap it by hand" % path
	var packed := load(String(op.get("instance", ""))) as PackedScene if ResourceLoader.exists(String(op.get("instance", ""))) else null
	if packed == null:
		return "%s is no scene to instance" % op.get("instance", "")
	var fresh := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	fresh.name = node.name
	for prop: String in ["transform", "visible"]:  # where it stands and whether it shows; a line the file sets comes after, as a `set`
		if prop in node and prop in fresh and typeof(node.get(prop)) == typeof(fresh.get(prop)):
			fresh.set(prop, node.get(prop))
	for meta: StringName in node.get_meta_list():
		fresh.set_meta(meta, node.get_meta(meta))
	var kids := node.get_children().filter(func(kid: Node) -> bool: return kid.owner == _root)  # what this scene put under the instance
	var owned: Array = []
	for kid: Node in kids:
		owned += _owned(kid)
	var parent := node.get_parent()
	var index := node.get_index()
	_made[path] = fresh
	_under[path] = parent
	_steps.append(func(ur: Object) -> void:
		_method(ur, false, self, &"_trade", [parent, node, fresh, index, kids, owned])
		ur.call("add_do_reference", fresh)
		_method(ur, true, self, &"_trade", [parent, fresh, node, index, kids, owned])
		ur.call("add_undo_reference", node))
	return ""


func _plan_env(op: Dictionary) -> String:
	var env := _environment(_root)
	var prop := String(op.get("prop", ""))
	if env == null or not (prop in env):
		return "the open scene has no Environment of its own with a property %s" % prop
	var got := _value(op)
	if got[0] != "":
		return "%s of the Environment: %s" % [prop, got[0]]
	var old: Variant = env.get(prop)
	_steps.append(func(ur: Object) -> void:
		ur.call("add_do_property", env, prop, got[1])
		ur.call("add_undo_property", env, prop, old))
	return ""


func _brought(path: String) -> bool:
	## The node is one this request brings into the scene (an add, a swap's new instance) and is not in the tree yet:
	## a value for it is put on it now, and it comes and goes with it. As a step of its own, an undo would write it
	## on a node the step before had taken out of the tree again.
	return _made.has(path) and not (_made[path] as Node).is_inside_tree()


func _put(node: Node, prop: String, value: Variant) -> void:
	if prop.begins_with("metadata/"):
		node.set_meta(StringName(prop.trim_prefix("metadata/")), value)  # null takes the entry off
	else:
		node.set(prop, value)


func _change(ur: Object, node: Node, prop: String, value: Variant, old: Variant) -> void:
	## One property, there and back. A metadata entry goes through set_meta: null there takes the entry off the node,
	## where setting the property to null would leave an empty one behind.
	if prop.begins_with("metadata/"):
		_method(ur, false, node, &"set_meta", [StringName(prop.trim_prefix("metadata/")), value])
		_method(ur, true, node, &"set_meta", [StringName(prop.trim_prefix("metadata/")), old])
	else:
		ur.call("add_do_property", node, prop, value)
		ur.call("add_undo_property", node, prop, old)


func _method(ur: Object, undo: bool, object: Object, method: StringName, args: Array) -> void:
	## One method call for the do or the undo side. The editor's manager takes an object, a name and the arguments; a
	## plain UndoRedo takes a Callable.
	var add := "add_undo_method" if undo else "add_do_method"
	if ur.get_class() == "EditorUndoRedoManager":
		ur.callv(add, [object, method] + args)
	else:
		ur.call(add, Callable(object, method).bindv(args))


# --- what the undo history calls

func _owned(node: Node) -> Array:
	## The node and everything under it that the scene's root owns: a node taken out of the tree forgets its owner.
	var out: Array = [node] if node.owner == _root else []
	for kid: Node in node.get_children():
		out += _owned(kid)
	return out


func _put_back(parent: Node, node: Node, index: int, owned: Array) -> void:
	parent.add_child(node, true)
	parent.move_child(node, index)
	for n: Node in owned:
		n.owner = _root


func _trade(parent: Node, out: Node, into: Node, index: int, kids: Array, owned: Array) -> void:
	for kid: Node in kids:
		out.remove_child(kid)
	parent.remove_child(out)
	parent.add_child(into, true)
	parent.move_child(into, index)
	into.owner = _root
	for kid: Node in kids:
		into.add_child(kid, true)
	for n: Node in owned:
		n.owner = _root


func _environment(node: Node) -> Environment:
	## The first Environment, in tree order, that is the scene's own (built in, not a file of its own).
	var env: Variant = node.get("environment") if (node is WorldEnvironment or node is Camera3D) else null
	if env is Environment and ((env as Environment).resource_path == "" or (env as Environment).resource_path.contains("::")):
		return env
	for kid: Node in node.get_children():
		if kid.owner == _root:
			var found := _environment(kid)
			if found != null:
				return found
	return null
