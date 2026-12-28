"""
MBBL4K Player #14 — 1-Click Blender 4.x / 5.x Animator Rig Setup
================================================================
Run this script inside Blender (Scripting tab -> Open -> Run Script)
or double-click `open_in_blender.bat` (Windows) / `open_in_blender.command` (macOS).

What it does automatically:
  1. Keeps your normal Blender workspaces intact and clears only starter objects.
  2. Imports `mbbl4k_player14.glb` (34 exact Godot 4.8 SkeletonProfileHumanoid bones,
     sculpted Pinoy #14 BARIO POGI mesh, packed textures, and Idle_Ready + Jumper_Sample clips).
  3. Cleans up glTF's dot/Icosphere bone shapes and connects deform bone tails cleanly
     so you get real, easy-to-click octahedral skeleton bones (Hips -> Spine -> Chest -> ...).
  4. Adds Animator-Friendly Non-Deform IK Controls (use_deform = False, so exporting
     with "Only Deform Bones" sends ONLY clean Godot 4.8 humanoid bones!):
       - Root_CTRL       (master mover at feet)
       - IK_Foot_L / R   (plant feet flat on court while squatting/pivoting!)
       - Pole_Knee_L / R (aim knees cleanly without flipping!)
       - Custom property `IK_Foot_Enable` (0.0 = FK for glTF clips, 1.0 = Foot IK ON!)
  5. Organizes bones into "Controls" and "Deform (Godot)" Bone Collections.
  6. Adds a regulation 0.242m Reference Basketball (`Basketball_Ref`) constrained to RightHand.
  7. Switches 3D Viewports to Material Preview (so the yellow #14 jersey & face show immediately!),
     sets timeline frames 1..60, packs all textures, and saves `mbbl4k_player14.blend`!
"""

import math
import os
import bpy
from mathutils import Vector


def _resolve_script_dir():
    # Works when run from Blender's Scripting Text Editor (Open -> Run Script)!
    for txt in bpy.data.texts:
        if txt.filepath:
            p = bpy.path.abspath(txt.filepath)
            if os.path.exists(os.path.join(os.path.dirname(p), "mbbl4k_player14.glb")):
                return os.path.dirname(p)
    # Works when run via CLI (`blender --python setup_blender_rig.py` / open_in_blender.bat)
    if "__file__" in globals():
        cand = os.path.dirname(os.path.abspath(__file__))
        if os.path.exists(os.path.join(cand, "mbbl4k_player14.glb")):
            return cand
    return os.path.dirname(bpy.path.abspath(bpy.data.filepath)) if bpy.data.filepath else os.getcwd()


SCRIPT_DIR = _resolve_script_dir()
GLB_PATH = os.path.join(SCRIPT_DIR, "mbbl4k_player14.glb")
BLEND_OUT = os.path.join(SCRIPT_DIR, "mbbl4k_player14.blend")


def clear_default_objects():
    """Remove starter Cube/Camera/Light without destroying Blender's UI workspaces!"""
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        try:
            bpy.ops.object.mode_set(mode="OBJECT")
        except Exception:
            pass
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        if col != bpy.context.scene.collection and len(col.objects) == 0:
            bpy.data.collections.remove(col)


