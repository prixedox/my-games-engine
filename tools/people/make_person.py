# Generates one person with MPFB (MakeHuman for Blender) and exports it as a .glb skinned to
# the engine's 17-bone skeleton, standing in the engine's rest pose (arms and legs straight
# down), so BodyMesh can drive it with the same poses and motion capture as everyone else.
#
#   blender -b --factory-startup --python tools/people/make_person.py -- <out.gltf|out.glb> <spec.json> [library]
#
# A .gltf keeps its textures in a `textures` folder beside it, shared by every person written
# to that folder; a .glb embeds them, and Godot then extracts a copy of each on import.
#
# spec.json: {"macro": {...MPFB macro details...}, "skin": "<mhmat path or empty>",
#             "assets": ["<mhclo path>", ...], "proxy": "<proxy mhclo path or empty>"}
# Relative skin and asset paths are read from `library`, a folder holding the unpacked MakeHuman
# asset packs (makehuman_system_assets, hair01, shirts01, pants01, shoes01 from
# files.makehumancommunity.org/asset_packs/).
# Each asset's type (clothes, hair, eyes, eyebrows, eyelashes) is the name of the library folder
# two levels above its .mhclo, as in MakeHuman's asset packs: <library>/hair/short02/short02.mhclo.
# MakeHuman's base mesh, targets, rigs and the system asset packs are CC0.
import json
import os
import sys

import addon_utils
import bpy
from math import pi

from mathutils import Matrix, Vector

ENGINE_BONES = [
    "Pelvis", "Spine", "Chest", "Neck", "Head",
    "L_UpperArm", "L_Forearm", "L_Hand", "R_UpperArm", "R_Forearm", "R_Hand",
    "L_Thigh", "L_Shin", "L_Foot", "R_Thigh", "R_Shin", "R_Foot",
]
PARENT = {
    "Spine": "Pelvis", "Chest": "Spine", "Neck": "Chest", "Head": "Neck",
    "L_UpperArm": "Chest", "L_Forearm": "L_UpperArm", "L_Hand": "L_Forearm",
    "R_UpperArm": "Chest", "R_Forearm": "R_UpperArm", "R_Hand": "R_Forearm",
    "L_Thigh": "Pelvis", "L_Shin": "L_Thigh", "L_Foot": "L_Shin",
    "R_Thigh": "Pelvis", "R_Shin": "R_Thigh", "R_Foot": "R_Shin",
}
# Engine bone -> the game_engine rig bone whose head is its joint.
JOINT = {
    "Pelvis": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "Neck": "neck_01", "Head": "head",
    "L_UpperArm": "upperarm_l", "L_Forearm": "lowerarm_l", "L_Hand": "hand_l",
    "R_UpperArm": "upperarm_r", "R_Forearm": "lowerarm_r", "R_Hand": "hand_r",
    "L_Thigh": "thigh_l", "L_Shin": "calf_l", "L_Foot": "foot_l",
    "R_Thigh": "thigh_r", "R_Shin": "calf_r", "R_Foot": "foot_r",
}
# MakeHuman people face -Y in Blender (+Z in Godot); the engine's face -Z, so they turn round.
TURN = Matrix.Rotation(pi, 4, "Z")
# Longest texture side kept; MakeHuman ships 2048-4096 px maps, far more than a game body needs.
MAX_TEXTURE = 1024
# Bones posed to hang straight down before binding, as the engine's rest pose has them.
STRAIGHTEN = ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r",
              "thigh_l", "calf_l", "thigh_r", "calf_r"]

# Finger joint bends (radians, knuckle to tip) for a relaxed, loosely closed hand, and how much
# of each finger's spread from the middle finger to close: MakeHuman's rest hand is flat and
# spread, which looks stiff swinging at a walker's side. Fingers bake into the hand.
CURL = {"index": (0.5, 0.75, 0.5), "middle": (0.55, 0.8, 0.5), "ring": (0.6, 0.85, 0.5),
        "pinky": (0.65, 0.9, 0.5), "thumb": (0.15, 0.35, 0.3)}
CLOSE = {"index": 0.7, "ring": 0.7, "pinky": 0.6, "thumb": 0.7}


