bl_info = {
    "name": "MBBL4K Basketball Anim Prep",
    "author": "MBBL4K Tools",
    "version": (0, 7, 0),
    "blender": (4, 0, 0),
    "location": "View3D > Sidebar (N) > MBBL4K Anim",
    "description": "60 FPS humanoid mannequin with fingers + 4-limb IK spawner, deform Ball_Bone handoff tools, timeline marker & FPS metadata GLB export",
    "category": "Animation",
}

import json
import math
import os
import re
import bpy
import bmesh
from bpy.props import (
    BoolProperty,
    EnumProperty,
    IntProperty,
    StringProperty,
)
from mathutils import Matrix, Quaternion, Vector


BALL_BONE_NAME = "Ball_Bone"
BALL_RADIUS = 0.121
BALL_FOLLOW_R_CON = "MBBL4K_Follow_R"
BALL_FOLLOW_L_CON = "MBBL4K_Follow_L"

RIGHT_HAND_CANDIDATES = ["RightHand", "hand.R", "mixamorig:RightHand", "DEF-hand.R"]
LEFT_HAND_CANDIDATES = ["LeftHand", "hand.L", "mixamorig:LeftHand", "DEF-hand.L"]

CLIP_PRESETS = {
    "IDLE_DRIBBLE": ("anim_idle_dribble", 48, True, (0, 24, 48)),
    "DRIBBLE_R": ("anim_dribble_r_loop", 40, True, (0, 20, 40)),
    "DRIBBLE_L": ("anim_dribble_l_loop", 40, True, (0, 20, 40)),
    "JUMPSHOT": ("anim_jumpshot_form", 60, False, (10, 24, 34, 52)),
    "LAYUP_RUNNING": ("anim_layup_running", 54, False, (10, 30, 44)),
    "LAYUP_STANDING": ("anim_layup_standing", 48, False, (8, 26, 40)),
    "LAYUP_FLOATER": ("anim_layup_floater", 46, False, (8, 22, 38)),
    "LAYUP_REVERSE": ("anim_layup_reverse", 58, False, (10, 34, 48)),
    "DUNK_RUNNING": ("anim_dunk_running", 60, False, (12, 36, 52)),
    "DUNK_STANDING": ("anim_dunk_standing", 50, False, (10, 28, 42)),
    "OFFBALL_IDLE": ("anim_offball_idle", 120, True, (0, 60, 120)),
    "OFFBALL_WALK": ("anim_offball_walk", 48, True, (0, 12, 24, 36)),
    "OFFBALL_RUN": ("anim_offball_run", 36, True, (0, 9, 18, 27)),
    "POST_STANCE": ("anim_post_stance", 90, True, (0, 45, 90)),
}

# Core Godot SkeletonProfileHumanoid bones (facing -Y, Z-up, ~1.92m tall)
CORE_HUMANOID_BONES = [
    # (name, parent, head, tail, limb_radius, color_tag)
    ("Hips", None, (0.0, 0.0, 1.00), (0.0, 0.0, 1.12), 0.13, "SHORTS"),
    ("Spine", "Hips", (0.0, 0.0, 1.12), (0.0, 0.0, 1.28), 0.13, "JERSEY"),
    ("Chest", "Spine", (0.0, 0.0, 1.28), (0.0, 0.0, 1.46), 0.15, "JERSEY"),
    ("UpperChest", "Chest", (0.0, 0.0, 1.46), (0.0, 0.0, 1.58), 0.14, "JERSEY"),
    ("Neck", "UpperChest", (0.0, 0.0, 1.58), (0.0, 0.0, 1.68), 0.055, "SKIN"),
    ("Head", "Neck", (0.0, 0.0, 1.68), (0.0, 0.0, 1.92), 0.11, "HEAD"),

    ("LeftShoulder", "UpperChest", (0.04, 0.0, 1.52), (0.19, 0.0, 1.52), 0.06, "JERSEY"),
    ("LeftUpperArm", "LeftShoulder", (0.19, 0.0, 1.52), (0.48, 0.03, 1.44), 0.055, "SKIN"),
    ("LeftLowerArm", "LeftUpperArm", (0.48, 0.03, 1.44), (0.74, 0.0, 1.36), 0.045, "SKIN"),
    ("LeftHand", "LeftLowerArm", (0.74, 0.0, 1.36), (0.84, 0.0, 1.33), 0.042, "PALM"),

    ("RightShoulder", "UpperChest", (-0.04, 0.0, 1.52), (-0.19, 0.0, 1.52), 0.06, "JERSEY"),
    ("RightUpperArm", "RightShoulder", (-0.19, 0.0, 1.52), (-0.48, 0.03, 1.44), 0.055, "SKIN"),
    ("RightLowerArm", "RightUpperArm", (-0.48, 0.03, 1.44), (-0.74, 0.0, 1.36), 0.045, "SKIN"),
    ("RightHand", "RightLowerArm", (-0.74, 0.0, 1.36), (-0.84, 0.0, 1.33), 0.042, "PALM"),

    ("LeftUpperLeg", "Hips", (0.11, 0.0, 1.00), (0.11, -0.03, 0.54), 0.08, "SHORTS"),
    ("LeftLowerLeg", "LeftUpperLeg", (0.11, -0.03, 0.54), (0.11, 0.0, 0.09), 0.055, "SKIN"),
    ("LeftFoot", "LeftLowerLeg", (0.11, 0.0, 0.09), (0.11, -0.19, 0.03), 0.05, "SHOE"),

    ("RightUpperLeg", "Hips", (-0.11, 0.0, 1.00), (-0.11, -0.03, 0.54), 0.08, "SHORTS"),
    ("RightLowerLeg", "RightUpperLeg", (-0.11, -0.03, 0.54), (-0.11, 0.0, 0.09), 0.055, "SKIN"),
    ("RightFoot", "RightLowerLeg", (-0.11, 0.0, 0.09), (-0.11, -0.19, 0.03), 0.05, "SHOE"),
]


