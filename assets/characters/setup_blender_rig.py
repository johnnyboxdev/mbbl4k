"""
MBBL4K Player #14 — 1-Click Blender 4.x Animator Rig Setup
==========================================================
Run this script inside Blender (Scripting tab -> Open -> Run Script)
or double-click `open_in_blender.bat` (Windows) / `open_in_blender.command` (macOS).

What it does automatically:
  1. Imports `mbbl4k_player14.glb` (34 exact Godot 4.8 SkeletonProfileHumanoid bones,
     sculpted Pinoy #14 BARIO POGI mesh, packed textures, and Idle_Ready + Jumper_Sample clips).
  2. Adds Animator-Friendly Non-Deform IK Controls (use_deform = False, so exporting
     with "Only Deform Bones" sends ONLY clean Godot 4.8 humanoid bones!):
       - Root_CTRL      (master mover at feet)
       - IK_Foot_L / R  (plant feet flat on court while squatting/pivoting!)
       - Pole_Knee_L / R (aim knees cleanly without flipping!)
       - Custom property `IK_Foot_Enable` (0.0 = FK for glTF clips, 1.0 = Foot IK ON!)
  3. Organizes bones into "Controls" and "Deform" Bone Collections (Blender 4.0+).
  4. Adds a regulation 0.242m Reference Basketball (`Basketball_Ref`) constrained to RightHand.
  5. Packs all textures and saves `mbbl4k_player14.blend` right next to the .glb!
"""

import math
import os
import bpy
from mathutils import Vector


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
GLB_PATH = os.path.join(SCRIPT_DIR, "mbbl4k_player14.glb")
BLEND_OUT = os.path.join(SCRIPT_DIR, "mbbl4k_player14.blend")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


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
    obj = bpy.data.objects.new(name, mesh)
    return obj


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
    knee_vec = (upper_eb.tail - upper_eb.head)
    # Project knee offset & pole offset onto plane perpendicular to hip->ankle line
    pole_vec = (pole_pos - upper_eb.head)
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
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.121, location=(0.0, 0.0, 0.0))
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

    # Constrain to RightHand bone so posing jumpers/dunks carries the ball automatically!
    con = ball.constraints.new(type="CHILD_OF")
    con.name = "Hold_RightHand"
    con.target = arm_obj
    con.subtarget = "RightHand"
    # Position slightly in front of palm center (in RightHand bone space)
    ball.location = Vector((-0.66, -0.02, 0.94))
    con.influence = 0.0  # Start free on court beside player; set to 1.0 when posing ball-in-hand!
    ball.location = Vector((-0.45, -0.35, 0.121))
    return ball


def add_studio_floor_and_lights():
    # Subtle court reference floor circle at Z = 0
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

    # Sun key light
    bpy.ops.object.light_add(type="SUN", location=(3.0, -3.5, 5.0))
    sun = bpy.context.active_object
    sun.name = "Studio_Key_Sun"
    sun.data.energy = 2.8
    sun.rotation_euler = (math.radians(48), math.radians(15), math.radians(32))

    # Front fill area light
    bpy.ops.object.light_add(type="AREA", location=(-2.5, -3.0, 2.2))
    fill = bpy.context.active_object
    fill.name = "Studio_Fill"
    fill.data.energy = 120.0
    fill.data.size = 2.5
    fill.rotation_euler = (math.radians(65), 0.0, math.radians(-38))