def engine_bone_for(group):
    """The engine bone a game_engine rig vertex group's weight goes to, or None."""
    side = "L_" if group.endswith("_l") else "R_" if group.endswith("_r") else ""
    base = group[:-2] if side else group
    if base in ("Root", "pelvis"):
        return "Pelvis"
    if base == "spine_01":
        return "Spine"
    if base in ("spine_02", "spine_03", "clavicle"):
        return "Chest"
    if base == "neck_01":
        return "Neck"
    if base == "head":
        return "Head"
    if base == "upperarm":
        return side + "UpperArm"
    if base == "lowerarm":
        return side + "Forearm"
    if base == "hand" or base.startswith(("thumb", "index", "middle", "ring", "pinky")):
        return side + "Hand"
    if base == "thigh":
        return side + "Thigh"
    if base == "calf":
        return side + "Shin"
    if base in ("foot", "ball"):
        return side + "Foot"
    return None


def fail(message):
    print("make_person: " + message, file=sys.stderr)
    sys.exit(1)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) not in (2, 3):
        fail("usage: -- <out.gltf|out.glb> <spec.json> [library]")
    out_path, spec_path = argv[:2]
    library = argv[2] if len(argv) == 3 else ""
    with open(spec_path) as f:
        spec = json.load(f)
    for key in ("skin", "proxy"):
        if spec.get(key):
            spec[key] = os.path.join(library, spec[key])
    spec["assets"] = [os.path.join(library, a) for a in spec.get("assets", [])]
    if spec.get("skin") and not os.path.isfile(spec["skin"]):
        fail("skin not found: " + spec["skin"])
    addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    macro = TargetService.get_default_macro_info_dict()
    macro.update({k: v for k, v in spec.get("macro", {}).items() if k != "race"})
    macro["race"].update(spec.get("macro", {}).get("race", {}))
    body = HumanService.create_human(macro_detail_dict=macro, scale=0.1)
    rig = HumanService.add_builtin_rig(body, "game_engine")
    if spec.get("proxy"):
        HumanService.add_mhclo_asset(spec["proxy"], body, asset_type="Proxymeshes", material_type="GAMEENGINE")
    if spec.get("skin"):
        HumanService.set_character_skin(spec["skin"], body, skin_type="GAMEENGINE")
    for asset in spec.get("assets", []):
        if not os.path.isfile(asset):
            fail("asset not found: " + asset)
        kind = os.path.basename(os.path.dirname(os.path.dirname(os.path.abspath(asset))))
        HumanService.add_mhclo_asset(asset, body, asset_type=kind.capitalize(), subdiv_levels=0,
                                     material_type="GAMEENGINE")

    straighten(rig)
    relax_hands(rig)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    joints = {name: TURN @ rig.matrix_world @ rig.pose.bones[src].head for name, src in JOINT.items()}
    for mesh in meshes:
        bake(mesh)
        mesh.data.transform(TURN @ mesh.matrix_world)
        mesh.matrix_world = Matrix.Identity(4)
    shrink_textures()
    bpy.data.objects.remove(rig)
    skeleton = build_skeleton(joints)
    for mesh in meshes:
        rebind(mesh, skeleton)
    export(out_path, skeleton, meshes)
    print("make_person: wrote %s (%d meshes, height %.2f m)" % (out_path, len(meshes), joints["Head"].z + 0.2))


def straighten(rig):
    """Swings each listed bone (parents first) until it points straight down."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    down = Vector((0, 0, -1))
    for name in STRAIGHTEN:
        pb = rig.pose.bones[name]
        bpy.context.view_layer.update()
        current = (pb.tail - pb.head).normalized()
        turn = current.rotation_difference(down)
        world = turn.to_matrix().to_4x4()
        head = pb.head.copy()
        pb.matrix = Matrix.Translation(head) @ world @ Matrix.Translation(-head) @ pb.matrix
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")


def palm_normal(rig, side):
    """Unit vector out of the palm: normal to the knuckle plane, on the thumb's side."""
    bones = rig.pose.bones
    hand = bones["hand_" + side].head
    n = (bones["index_01_" + side].head - hand).cross(bones["pinky_01_" + side].head - hand).normalized()
    return n if (bones["thumb_03_" + side].tail - hand).dot(n) > 0 else -n