def build_finger_bones():
    bones = []
    finger_specs = [
        ("Index", -0.030, (0.040, 0.026, 0.020), 0.010),
        ("Middle", -0.010, (0.044, 0.028, 0.022), 0.010),
        ("Ring", 0.010, (0.040, 0.026, 0.020), 0.0095),
        ("Little", 0.028, (0.032, 0.021, 0.017), 0.0085),
    ]
    seg_names = ("Proximal", "Intermediate", "Distal")

    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        hand = f"{side}Hand"
        f_dir = Vector((sign * 0.96, 0.0, -0.28)).normalized()

        # Thumb (Metacarpal -> Proximal -> Distal)
        t_pos = Vector((sign * 0.77, -0.034, 1.342))
        t_dir = Vector((sign * 0.55, -0.78, -0.28)).normalized()
        t_parent = hand
        for idx, (t_seg, t_len) in enumerate(
            (("Metacarpal", 0.036), ("Proximal", 0.030), ("Distal", 0.024))
        ):
            t_name = f"{side}Thumb{t_seg}"
            t_tail = t_pos + t_dir * t_len
            bones.append((t_name, t_parent, tuple(t_pos), tuple(t_tail), 0.0115 - idx * 0.0012, "FINGER"))
            t_pos = t_tail
            t_parent = t_name

        # Index, Middle, Ring, Little
        for fname, y_off, lengths, base_r in finger_specs:
            pos = Vector((sign * 0.84, y_off, 1.33))
            parent = hand
            for idx, (seg, length) in enumerate(zip(seg_names, lengths)):
                bname = f"{side}{fname}{seg}"
                tail = pos + f_dir * length
                bones.append((bname, parent, tuple(pos), tuple(tail), base_r - idx * 0.001, "FINGER"))
                pos = tail
                parent = bname

    return bones


HUMANOID_BONES = CORE_HUMANOID_BONES + build_finger_bones()


def _iter_action_fcurves(action):
    """Yield fcurves across Blender 4.x legacy actions and Blender 5.x layered actions."""
    if action is None:
        return
    if hasattr(action, "fcurves"):
        try:
            for fc in action.fcurves:
                yield fc
            return
        except AttributeError:
            pass
    for layer in getattr(action, "layers", ()):
        for strip in getattr(layer, "strips", ()):
            for bag in getattr(strip, "channelbags", ()):
                for fc in getattr(bag, "fcurves", ()):
                    yield fc


def get_or_create_material(name, rgba):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
        mat.diffuse_color = rgba
        if mat.use_nodes:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = rgba
                bsdf.inputs["Roughness"].default_value = 0.6
    return mat


def create_limb_mesh(name, head, tail, radius, color_tag="SKIN"):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    v_head = Vector(head)
    v_tail = Vector(tail)
    vec = v_tail - v_head
    length = max(vec.length, 0.005)
    mid = (v_head + v_tail) * 0.5

    if color_tag == "HEAD":
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=radius)
        scale = Matrix.Diagonal((0.92, 1.0, 1.15, 1.0))
        bmesh.ops.transform(bm, matrix=Matrix.Translation(mid) @ scale, verts=bm.verts)
    elif color_tag == "PALM":
        bmesh.ops.create_cube(bm, size=1.0)
        rot = vec.to_track_quat("Z", "Y").to_matrix().to_4x4()
        scale = Matrix.Diagonal((0.024, 0.082, length, 1.0))
        bmesh.ops.transform(bm, matrix=Matrix.Translation(mid) @ rot @ scale, verts=bm.verts)
    else:
        segs = 8 if color_tag == "FINGER" else 12
        bmesh.ops.create_cone(
            bm,
            cap_ends=True,
            cap_tris=False,
            segments=segs,
            radius1=radius,
            radius2=radius * 0.84,
            depth=length,
        )
        rot = vec.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=Matrix.Translation(mid) @ rot, verts=bm.verts)

    bm.to_mesh(mesh)
    bm.free()
    return bpy.data.objects.new(name, mesh)


def setup_4limb_ik(arm_obj):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones

    def make_ctrl(name, head, tail):
        b = eb.get(name) or eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.parent = None
        b.use_deform = False
        return b

    if "LeftLowerLeg" in eb:
        ankle = eb["LeftLowerLeg"].tail.copy()
        knee = eb["LeftLowerLeg"].head.copy()
        make_ctrl("IK_Foot_L", ankle, ankle + Vector((0.0, 0.16, 0.0)))
        make_ctrl("Pole_Knee_L", knee + Vector((0.0, -0.45, 0.0)), knee + Vector((0.0, -0.55, 0.0)))
    if "RightLowerLeg" in eb:
        ankle = eb["RightLowerLeg"].tail.copy()
        knee = eb["RightLowerLeg"].head.copy()
        make_ctrl("IK_Foot_R", ankle, ankle + Vector((0.0, 0.16, 0.0)))
        make_ctrl("Pole_Knee_R", knee + Vector((0.0, -0.45, 0.0)), knee + Vector((0.0, -0.55, 0.0)))

    if "LeftLowerArm" in eb:
        wrist = eb["LeftLowerArm"].tail.copy()
        elbow = eb["LeftLowerArm"].head.copy()
        make_ctrl("IK_Hand_L", wrist, wrist + Vector((0.12, 0.0, 0.0)))
        make_ctrl("Pole_Elbow_L", elbow + Vector((0.0, 0.45, 0.0)), elbow + Vector((0.0, 0.55, 0.0)))
    if "RightLowerArm" in eb:
        wrist = eb["RightLowerArm"].tail.copy()
        elbow = eb["RightLowerArm"].head.copy()
        make_ctrl("IK_Hand_R", wrist, wrist + Vector((-0.12, 0.0, 0.0)))
        make_ctrl("Pole_Elbow_R", elbow + Vector((0.0, 0.45, 0.0)), elbow + Vector((0.0, 0.55, 0.0)))

    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones

    def add_ik(bone_name, target_name, pole_name, pole_deg):
        if bone_name not in pb or target_name not in pb:
            return
        pbone = pb[bone_name]
        con = pbone.constraints.get("MBBL4K_IK") or pbone.constraints.new("IK")
        con.name = "MBBL4K_IK"
        con.target = arm_obj
        con.subtarget = target_name
        con.chain_count = 2
        if pole_name in pb:
            con.pole_target = arm_obj
            con.pole_subtarget = pole_name
            con.pole_angle = math.radians(pole_deg)

    add_ik("LeftLowerLeg", "IK_Foot_L", "Pole_Knee_L", -90.0)
    add_ik("RightLowerLeg", "IK_Foot_R", "Pole_Knee_R", -90.0)
    add_ik("LeftLowerArm", "IK_Hand_L", "Pole_Elbow_L", 90.0)
    add_ik("RightLowerArm", "IK_Hand_R", "Pole_Elbow_R", -90.0)