def setup_rig():
    if not os.path.exists(GLB_PATH):
        raise FileNotFoundError(f"Could not find {GLB_PATH} next to setup_blender_rig.py!")

    clear_scene()
    bpy.ops.import_scene.gltf(filepath=GLB_PATH)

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

    # Keep all original 34 bones strictly as Deform bones
    deform_names = [b.name for b in arm_data.bones]

    # Create hidden Widgets collection for custom bone shapes
    wgt_col = bpy.data.collections.new("Rig_Widgets")
    bpy.context.scene.collection.children.link(wgt_col)
    wgt_foot = create_widget_box("WGT_IK_Foot", (0.13, 0.27, 0.05))
    wgt_pole = create_widget_diamond("WGT_Knee_Pole", 0.055)
    wgt_root = create_widget_ring("WGT_Root_CTRL", 0.34)
    for w in (wgt_foot, wgt_pole, wgt_root):
        wgt_col.objects.link(w)
    wgt_col.hide_viewport = True
    wgt_col.hide_render = True

    # Enter Edit Mode to clean leaf tails & create non-deform IK Controls
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = arm_data.edit_bones

    # Give leaf bones clean visible lengths
    if "Head" in ebones:
        ebones["Head"].tail = ebones["Head"].head + Vector((0.0, 0.0, 0.25))
    for side in ("Left", "Right"):
        if f"{side}Toes" in ebones:
            ebones[f"{side}Toes"].tail = ebones[f"{side}Toes"].head + Vector((0.0, -0.08, 0.0))

    # Create Root_CTRL (non-deform master mover at origin)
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

        # Foot IK Target sits directly at ankle head, pointing forward (-Y in Blender)
        ik_name = f"IK_Foot_{side[0]}"
        ik_eb = ebones.new(ik_name)
        ik_eb.head = foot.head.copy()
        ik_eb.tail = foot.head + Vector((0.0, -0.18, 0.0))
        ik_eb.parent = root_ctrl
        ik_eb.use_deform = False
        control_names.append(ik_name)

        # Knee Pole Target sits 0.55m straight in front of knee (-Y in Blender)
        pole_name = f"Pole_Knee_{side[0]}"
        pole_pos = Vector((lower.head.x, lower.head.y - 0.55, lower.head.z))
        pole_eb = ebones.new(pole_name)
        pole_eb.head = pole_pos
        pole_eb.tail = pole_pos + Vector((0.0, -0.09, 0.0))
        pole_eb.parent = root_ctrl
        pole_eb.use_deform = False
        control_names.append(pole_name)

        pole_angles[side] = compute_ik_pole_angle(upper, lower, pole_pos)

    bpy.ops.object.mode_set(mode="POSE")

    # Add master IK toggle custom property on the Armature object!
    # 0.0 = Pure FK (plays imported Idle_Ready / Jumper_Sample clips untouched!)
    # 1.0 = Foot IK ON (feet stay planted flat when you move Hips down!)
    arm_obj["IK_Foot_Enable"] = 0.0
    id_props = arm_obj.id_properties_ui("IK_Foot_Enable")
    id_props.update(min=0.0, max=1.0, soft_min=0.0, soft_max=1.0, description="0 = FK (play glTF clips), 1 = Foot IK ON (plant feet on court)")

    # Wire IK constraints + Drivers + Custom Shapes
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

        # Drive IK influence from arm_obj["IK_Foot_Enable"]
        drv = ik_con.driver_add("influence").driver
        drv.type = "AVERAGE"
        var = drv.variables.new()
        var.name = "ik_on"
        var.targets[0].id = arm_obj
        var.targets[0].data_path = '["IK_Foot_Enable"]'

        # Keep foot aligned to IK_Foot control when IK is enabled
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

        # Assign clean custom wireframe bone shapes & colors
        ik_pb.custom_shape = wgt_foot
        pole_pb.custom_shape = wgt_pole
        if hasattr(ik_pb, "color"):
            ik_pb.color.palette = "THEME04"   # Cyan foot controls
            pole_pb.color.palette = "THEME09" # Yellow knee poles

    if "Root_CTRL" in pbones:
        pbones["Root_CTRL"].custom_shape = wgt_root
        if hasattr(pbones["Root_CTRL"], "color"):
            pbones["Root_CTRL"].color.palette = "THEME03"  # Green master root

    # Organize into Blender 4.0+ Bone Collections ("Controls" vs "Deform")
    if hasattr(arm_data, "collections"):
        ctrl_bcol = arm_data.collections.new("Controls")
        def_bcol = arm_data.collections.new("Deform (Godot)")
        for b in arm_data.bones:
            if b.name in control_names:
                ctrl_bcol.assign(b)
            elif b.name in deform_names:
                def_bcol.assign(b)

    # Make Armature super easy to see & select in Pose Mode
    arm_obj.show_in_front = True
    arm_data.display_type = "OCTAHEDRAL"

    # Add Reference Basketball + Studio Floor & Lights
    bpy.ops.object.mode_set(mode="OBJECT")
    add_reference_basketball(arm_obj)
    add_studio_floor_and_lights()

    # Select Idle_Ready as active action on timeline (2.0s @ 30fps = frames 1..61)
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = 61
    bpy.context.scene.frame_set(1)
    if "Idle_Ready" in bpy.data.actions:
        if not arm_obj.animation_data:
            arm_obj.animation_data_create()
        arm_obj.animation_data.action = bpy.data.actions["Idle_Ready"]

    # Switch viewport to Material Preview so #14 BARIO POGI jersey shows immediately!
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            for space in area.spaces:
                if space.type == "VIEW_3D":
                    space.shading.type = "MATERIAL"

    # Leave user cleanly in Pose Mode on MBBL4K_Rig!
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    # Pack all embedded textures & save mbbl4k_player14.blend!
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"SUCCESS: Saved animator-ready Blender rig to {BLEND_OUT}")
    print("Tip: Press SPACEBAR to preview Idle_Ready, or switch Action to Jumper_Sample!")
    print("Tip: Set MBBL4K_Rig -> Item -> Properties -> IK_Foot_Enable = 1.0 to plant feet with Foot IK!")


if __name__ == "__main__":
    setup_rig()