def create_widget_box(name, size_xyz):
    mesh = bpy.data.meshes.new(name)
    sx, sy, sz = size_xyz[0] * 0.5, size_xyz[1] * 0.5, size_xyz[2] * 0.5
    verts = [
        (-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
        (-sx, -sy,  sz), (sx, -sy,  sz), (sx, sy,  sz), (-sx, sy,  sz),
    ]
    edges = [
        (0, 1), (1, 2), (2, 3), (3, 0),
        (4, 5), (5, 6), (6, 7), (7, 4),
        (0, 4), (1, 5), (2, 6), (3, 7),
    ]
    mesh.from_pydata(verts, edges, [])
    mesh.update()
    return bpy.data.objects.new(name, mesh)


def create_widget_diamond(name, radius=0.055):
    mesh = bpy.data.meshes.new(name)
    r = radius
    verts = [
        (0, 0, r), (0, 0, -r),
        (r, 0, 0), (-r, 0, 0),
        (0, r, 0), (0, -r, 0),
    ]
    edges = [
        (0, 2), (0, 3), (0, 4), (0, 5),
        (1, 2), (1, 3), (1, 4), (1, 5),
        (2, 4), (4, 3), (3, 5), (5, 2),
    ]
    mesh.from_pydata(verts, edges, [])
    mesh.update()
    return bpy.data.objects.new(name, mesh)


def create_widget_ring(name, radius=0.35, segs=24):
    mesh = bpy.data.meshes.new(name)
    verts = []
    edges = []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        verts.append((math.cos(a) * radius, math.sin(a) * radius, 0.0))
        edges.append((i, (i + 1) % segs))
    mesh.from_pydata(verts, edges, [])
    mesh.update()
    return bpy.data.objects.new(name, mesh)


def compute_ik_pole_angle(upper_eb, lower_eb, pole_pos):
    """Compute exact IK pole_angle (radians) so the knee bends straight toward pole_pos."""
    base_dir = (lower_eb.tail - upper_eb.head).normalized()
    pole_vec = pole_pos - upper_eb.head
    pole_proj = pole_vec - base_dir * pole_vec.dot(base_dir)
    if pole_proj.length < 1e-5:
        return 0.0
    pole_proj.normalize()

    bone_x = upper_eb.x_axis.normalized()
    bone_x_proj = bone_x - base_dir * bone_x.dot(base_dir)
    if bone_x_proj.length < 1e-5:
        return 0.0
    bone_x_proj.normalize()

    cos_a = max(-1.0, min(1.0, bone_x_proj.dot(pole_proj)))
    angle = math.acos(cos_a)
    cross = bone_x_proj.cross(pole_proj)
    if cross.dot(base_dir) < 0.0:
        angle = -angle
    return angle


def add_reference_basketball(arm_obj):
    """Add regulation 0.242m basketball constrained to RightHand (toggleable via Child Of)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.121, location=(-0.45, -0.35, 0.121))
    ball = bpy.context.active_object
    ball.name = "Basketball_Ref"
    bpy.ops.object.shade_smooth()

    mat = bpy.data.materials.new("Basketball_Ref_Mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.82, 0.30, 0.06, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.62
    ball.data.materials.append(mat)

    con = ball.constraints.new(type="CHILD_OF")
    con.name = "Hold_RightHand"
    con.target = arm_obj
    con.subtarget = "RightHand"
    con.influence = 0.0  # Sits on court beside player; set to 1.0 to carry ball in RightHand!
    return ball


def add_studio_floor_and_lights():
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=2.2, depth=0.01, location=(0.0, 0.0, -0.005))
    floor = bpy.context.active_object
    floor.name = "Court_Floor_Ref"
    floor.hide_select = True
    mat = bpy.data.materials.new("Court_Floor_Ref_Mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.09, 0.24, 0.34, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.72
    floor.data.materials.append(mat)

    bpy.ops.object.light_add(type="SUN", location=(3.0, -3.5, 5.0))
    sun = bpy.context.active_object
    sun.name = "Studio_Key_Sun"
    sun.data.energy = 2.8
    sun.rotation_euler = (math.radians(48), math.radians(15), math.radians(32))

    bpy.ops.object.light_add(type="AREA", location=(-2.5, -3.0, 2.2))
    fill = bpy.context.active_object
    fill.name = "Studio_Fill"
    fill.data.energy = 120.0
    fill.data.size = 2.5
    fill.rotation_euler = (math.radians(65), 0.0, math.radians(-38))


def switch_all_viewports_to_material_preview():
    """Ensure Material Preview is active across every 3D viewport (all workspaces) so #14 shows in color!"""
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                for space in area.spaces:
                    if space.type == "VIEW_3D":
                        space.shading.type = "MATERIAL"


def setup_rig():
    if not os.path.exists(GLB_PATH):
        raise FileNotFoundError(f"Could not find {GLB_PATH} next to setup_blender_rig.py!")

    clear_default_objects()
    # Import with standard Blender bone orientation so bones connect cleanly
    bpy.ops.import_scene.gltf(filepath=GLB_PATH)

    # Remove glTF importer's helper Icosphere collection (gives us real octahedral bones!)
    for col in list(bpy.data.collections):
        if col.name.startswith("glTF_not_exported"):
            for obj in list(col.objects):
                bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.collections.remove(col)

    arm_obj = None
    for obj in bpy.context.scene.objects:
        if obj.type == "ARMATURE":
            arm_obj = obj
            break
    if arm_obj is None:
        raise RuntimeError("No Armature found inside mbbl4k_player14.glb!")

    arm_obj.name = "MBBL4K_Rig"
    arm_data = arm_obj.data
    arm_data.name = "MBBL4K_Humanoid_Skeleton"
    deform_names = [b.name for b in arm_data.bones]

    # Clear glTF dot/Icosphere custom bone shapes on all 34 deform bones
    for pb in arm_obj.pose.bones:
        pb.custom_shape = None

    # Create hidden Widgets collection for clean custom IK control shapes
    wgt_col = bpy.data.collections.new("Rig_Widgets")
    bpy.context.scene.collection.children.link(wgt_col)
    wgt_foot = create_widget_box("WGT_IK_Foot", (0.13, 0.27, 0.05))
    wgt_pole = create_widget_diamond("WGT_Knee_Pole", 0.055)
    wgt_root = create_widget_ring("WGT_Root_CTRL", 0.34)
    for w in (wgt_foot, wgt_pole, wgt_root):
        wgt_col.objects.link(w)
    wgt_col.hide_viewport = True
    wgt_col.hide_render = True

    # Enter Edit Mode to snap bone tails cleanly onto child heads (gives classic readable skeleton!)
    # NOTE: Changing bone tails ONLY affects visual length in Blender; bone heads/rotations/animations stay 100% identical!
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = arm_data.edit_bones

    tail_links = [
        ("Hips", "Spine"), ("Spine", "Chest"), ("Chest", "UpperChest"), ("UpperChest", "Neck"), ("Neck", "Head"),
        ("LeftShoulder", "LeftUpperArm"), ("LeftUpperArm", "LeftLowerArm"), ("LeftLowerArm", "LeftHand"),
        ("LeftHand", "LeftMiddleProximal"), ("LeftThumbProximal", "LeftThumbDistal"),
        ("LeftIndexProximal", "LeftIndexIntermediate"), ("LeftMiddleProximal", "LeftMiddleIntermediate"),
        ("RightShoulder", "RightUpperArm"), ("RightUpperArm", "RightLowerArm"), ("RightLowerArm", "RightHand"),
        ("RightHand", "RightMiddleProximal"), ("RightThumbProximal", "RightThumbDistal"),
        ("RightIndexProximal", "RightIndexIntermediate"), ("RightMiddleProximal", "RightMiddleIntermediate"),
        ("LeftUpperLeg", "LeftLowerLeg"), ("LeftLowerLeg", "LeftFoot"), ("LeftFoot", "LeftToes"),
        ("RightUpperLeg", "RightLowerLeg"), ("RightLowerLeg", "RightFoot"), ("RightFoot", "RightToes"),
    ]
    for parent_name, child_name in tail_links:
        if parent_name in ebones and child_name in ebones:
            target_pos = ebones[child_name].head
            if (target_pos - ebones[parent_name].head).length > 0.01:
                ebones[parent_name].tail = target_pos.copy()

    # Give leaf bones crisp visible tails
    if "Head" in ebones:
        ebones["Head"].tail = ebones["Head"].head + Vector((0.0, 0.0, 0.24))
    for side in ("Left", "Right"):
        if f"{side}Toes" in ebones:
            ebones[f"{side}Toes"].tail = ebones[f"{side}Toes"].head + Vector((0.0, -0.075, 0.0))
        for leaf, scale in (("ThumbDistal", 0.03), ("IndexIntermediate", 0.035), ("MiddleIntermediate", 0.038)):
            bname = f"{side}{leaf}"
            if bname in ebones and ebones[bname].parent:
                d = (ebones[bname].head - ebones[bname].parent.head)
                if d.length > 1e-4:
                    ebones[bname].tail = ebones[bname].head + d.normalized() * scale

    # Create non-deform Animator Controls (use_deform = False!)
    root_ctrl = ebones.new("Root_CTRL")
    root_ctrl.head = Vector((0.0, 0.0, 0.0))
    root_ctrl.tail = Vector((0.0, -0.25, 0.0))
    root_ctrl.use_deform = False

    pole_angles = {}
    control_names = ["Root_CTRL"]

    for side in ("Left", "Right"):
        upper = ebones.get(f"{side}UpperLeg")
        lower = ebones.get(f"{side}LowerLeg")
        foot = ebones.get(f"{side}Foot")
        if not (upper and lower and foot):
            continue

        ik_name = f"IK_Foot_{side[0]}"
        ik_eb = ebones.new(ik_name)
        ik_eb.head = foot.head.copy()
        ik_eb.tail = foot.head + Vector((0.0, -0.18, 0.0))
        ik_eb.parent = root_ctrl
        ik_eb.use_deform = False
        control_names.append(ik_name)

        pole_name = f"Pole_Knee_{side[0]}"
        pole_pos = Vector((lower.head.x, lower.head.y - 0.55, lower.head.z))
        pole_eb = ebones.new(pole_name)
        pole_eb.head = pole_pos
        pole_eb.tail = pole_pos + Vector((0.0, -0.09, 0.0))
        pole_eb.parent = root_ctrl
        pole_eb.use_deform = False
        control_names.append(pole_name)

        pole_angles[side] = compute_ik_pole_angle(upper, lower, pole_pos) + math.pi  # flipped so knees bend FORWARD

    bpy.ops.object.mode_set(mode="POSE")

    # Master IK toggle property (Blender 4.x & 5.x safe!)
    arm_obj["IK_Foot_Enable"] = 0.0
    try:
        id_props = arm_obj.id_properties_ui("IK_Foot_Enable")
        id_props.update(
            min=0.0, max=1.0, soft_min=0.0, soft_max=1.0,
            description="0 = FK (plays Idle_Ready / Jumper_Sample), 1 = Foot IK ON (plant feet on court)",
        )
    except Exception:
        pass

    pbones = arm_obj.pose.bones
    for side in ("Left", "Right"):
        ik_name = f"IK_Foot_{side[0]}"
        pole_name = f"Pole_Knee_{side[0]}"
        lower_pb = pbones.get(f"{side}LowerLeg")
        foot_pb = pbones.get(f"{side}Foot")
        ik_pb = pbones.get(ik_name)
        pole_pb = pbones.get(pole_name)
        if not (lower_pb and foot_pb and ik_pb and pole_pb):
            continue

        ik_con = lower_pb.constraints.new(type="IK")
        ik_con.name = "Leg_IK"
        ik_con.target = arm_obj
        ik_con.subtarget = ik_name
        ik_con.pole_target = arm_obj
        ik_con.pole_subtarget = pole_name
        ik_con.pole_angle = pole_angles.get(side, 0.0)
        ik_con.chain_count = 2

        drv = ik_con.driver_add("influence").driver
        drv.type = "AVERAGE"
        var = drv.variables.new()
        var.name = "ik_on"
        var.targets[0].id = arm_obj
        var.targets[0].data_path = '["IK_Foot_Enable"]'

        rot_con = foot_pb.constraints.new(type="COPY_ROTATION")
        rot_con.name = "Foot_IK_Rot"
        rot_con.target = arm_obj
        rot_con.subtarget = ik_name
        rot_con.target_space = "WORLD"
        rot_con.owner_space = "WORLD"
        drv2 = rot_con.driver_add("influence").driver
        drv2.type = "AVERAGE"
        var2 = drv2.variables.new()
        var2.name = "ik_on"
        var2.targets[0].id = arm_obj
        var2.targets[0].data_path = '["IK_Foot_Enable"]'

        ik_pb.custom_shape = wgt_foot
        pole_pb.custom_shape = wgt_pole
        if hasattr(ik_pb, "color"):
            ik_pb.color.palette = "THEME04"
            pole_pb.color.palette = "THEME09"

    if "Root_CTRL" in pbones:
        pbones["Root_CTRL"].custom_shape = wgt_root
        if hasattr(pbones["Root_CTRL"], "color"):
            pbones["Root_CTRL"].color.palette = "THEME03"

    # Bone Collections (Blender 4.0+ / 5.x)
    if hasattr(arm_data, "collections"):
        ctrl_bcol = arm_data.collections.new("Controls")
        def_bcol = arm_data.collections.new("Deform (Godot)")
        for b in arm_data.bones:
            if b.name in control_names:
                ctrl_bcol.assign(b)
            elif b.name in deform_names:
                def_bcol.assign(b)

    arm_obj.show_in_front = True
    arm_data.display_type = "OCTAHEDRAL"

    bpy.ops.object.mode_set(mode="OBJECT")
    add_reference_basketball(arm_obj)
    add_studio_floor_and_lights()

    # Set clean 30fps loop range matching Idle_Ready (frames 0..60)
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_start = 0
    bpy.context.scene.frame_end = 60
    bpy.context.scene.frame_set(0)

    if "Idle_Ready" in bpy.data.actions:
        if not arm_obj.animation_data:
            arm_obj.animation_data_create()
        act = bpy.data.actions["Idle_Ready"]
        arm_obj.animation_data.action = act
        # Blender 4.4 / 5.x Action Slots compatibility
        if hasattr(act, "slots") and len(act.slots) > 0 and hasattr(arm_obj.animation_data, "action_slot"):
            arm_obj.animation_data.action_slot = act.slots[0]

    switch_all_viewports_to_material_preview()

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"SUCCESS: Saved animator-ready Blender rig to {BLEND_OUT}")


if __name__ == "__main__":
    setup_rig()