def get_target_armature(context):
    obj = context.active_object
    if obj and obj.type == "ARMATURE":
        return obj
    for selected in context.selected_objects:
        if selected.type == "ARMATURE":
            return selected
    return None


def find_bone_name(armature, candidates):
    if not armature:
        return None
    bones = armature.data.bones
    lower_map = {b.name.lower(): b.name for b in bones}
    for cand in candidates:
        if cand in bones:
            return cand
        if cand.lower() in lower_map:
            return lower_map[cand.lower()]
    return None


def setup_ball_bone(arm_obj, context):
    """Create/rebuild root deform Ball_Bone, bone-parent MBBL4K_Basketball, and add R/L hand CHILD_OF constraints."""
    prev_mode = context.mode
    if context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    context.view_layer.objects.active = arm_obj

    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_obj.data.edit_bones
    eb = edit_bones.get(BALL_BONE_NAME) or edit_bones.new(BALL_BONE_NAME)
    eb.head = Vector((-0.34, -0.34, 0.85))
    eb.tail = Vector((-0.34, -0.34, 0.97))
    eb.parent = None
    eb.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")

    ball_bone = arm_obj.data.bones[BALL_BONE_NAME]
    ball_mat = get_or_create_material("MBBL4K_Basketball", (0.85, 0.33, 0.06, 1.0))

    ball_obj = bpy.data.objects.get("MBBL4K_Basketball")
    if ball_obj is None:
        ball_mesh = bpy.data.meshes.new("MBBL4K_Ball_Mesh")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=BALL_RADIUS)
        bm.to_mesh(ball_mesh)
        bm.free()
        ball_obj = bpy.data.objects.new("MBBL4K_Basketball", ball_mesh)
        ball_obj.data.materials.append(ball_mat)
        context.collection.objects.link(ball_obj)
    elif ball_obj.type == "MESH" and not ball_obj.data.materials:
        ball_obj.data.materials.append(ball_mat)

    ball_obj.location = (0.0, 0.0, 0.0)
    ball_obj.rotation_euler = (0.0, 0.0, 0.0)
    ball_obj.scale = (1.0, 1.0, 1.0)
    ball_obj.parent = arm_obj
    ball_obj.parent_type = "BONE"
    ball_obj.parent_bone = BALL_BONE_NAME
    # Bone parenting places child origin at bone tail (+Y = length); shift back to bone head.
    ball_obj.matrix_parent_inverse = Matrix.Translation((0.0, -ball_bone.length, 0.0))

    bpy.ops.object.mode_set(mode="POSE")
    pbone = arm_obj.pose.bones[BALL_BONE_NAME]
    pbone.rotation_mode = "QUATERNION"
    ball_rest_mat = ball_bone.matrix_local.copy()

    def ensure_follow_con(con_name, candidates):
        hand_name = find_bone_name(arm_obj, candidates)
        if not hand_name:
            return None
        con = pbone.constraints.get(con_name) or pbone.constraints.new(type="CHILD_OF")
        con.name = con_name
        con.target = arm_obj
        con.subtarget = hand_name
        con.influence = 0.0
        hand_bone = arm_obj.data.bones[hand_name]
        # Set inverse_matrix once so zero local offset seats Ball_Bone at the palm midpoint.
        con.inverse_matrix = Matrix.Translation((0.0, hand_bone.length * 0.55, 0.0)) @ ball_rest_mat.inverted()
        return hand_name

    r_name = ensure_follow_con(BALL_FOLLOW_R_CON, RIGHT_HAND_CANDIDATES)
    l_name = ensure_follow_con(BALL_FOLLOW_L_CON, LEFT_HAND_CANDIDATES)
    context.view_layer.update()

    if prev_mode == "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    return r_name, l_name


def _key_pbone_transform(pbone, frame):
    pbone.keyframe_insert(data_path="location", frame=frame)
    if pbone.rotation_mode == "QUATERNION":
        pbone.keyframe_insert(data_path="rotation_quaternion", frame=frame)
    else:
        pbone.keyframe_insert(data_path="rotation_euler", frame=frame)


def _get_active_hand_name(arm, props):
    candidates = RIGHT_HAND_CANDIDATES if props.ball_hand == "RIGHT" else LEFT_HAND_CANDIDATES
    return find_bone_name(arm, candidates)