def swing(pb, axis, angle):
    """Turns a pose bone (and so its children) by `angle` about world `axis` through its head."""
    head = pb.head.copy()
    pb.matrix = Matrix.Translation(head) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(-head) @ pb.matrix
    bpy.context.view_layer.update()


def relax_hands(rig):
    """Closes the fingers' spread toward the middle finger, then bends every joint toward the
    palm: MakeHuman's rest hand is flat and spread."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.context.view_layer.update()
    for side in ("l", "r"):
        middle = rig.pose.bones["middle_01_" + side]
        for finger, share in CLOSE.items():
            pb = rig.pose.bones["%s_01_%s" % (finger, side)]
            here = (pb.tail - pb.head).normalized()
            toward = (middle.tail - middle.head).normalized()
            axis = here.cross(toward)
            if axis.length > 1e-6:
                swing(pb, axis.normalized(), here.angle(toward) * share)
        for finger, bends in CURL.items():
            for joint, bend in enumerate(bends):
                pb = rig.pose.bones["%s_%02d_%s" % (finger, joint + 1, side)]
                n = palm_normal(rig, side)
                # Turning a bone about (its direction x palm normal) swings its tip toward the palm.
                swing(pb, (pb.tail - pb.head).normalized().cross(n), bend)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(mesh):
    """Applies shape keys and every modifier (helper mask, the posed rig) into the mesh."""
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = mesh
    mesh.select_set(True)
    if mesh.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for mod in list(mesh.modifiers):
        if mod.type == "SUBSURF":
            mesh.modifiers.remove(mod)
            continue
        bpy.ops.object.modifier_apply(modifier=mod.name)
    mesh.parent = None


def shrink_textures():
    for image in bpy.data.images:
        w, h = image.size
        if max(w, h) > MAX_TEXTURE:
            k = MAX_TEXTURE / max(w, h)
            image.scale(int(w * k), int(h * k))


def build_skeleton(joints):
    data = bpy.data.armatures.new("Skeleton")
    skeleton = bpy.data.objects.new("Skeleton", data)
    bpy.context.scene.collection.objects.link(skeleton)
    bpy.context.view_layer.objects.active = skeleton
    bpy.ops.object.mode_set(mode="EDIT")
    for name in ENGINE_BONES:
        bone = data.edit_bones.new(name)
        bone.head = joints[name]
        # Every bone points straight up with no roll, so its rest rotation in Godot is the
        # identity, as BodyMesh's poses expect; only the joint positions matter for skinning.
        bone.tail = joints[name] + Vector((0, 0, 0.08))
        bone.roll = 0.0
        if name in PARENT:
            bone.parent = data.edit_bones[PARENT[name]]
    bpy.ops.object.mode_set(mode="OBJECT")
    return skeleton


def rebind(mesh, skeleton):
    """Sums the rig's vertex groups into one group per engine bone and binds to the skeleton."""
    sums = {}
    by_index = {g.index: g.name for g in mesh.vertex_groups}
    for v in mesh.data.vertices:
        for g in v.groups:
            target = engine_bone_for(by_index[g.group])
            if target and g.weight > 0.0:
                sums.setdefault(target, {}).setdefault(v.index, 0.0)
                sums[target][v.index] += g.weight
    for g in list(mesh.vertex_groups):
        mesh.vertex_groups.remove(g)
    for name in ENGINE_BONES:
        group = mesh.vertex_groups.new(name=name)
        for index, weight in sums.get(name, {}).items():
            group.add([index], min(weight, 1.0), "REPLACE")
    mod = mesh.modifiers.new("Skeleton", "ARMATURE")
    mod.object = skeleton
    mesh.parent = skeleton


def export(out_path, skeleton, meshes):
    bpy.ops.object.select_all(action="DESELECT")
    skeleton.select_set(True)
    for m in meshes:
        m.select_set(True)
    separate = out_path.endswith(".gltf")
    bpy.ops.export_scene.gltf(filepath=out_path, use_selection=True,
                              export_format="GLTF_SEPARATE" if separate else "GLB",
                              export_texture_dir="textures" if separate else "",
                              export_animations=False, export_skins=True, export_yup=True,
                              export_apply=False)


main()