def _collect_armature_markers(arm, scene):
    """Collect pose_markers across active action + NLA strips as clip_name -> marker -> [seconds]."""
    actions = []
    seen = set()
    anim_data = arm.animation_data
    if anim_data:
        if anim_data.action and anim_data.action.name not in seen:
            actions.append(anim_data.action)
            seen.add(anim_data.action.name)
        for track in anim_data.nla_tracks:
            for strip in track.strips:
                act = strip.action
                if act and act.name not in seen:
                    actions.append(act)
                    seen.add(act.name)

    fps = float(scene.render.fps) / float(scene.render.fps_base or 1.0)
    if fps <= 0.0:
        fps = 60.0

    markers_payload = {}
    for act in actions:
        pose_markers = getattr(act, "pose_markers", ())
        if not pose_markers:
            continue
        f_start, f_end = act.frame_range
        base_start = float(f_start) if f_end > f_start else float(scene.frame_start)
        clip_map = {}
        for pm in pose_markers:
            raw_name = (pm.name or "").strip()
            if not raw_name:
                continue
            clean_name = re.sub(r"\.\d{3}$", "", raw_name)
            t_sec = round(max(0.0, (float(pm.frame) - base_start) / fps), 5)
            clip_map.setdefault(clean_name, []).append(t_sec)
        for mname, times in clip_map.items():
            clip_map[mname] = sorted(set(times))
        if clip_map:
            markers_payload[act.name] = clip_map
    return markers_payload


def ensure_action(armature, name, frame_end, use_cyclic=True, fps=60):
    if armature.animation_data is None:
        armature.animation_data_create()

    action = bpy.data.actions.get(name)
    if action is None:
        action = bpy.data.actions.new(name=name)

    armature.animation_data.action = action
    scene = bpy.context.scene
    scene.render.fps = max(1, int(fps))
    scene.render.fps_base = 1.0
    scene.frame_start = 1
    scene.frame_end = max(2, frame_end)
    scene.frame_current = 1

    for fcurve in _iter_action_fcurves(action):
        has_cycles = any(m.type == "CYCLES" for m in fcurve.modifiers)
        if use_cyclic and not has_cycles:
            mod = fcurve.modifiers.new(type="CYCLES")
            mod.mode_before = "REPEAT"
            mod.mode_after = "REPEAT"
        elif not use_cyclic:
            for mod in list(fcurve.modifiers):
                if mod.type == "CYCLES":
                    fcurve.modifiers.remove(mod)
    return action


def add_or_move_marker(action, name, frame):
    marker = action.pose_markers.get(name)
    if marker is None:
        marker = action.pose_markers.new(name)
    marker.frame = frame
    return marker


class MBBL4K_AnimProps(bpy.types.PropertyGroup):
    clip_preset: EnumProperty(
        name="Clip Type",
        items=[
            ("IDLE_DRIBBLE", "Idle Dribble", "Stationary ball-handling idle"),
            ("DRIBBLE_R", "Dribble Loop (R)", "Right-hand dribble cycle"),
            ("DRIBBLE_L", "Dribble Loop (L)", "Left-hand dribble cycle"),
            ("JUMPSHOT", "Jumpshot Form", "Gather, elevation, release, follow-through"),
            ("LAYUP_RUNNING", "Running Layup", "Driving finger roll / scoop layup (auto-mirrored L/R)"),
            ("LAYUP_STANDING", "Standing Layup", "Close-range standing finish (auto-mirrored L/R)"),
            ("LAYUP_FLOATER", "Floater / Runner", "Paint-lane high-arc floater (auto-mirrored L/R)"),
            ("LAYUP_REVERSE", "Reverse Layup", "Baseline reverse finish (auto-mirrored L/R)"),
            ("DUNK_RUNNING", "Running Dunk", "Driving dunk with RT Turbo (auto-mirrored L/R)"),
            ("DUNK_STANDING", "Standing Dunk", "Close-range standing slam with RT Turbo"),
            ("OFFBALL_IDLE", "Offball Idle", "Ready stance without ball"),
            ("OFFBALL_WALK", "Offball Walk", "Jog/walk cut cycle"),
            ("OFFBALL_RUN", "Offball Run", "Sprint / slash cycle"),
            ("POST_STANCE", "Post Up", "Low-post seal & contact stance"),
        ],
        default="JUMPSHOT",
    )
    clip_name_override: StringProperty(
        name="Action Name",
        default="",
        description="Optional custom action name; leave blank to use preset name",
    )
    target_fps: IntProperty(
        name="Target FPS",
        default=60,
        min=12,
        max=120,
        description="Authoring and export FPS (60 FPS means 60 frames = 1.0s, 120 frames = 2.0s)",
    )
    frame_end: IntProperty(
        name="Length (Frames)",
        default=60,
        min=4,
        max=600,
    )
    loop_clip: BoolProperty(
        name="Looping",
        default=False,
    )
    ball_hand: EnumProperty(
        name="Ball Hand",
        items=[
            ("RIGHT", "Right Hand", "Target RightHand"),
            ("LEFT", "Left Hand", "Target LeftHand"),
        ],
        default="RIGHT",
    )
    export_path: StringProperty(
        name="Export GLB",
        subtype="FILE_PATH",
        default="//exports/mbbl4k_anim.glb",
    )
    push_to_nla: BoolProperty(
        name="Push to NLA on Export",
        default=True,
    )


class MBBL4K_OT_SpawnHumanoidRig(bpy.types.Operator):
    bl_idname = "mbbl4k.spawn_humanoid_rig"
    bl_label = "Spawn Basketball Mannequin + IK"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        if context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")

        props = context.scene.mbbl4k_anim
        context.scene.render.fps = max(1, int(props.target_fps))
        context.scene.render.fps_base = 1.0

        arm_data = bpy.data.armatures.new("MBBL4K_Humanoid_Data")
        arm_obj = bpy.data.objects.new("MBBL4K_Humanoid", arm_data)
        context.collection.objects.link(arm_obj)
        arm_obj.show_in_front = True
        arm_data.display_type = "OCTAHEDRAL"

        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        context.view_layer.objects.active = arm_obj

        bpy.ops.object.mode_set(mode="EDIT")
        edit_bones = arm_data.edit_bones
        created = {}
        for name, parent_name, head, tail, _, color_tag in HUMANOID_BONES:
            eb = edit_bones.new(name)
            eb.head = Vector(head)
            eb.tail = Vector(tail)
            eb.use_deform = True
            if color_tag == "FINGER":
                eb.align_roll(Vector((0.0, 0.0, 1.0)))
            if parent_name and parent_name in created:
                eb.parent = created[parent_name]
            created[name] = eb
        bpy.ops.object.mode_set(mode="OBJECT")

        skin_mat = get_or_create_material("MBBL4K_Skin", (0.76, 0.56, 0.42, 1.0))
        mats = {
            "SKIN": skin_mat,
            "HEAD": skin_mat,
            "PALM": skin_mat,
            "FINGER": skin_mat,
            "JERSEY": get_or_create_material("MBBL4K_Jersey", (0.09, 0.19, 0.42, 1.0)),
            "SHORTS": get_or_create_material("MBBL4K_Shorts", (0.14, 0.16, 0.22, 1.0)),
            "SHOE": get_or_create_material("MBBL4K_Shoe", (0.90, 0.35, 0.12, 1.0)),
        }

        for name, _, head, tail, radius, color_tag in HUMANOID_BONES:
            limb = create_limb_mesh(f"Mannequin_{name}", head, tail, radius, color_tag=color_tag)
            limb.data.materials.append(mats[color_tag])
            context.collection.objects.link(limb)

            bone = arm_data.bones[name]
            parent_mat = arm_obj.matrix_world @ bone.matrix_local @ Matrix.Translation((0.0, bone.length, 0.0))
            limb.parent = arm_obj
            limb.parent_type = "BONE"
            limb.parent_bone = name
            limb.matrix_parent_inverse = parent_mat.inverted()

        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        context.view_layer.objects.active = arm_obj
        setup_4limb_ik(arm_obj)
        setup_ball_bone(arm_obj, context)

        self.report({"INFO"}, f"Spawned MBBL4K_Humanoid (Fingers + 4-Limb IK + Ball_Bone) at {int(props.target_fps)} FPS!")
        return {"FINISHED"}


class MBBL4K_OT_SetupIK(bpy.types.Operator):
    bl_idname = "mbbl4k.setup_ik"
    bl_label = "Add / Rebuild 4-Limb IK"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first.")
            return {"CANCELLED"}
        setup_4limb_ik(arm)
        self.report({"INFO"}, "4-Limb IK added! Grab IK_Foot_L/R or IK_Hand_L/R with G.")
        return {"FINISHED"}


class MBBL4K_OT_AddBallBone(bpy.types.Operator):
    bl_idname = "mbbl4k.add_ball_bone"
    bl_label = "Add / Rebuild Ball Bone"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first.")
            return {"CANCELLED"}
        r_name, l_name = setup_ball_bone(arm, context)
        self.report(
            {"INFO"},
            f"Ball_Bone ready! (Follow R: {r_name or 'missing'}, Follow L: {l_name or 'missing'})",
        )
        return {"FINISHED"}


class MBBL4K_OT_BallMode(bpy.types.Operator):
    bl_idname = "mbbl4k.ball_mode"
    bl_label = "Switch Ball Follow Mode"
    bl_options = {"REGISTER", "UNDO"}

    mode: EnumProperty(
        name="Ball Mode",
        items=[
            ("HAND_R", "Follow R", "Attach Ball_Bone to RightHand"),
            ("HAND_L", "Follow L", "Attach Ball_Bone to LeftHand"),
            ("FREE", "Free", "Free Ball_Bone in world space for bounces/shots"),
        ],
        default="FREE",
    )

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm or BALL_BONE_NAME not in arm.data.bones:
            self.report({"ERROR"}, "Click 'Add / Rebuild Ball Bone' on this Armature first.")
            return {"CANCELLED"}

        if context.mode != "POSE":
            bpy.ops.object.mode_set(mode="POSE")

        pbone = arm.pose.bones[BALL_BONE_NAME]
        con_r = pbone.constraints.get(BALL_FOLLOW_R_CON)
        con_l = pbone.constraints.get(BALL_FOLLOW_L_CON)
        frame = context.scene.frame_current
        visual_mat = pbone.matrix.copy()

        if con_r:
            con_r.influence = 1.0 if self.mode == "HAND_R" else 0.0
            con_r.keyframe_insert(data_path="influence", frame=frame)
        if con_l:
            con_l.influence = 1.0 if self.mode == "HAND_L" else 0.0
            con_l.keyframe_insert(data_path="influence", frame=frame)

        context.view_layer.update()

        if self.mode == "FREE":
            pbone.matrix = visual_mat
        else:
            active_con = con_r if self.mode == "HAND_R" else con_l
            if active_con and active_con.subtarget in arm.pose.bones:
                parent_xform = arm.pose.bones[active_con.subtarget].matrix @ active_con.inverse_matrix
                if abs(parent_xform.determinant()) > 1e-6:
                    pbone.matrix = parent_xform.inverted() @ visual_mat
                else:
                    pbone.location = (0.0, 0.0, 0.0)
                    pbone.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            else:
                pbone.location = (0.0, 0.0, 0.0)
                pbone.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)

        context.view_layer.update()
        _key_pbone_transform(pbone, frame)
        self.report({"INFO"}, f"Ball_Bone -> {self.mode} (keyed @ frame {frame})")
        return {"FINISHED"}


class MBBL4K_OT_SnapBallToHand(bpy.types.Operator):
    bl_idname = "mbbl4k.snap_ball_to_hand"
    bl_label = "Snap to Hand"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm or BALL_BONE_NAME not in arm.data.bones:
            self.report({"ERROR"}, "Click 'Add / Rebuild Ball Bone' on this Armature first.")
            return {"CANCELLED"}

        if context.mode != "POSE":
            bpy.ops.object.mode_set(mode="POSE")

        props = context.scene.mbbl4k_anim
        hand_name = _get_active_hand_name(arm, props)
        if not hand_name or hand_name not in arm.pose.bones:
            self.report({"ERROR"}, f"{props.ball_hand.title()} hand bone not found on rig.")
            return {"CANCELLED"}

        pbone = arm.pose.bones[BALL_BONE_NAME]
        hand_pbone = arm.pose.bones[hand_name]
        palm_world = arm.matrix_world @ hand_pbone.head.lerp(hand_pbone.tail, 0.55)
        target_world_pos = palm_world + Vector((0.0, 0.0, -BALL_RADIUS * 0.72))
        target_arm_pos = arm.matrix_world.inverted() @ target_world_pos

        rot_mat = pbone.matrix.to_3x3().to_4x4()
        desired_arm_mat = Matrix.Translation(target_arm_pos) @ rot_mat

        con_r = pbone.constraints.get(BALL_FOLLOW_R_CON)
        con_l = pbone.constraints.get(BALL_FOLLOW_L_CON)
        active_con = None
        if con_r and con_r.influence > 0.5 and con_r.subtarget in arm.pose.bones:
            active_con = con_r
        elif con_l and con_l.influence > 0.5 and con_l.subtarget in arm.pose.bones:
            active_con = con_l

        if active_con:
            parent_xform = arm.pose.bones[active_con.subtarget].matrix @ active_con.inverse_matrix
            if abs(parent_xform.determinant()) > 1e-6:
                pbone.matrix = parent_xform.inverted() @ desired_arm_mat
            else:
                pbone.matrix = desired_arm_mat
        else:
            pbone.matrix = desired_arm_mat

        frame = context.scene.frame_current
        context.view_layer.update()
        _key_pbone_transform(pbone, frame)
        self.report({"INFO"}, f"Snapped Ball_Bone under {hand_name} @ frame {frame}")
        return {"FINISHED"}


class MBBL4K_OT_SnapBallToFloor(bpy.types.Operator):
    bl_idname = "mbbl4k.snap_ball_to_floor"
    bl_label = "Floor + Bounce"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm or BALL_BONE_NAME not in arm.data.bones:
            self.report({"ERROR"}, "Click 'Add / Rebuild Ball Bone' on this Armature first.")
            return {"CANCELLED"}

        if context.mode != "POSE":
            bpy.ops.object.mode_set(mode="POSE")

        pbone = arm.pose.bones[BALL_BONE_NAME]
        frame = context.scene.frame_current
        con_r = pbone.constraints.get(BALL_FOLLOW_R_CON)
        con_l = pbone.constraints.get(BALL_FOLLOW_L_CON)
        if con_r:
            con_r.influence = 0.0
            con_r.keyframe_insert(data_path="influence", frame=frame)
        if con_l:
            con_l.influence = 0.0
            con_l.keyframe_insert(data_path="influence", frame=frame)

        context.view_layer.update()

        props = context.scene.mbbl4k_anim
        hand_name = _get_active_hand_name(arm, props)
        if hand_name and hand_name in arm.pose.bones:
            ref_world = arm.matrix_world @ arm.pose.bones[hand_name].head.lerp(
                arm.pose.bones[hand_name].tail, 0.55
            )
        else:
            ref_world = arm.matrix_world @ pbone.matrix.to_translation()

        target_world = Vector((ref_world.x, ref_world.y, BALL_RADIUS))
        arm_pos = arm.matrix_world.inverted() @ target_world
        rot_mat = pbone.matrix.to_3x3().to_4x4()
        pbone.matrix = Matrix.Translation(arm_pos) @ rot_mat

        context.view_layer.update()
        _key_pbone_transform(pbone, frame)

        stamped = False
        if arm.animation_data and arm.animation_data.action:
            add_or_move_marker(arm.animation_data.action, "bounce_low", frame)
            stamped = True

        msg = f"Ball_Bone -> Floor (Z={BALL_RADIUS}m) @ frame {frame}"
        if stamped:
            msg += " + bounce_low marker"
        self.report({"INFO"}, msg)
        return {"FINISHED"}


class MBBL4K_OT_PoseFingers(bpy.types.Operator):
    bl_idname = "mbbl4k.pose_fingers"
    bl_label = "Pose Fingers"
    bl_options = {"REGISTER", "UNDO"}

    curl_deg: IntProperty(default=25)

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first.")
            return {"CANCELLED"}

        if context.mode != "POSE":
            bpy.ops.object.mode_set(mode="POSE")

        side = "Right" if context.scene.mbbl4k_anim.ball_hand == "RIGHT" else "Left"
        pb = arm.pose.bones
        angle_rad = math.radians(-self.curl_deg)
        thumb_rad = math.radians(-self.curl_deg * 0.6)

        count = 0
        for bname, pbone in pb.items():
            if not bname.startswith(side):
                continue
            if any(f in bname for f in ("Index", "Middle", "Ring", "Little")):
                pbone.rotation_quaternion = Quaternion((1.0, 0.0, 0.0), angle_rad)
                count += 1
            elif "Thumb" in bname:
                pbone.rotation_quaternion = Quaternion((1.0, 0.0, 0.0), thumb_rad)
                count += 1

        if count == 0:
            self.report({"WARNING"}, f"No {side} finger bones found on this rig.")
            return {"CANCELLED"}

        self.report({"INFO"}, f"Posed {side} fingers ({self.curl_deg}° curl).")
        return {"FINISHED"}


class MBBL4K_OT_CreateClip(bpy.types.Operator):
    bl_idname = "mbbl4k.create_clip"
    bl_label = "Create / Switch Clip"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first (or click Spawn Basketball Mannequin + IK).")
            return {"CANCELLED"}

        props = context.scene.mbbl4k_anim
        default_name, default_len, default_loop, key_frames = CLIP_PRESETS[props.clip_preset]
        name = props.clip_name_override.strip() or default_name
        length = props.frame_end if props.clip_name_override.strip() else default_len
        looping = props.loop_clip if props.clip_name_override.strip() else default_loop

        action = ensure_action(arm, name, length, looping, fps=props.target_fps)

        if props.clip_preset in {"IDLE_DRIBBLE", "DRIBBLE_R", "DRIBBLE_L"}:
            add_or_move_marker(action, "bounce_low", max(1, length // 2))
            add_or_move_marker(action, "hand_peak", 1)
        elif props.clip_preset == "JUMPSHOT":
            scale_f = float(length) / float(max(1, default_len))
            add_or_move_marker(action, "gather", max(1, int(round(key_frames[0] * scale_f))))
            add_or_move_marker(action, "set_point", max(1, int(round(key_frames[1] * scale_f))))
            add_or_move_marker(action, "release", max(1, int(round(key_frames[2] * scale_f))))
            add_or_move_marker(action, "follow_through", max(1, int(round(key_frames[3] * scale_f))))
        elif props.clip_preset in {
            "LAYUP_RUNNING",
            "LAYUP_STANDING",
            "LAYUP_FLOATER",
            "LAYUP_REVERSE",
            "DUNK_RUNNING",
            "DUNK_STANDING",
        }:
            scale_f = float(length) / float(max(1, default_len))
            add_or_move_marker(action, "gather", max(1, int(round(key_frames[0] * scale_f))))
            add_or_move_marker(action, "release", max(1, int(round(key_frames[1] * scale_f))))
            add_or_move_marker(action, "follow_through", max(1, int(round(key_frames[2] * scale_f))))
        elif props.clip_preset in {"OFFBALL_WALK", "OFFBALL_RUN"}:
            add_or_move_marker(action, "plant_L", 1)
            add_or_move_marker(action, "plant_R", max(2, length // 2))

        self.report({"INFO"}, f"Active clip: {action.name} (1..{length} @ {int(props.target_fps)} FPS)")
        return {"FINISHED"}


class MBBL4K_OT_AddMarker(bpy.types.Operator):
    bl_idname = "mbbl4k.add_marker"
    bl_label = "Stamp Marker"
    bl_options = {"REGISTER", "UNDO"}

    marker_name: StringProperty(default="release")

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm or not arm.animation_data or not arm.animation_data.action:
            self.report({"ERROR"}, "Armature needs an active Action.")
            return {"CANCELLED"}
        frame = context.scene.frame_current
        add_or_move_marker(arm.animation_data.action, self.marker_name, frame)
        self.report({"INFO"}, f"Marker '{self.marker_name}' @ frame {frame}")
        return {"FINISHED"}


class MBBL4K_OT_SetupBallSocket(bpy.types.Operator):
    bl_idname = "mbbl4k.setup_ball_socket"
    bl_label = "Setup Ball Socket (Legacy)"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first.")
            return {"CANCELLED"}

        props = context.scene.mbbl4k_anim
        bone_name = _get_active_hand_name(arm, props)
        if not bone_name:
            self.report({"WARNING"}, "Hand bone not found; socket created at Armature origin.")

        socket_name = "MBBL4K_Ball_Socket"
        socket = bpy.data.objects.get(socket_name)
        if socket is None:
            socket = bpy.data.objects.new(socket_name, None)
            socket.empty_display_type = "SPHERE"
            socket.empty_display_size = 0.12
            context.collection.objects.link(socket)

        constraint = socket.constraints.get("Hand_Attach")
        if constraint is None:
            constraint = socket.constraints.new(type="CHILD_OF")
            constraint.name = "Hand_Attach"

        constraint.target = arm
        constraint.subtarget = bone_name or ""

        anchor_name = "MBBL4K_Ball_FloorAnchor"
        if bpy.data.objects.get(anchor_name) is None:
            anchor = bpy.data.objects.new(anchor_name, None)
            anchor.empty_display_type = "PLAIN_AXES"
            anchor.empty_display_size = 0.2
            anchor.location = (0.0, 0.0, 0.12)
            context.collection.objects.link(anchor)

        self.report({"INFO"}, f"Ball socket bound to {bone_name or 'origin'}")
        return {"FINISHED"}


class MBBL4K_OT_MirrorPose(bpy.types.Operator):
    bl_idname = "mbbl4k.mirror_pose"
    bl_label = "Mirror Selected Pose"
    bl_options = {"REGISTER", "UNDO"}

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm or context.mode != "POSE":
            self.report({"ERROR"}, "Switch to Pose Mode on an Armature first.")
            return {"CANCELLED"}
        bpy.ops.pose.copy()
        bpy.ops.pose.paste(flipped=True)
        self.report({"INFO"}, "Mirrored selected pose across X.")
        return {"FINISHED"}


class MBBL4K_OT_ExportGLB(bpy.types.Operator):
    bl_idname = "mbbl4k.export_glb"
    bl_label = "Export GLB for Godot"

    def execute(self, context):
        arm = get_target_armature(context)
        if not arm:
            self.report({"ERROR"}, "Select an Armature first.")
            return {"CANCELLED"}

        props = context.scene.mbbl4k_anim
        filepath = bpy.path.abspath(props.export_path)
        if not filepath or (props.export_path.startswith("//") and not bpy.data.filepath):
            self.report({"ERROR"}, "Save your .blend file first or pick an absolute Export GLB path.")
            return {"CANCELLED"}

        os.makedirs(os.path.dirname(filepath), exist_ok=True)

        # Replace existing NLA track for this action instead of duplicating on every export.
        if props.push_to_nla and arm.animation_data and arm.animation_data.action:
            action = arm.animation_data.action
            existing_track = None
            for tr in arm.animation_data.nla_tracks:
                if tr.name == action.name or any(s.action == action for s in tr.strips):
                    existing_track = tr
                    break
            if existing_track is None:
                existing_track = arm.animation_data.nla_tracks.new()
                existing_track.name = action.name
            else:
                existing_track.name = action.name
                for strip in list(existing_track.strips):
                    existing_track.strips.remove(strip)
            existing_track.strips.new(action.name, int(action.frame_range[0]), action)

        # Sync scene FPS before collecting marker timestamps & exporting GLB metadata.
        export_fps = max(1, int(props.target_fps))
        context.scene.render.fps = export_fps
        context.scene.render.fps_base = 1.0
        arm["mbbl4k_export_fps"] = float(export_fps)

        # Serialize all pose_markers into armature extras so Godot reads exact timestamps.
        markers_payload = _collect_armature_markers(arm, context.scene)
        if markers_payload:
            arm["mbbl4k_markers_json"] = json.dumps(markers_payload)
        elif "mbbl4k_markers_json" in arm:
            del arm["mbbl4k_markers_json"]

        if context.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)

        socket = bpy.data.objects.get("MBBL4K_Ball_Socket")
        if socket:
            socket.select_set(True)

        context.view_layer.objects.active = arm

        desired_kwargs = {
            "filepath": filepath,
            "export_format": "GLB",
            "use_selection": True,
            "export_animations": True,
            "export_nla_strips": props.push_to_nla,
            "export_def_bones": True,
            "export_yup": True,
            "export_extras": True,
            "export_force_sampling": True,
        }
        supported_props = bpy.ops.export_scene.gltf.get_rna_type().properties
        export_kwargs = {k: v for k, v in desired_kwargs.items() if k in supported_props}
        bpy.ops.export_scene.gltf(**export_kwargs)

        marker_clips = len(markers_payload)
        self.report(
            {"INFO"},
            f"Exported GLB @ {export_fps} FPS (Deform Bones + {marker_clips} marked clip(s)) -> {filepath}",
        )
        return {"FINISHED"}


class MBBL4K_PT_AnimPanel(bpy.types.Panel):
    bl_label = "MBBL4K Anim Prep"
    bl_idname = "MBBL4K_PT_anim_panel"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "MBBL4K Anim"

    def draw(self, context):
        layout = self.layout
        props = context.scene.mbbl4k_anim
        arm = get_target_armature(context)

        box = layout.box()
        box.label(text=f"Rig: {arm.name if arm else 'None (Select Armature)'}", icon="ARMATURE_DATA")
        box.operator("mbbl4k.spawn_humanoid_rig", icon="OUTLINER_OB_ARMATURE")
        box.operator("mbbl4k.setup_ik", icon="CON_KINEMATIC")
        box.prop(props, "clip_preset")
        box.prop(props, "clip_name_override")
        box.prop(props, "target_fps")
        row = box.row(align=True)
        row.prop(props, "frame_end")
        row.prop(props, "loop_clip")
        box.operator("mbbl4k.create_clip", icon="ACTION")

        box = layout.box()
        box.label(text="Timeline Markers", icon="PMARKER_ACT")
        row = box.row(align=True)
        row.operator("mbbl4k.add_marker", text="Gather").marker_name = "gather"
        row.operator("mbbl4k.add_marker", text="Release").marker_name = "release"
        row = box.row(align=True)
        row.operator("mbbl4k.add_marker", text="Bounce").marker_name = "bounce_low"
        row.operator("mbbl4k.add_marker", text="Hand Peak").marker_name = "hand_peak"
        row = box.row(align=True)
        row.operator("mbbl4k.add_marker", text="Plant L/R").marker_name = "plant_swap"

        box = layout.box()
        box.label(text="Ball Handoff & Hand Pose", icon="SPHERE")
        box.operator("mbbl4k.add_ball_bone", icon="BONE_DATA")
        row = box.row(align=True)
        row.operator("mbbl4k.ball_mode", text="Follow R").mode = "HAND_R"
        row.operator("mbbl4k.ball_mode", text="Follow L").mode = "HAND_L"
        row.operator("mbbl4k.ball_mode", text="Free").mode = "FREE"
        row = box.row(align=True)
        row.operator("mbbl4k.snap_ball_to_hand", text="Snap to Hand", icon="HAND")
        row.operator("mbbl4k.snap_ball_to_floor", text="Floor + Bounce", icon="EMPTY_SINGLE_ARROW")
        box.prop(props, "ball_hand")
        row = box.row(align=True)
        row.operator("mbbl4k.pose_fingers", text="Open").curl_deg = 0
        row.operator("mbbl4k.pose_fingers", text="Relax").curl_deg = 22
        row.operator("mbbl4k.pose_fingers", text="Ball Grip").curl_deg = 38
        box.operator("mbbl4k.setup_ball_socket", icon="CONSTRAINT")
        box.operator("mbbl4k.mirror_pose", icon="MOD_MIRROR")

        box = layout.box()
        box.label(text="Godot Export", icon="EXPORT")
        box.prop(props, "export_path")
        box.prop(props, "push_to_nla")
        box.operator("mbbl4k.export_glb", icon="EXPORT")


CLASSES = (
    MBBL4K_AnimProps,
    MBBL4K_OT_SpawnHumanoidRig,
    MBBL4K_OT_SetupIK,
    MBBL4K_OT_AddBallBone,
    MBBL4K_OT_BallMode,
    MBBL4K_OT_SnapBallToHand,
    MBBL4K_OT_SnapBallToFloor,
    MBBL4K_OT_PoseFingers,
    MBBL4K_OT_CreateClip,
    MBBL4K_OT_AddMarker,
    MBBL4K_OT_SetupBallSocket,
    MBBL4K_OT_MirrorPose,
    MBBL4K_OT_ExportGLB,
    MBBL4K_PT_AnimPanel,
)


def register():
    for cls in CLASSES:
        bpy.utils.register_class(cls)
    bpy.types.Scene.mbbl4k_anim = bpy.props.PointerProperty(type=MBBL4K_AnimProps)


def unregister():
    del bpy.types.Scene.mbbl4k_anim
    for cls in reversed(CLASSES):
        bpy.utils.unregister_class(cls)


if __name__ == "__main__":
    register()
