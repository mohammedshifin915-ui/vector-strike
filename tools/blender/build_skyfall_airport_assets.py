"""
SKYFALL AIRPORT (arena_06) — Blender 3.6 Asset Production Pipeline
Generates textures, editable .blend files, preview renders, and game-ready .glb assets.
Run: blender.exe --background --python tools/blender/build_skyfall_airport_assets.py
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASE_DIR = os.path.join(ROOT, "assets", "maps", "skyfall_airport")
SRC_DIR = os.path.join(BASE_DIR, "blender_source")
MOD_DIR = os.path.join(BASE_DIR, "models")
TEX_DIR = os.path.join(BASE_DIR, "textures")
PROP_DIR = os.path.join(BASE_DIR, "props")
PREV_DIR = os.path.join(BASE_DIR, "previews")

for d in (SRC_DIR, MOD_DIR, TEX_DIR, PROP_DIR, PREV_DIR,
          os.path.join(BASE_DIR, "materials"),
          os.path.join(BASE_DIR, "environment"),
          os.path.join(BASE_DIR, "collision")):
    os.makedirs(d, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def gen_texture(name, w, h, fn):
    path = os.path.join(TEX_DIR, name)
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    pixels = [0.0] * (w * h * 4)
    for y in range(h):
        v = y / float(h)
        for x in range(w):
            u = x / float(w)
            r, g, b = fn(u, v, x, y)
            idx = (y * w + x) * 4
            pixels[idx] = r
            pixels[idx + 1] = g
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return path


def generate_all_textures():
    rng = random.Random(53201)
    # 1. Weathered concrete
    gen_texture("tex_weathered_concrete.png", 256, 256, lambda u, v, x, y: (
        (0.56 - (0.14 if (x % 64 < 2 or y % 64 < 2) else 0.0) + math.sin(u * 25.0) * math.cos(v * 23.0) * 0.03),
        (0.55 - (0.14 if (x % 64 < 2 or y % 64 < 2) else 0.0) + math.sin(u * 25.0) * math.cos(v * 23.0) * 0.03),
        (0.52 - (0.14 if (x % 64 < 2 or y % 64 < 2) else 0.0) + math.sin(u * 25.0) * math.cos(v * 23.0) * 0.03),
    ))
    # 2. Cracked runway asphalt with centerline markings
    def runway_fn(u, v, x, y):
        base = 0.16 + math.sin(u * 40.0) * math.cos(v * 40.0) * 0.02
        if 0.47 < u < 0.53 and (int(v * 8.0) % 2 == 0):
            return (0.86, 0.85, 0.80)
        if (0.04 < u < 0.07) or (0.93 < u < 0.96):
            return (0.84, 0.72, 0.22)
        return (base, base * 1.02, base * 1.06)
    gen_texture("tex_runway_asphalt.png", 256, 256, runway_fn)
    # 3. Rusted corrugated metal
    gen_texture("tex_rusted_metal.png", 256, 256, lambda u, v, x, y: (
        0.34 + 0.08 * math.sin(u * 60.0) + (0.12 if math.sin(u * 11.0 + v * 9.0) > 0.55 else 0.0),
        0.32 + 0.06 * math.sin(u * 60.0) + (0.04 if math.sin(u * 11.0 + v * 9.0) > 0.55 else 0.0),
        0.31 + 0.06 * math.sin(u * 60.0),
    ))
    # 4. Aircraft hull (off-white + weathered red/slate stripe)
    def hull_fn(u, v, x, y):
        if 0.46 < v < 0.52:
            return (0.68, 0.18, 0.16)
        if 0.43 < v <= 0.46:
            return (0.18, 0.24, 0.34)
        dirt = 0.04 * math.sin(u * 31.0) * math.cos(v * 19.0)
        return (0.78 + dirt, 0.78 + dirt, 0.76 + dirt)
    gen_texture("tex_aircraft_hull.png", 256, 256, hull_fn)
    # 5. Overgrown grass
    gen_texture("tex_overgrown_grass.png", 256, 256, lambda u, v, x, y: (
        0.24 + 0.05 * math.sin(u * 29.0 + v * 17.0),
        0.38 + 0.07 * math.cos(u * 23.0 - v * 31.0),
        0.18 + 0.03 * math.sin(u * 19.0),
    ))


def make_mat(name, color, roughness=0.75, metallic=0.0, alpha=1.0, tex_name=None):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.99:
        mat.blend_method = "BLEND"
        bsdf.inputs["Alpha"].default_value = alpha
    if tex_name:
        tex_path = os.path.join(TEX_DIR, tex_name)
        if os.path.exists(tex_path):
            tex_node = nt.nodes.new("ShaderNodeTexImage")
            tex_node.image = bpy.data.images.load(tex_path, check_existing=True)
            nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def add_box(bm, center, size, mat_idx=0, bevel_amt=0.0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    mat_scale = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    mat_trans = Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_trans @ mat_scale, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
    if bevel_amt > 0.0:
        edges = list({e for f in faces for e in f.edges})
        b_res = bmesh.ops.bevel(bm, geom=edges, offset=bevel_amt, segments=1, affect="EDGES")
        return b_res["verts"]
    return verts


def finalize_mesh_obj(name, bm, materials):
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * 0.25, co.y * 0.25)
            elif ax >= ay and ax >= az:
                loop[uv_layer].uv = (co.y * 0.25, co.z * 0.25)
            else:
                loop[uv_layer].uv = (co.x * 0.25, co.z * 0.25)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    for m in materials:
        obj.data.materials.append(m)
    bpy.context.collection.objects.link(obj)
    return obj


def save_and_export(asset_name, out_dir, preview_cam_pos, target_pos):
    blend_path = os.path.join(SRC_DIR, asset_name + ".blend")
    glb_path = os.path.join(out_dir, asset_name + ".glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_materials="EXPORT",
    )
    # Render preview
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 320
    world = bpy.data.worlds.new("PrevWorld")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.38, 0.48, 0.62, 1.0)
    scene.world = world
    sun_data = bpy.data.lights.new("Sun", type="SUN")
    sun_data.energy = 2.8
    sun_obj = bpy.data.objects.new("Sun", sun_data)
    sun_obj.rotation_euler = (math.radians(52), 0.0, math.radians(38))
    bpy.context.collection.objects.link(sun_obj)
    cam_data = bpy.data.cameras.new("Cam")
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    cam_obj.location = Vector(preview_cam_pos)
    direction = Vector(target_pos) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    scene.render.filepath = os.path.join(PREV_DIR, asset_name + ".png")
    bpy.ops.render.render(write_still=True)


def build_terminal():
    clear_scene()
    m_conc = make_mat("Conc", (0.58, 0.56, 0.52), 0.85, 0.0, 1.0, "tex_weathered_concrete.png")
    m_steel = make_mat("Steel", (0.24, 0.27, 0.30), 0.48, 0.65)
    m_glass = make_mat("DirtyGlass", (0.45, 0.60, 0.68), 0.22, 0.1, 0.48)
    m_wood = make_mat("Counter", (0.36, 0.28, 0.20), 0.72, 0.0)
    m_sign = make_mat("Sign", (0.12, 0.22, 0.34), 0.4, 0.2)
    bm = bmesh.new()
    # Floor slab (36 x 18)
    add_box(bm, (0, 0, 0.15), (36.0, 18.0, 0.3), 0, 0.05)
    # Sloped cantilevered canopy roof (angled ribs + main deck)
    roof_verts = add_box(bm, (0, 0, 7.6), (38.0, 21.0, 0.45), 1, 0.08)
    for v in roof_verts:
        if v.co.y > 0:
            v.co.z += 1.4
    for x in (-16, -8, 0, 8, 16):
        add_box(bm, (x, 0, 7.35), (0.45, 20.6, 0.55), 1, 0.04)
        add_box(bm, (x, -8.5, 3.8), (0.55, 0.55, 7.2), 1, 0.05)
        add_box(bm, (x, 8.5, 4.4), (0.55, 0.55, 8.4), 1, 0.05)
    # Side walls with openings & glass facade segments
    for sx in (-17.6, 17.6):
        add_box(bm, (sx, -4.5, 3.6), (0.5, 8.0, 6.8), 0, 0.05)
        add_box(bm, (sx, 4.5, 3.6), (0.5, 8.0, 6.8), 0, 0.05)
    # Front/back glass panels leaving wide central & side doorways
    for sy in (-8.5, 8.5):
        for px in (-12.0, 12.0):
            add_box(bm, (px, sy, 3.4), (7.2, 0.18, 6.0), 2)
        add_box(bm, (0.0, sy, 6.0), (10.0, 0.3, 2.2), 4, 0.04) # Departure header
    # Interior check-in counters & seating
    for cx in (-10.0, 0.0, 10.0):
        add_box(bm, (cx, -2.5, 0.72), (4.6, 1.1, 1.05), 3, 0.04)
    for bx in (-9.0, 9.0):
        add_box(bm, (bx, 3.5, 0.55), (4.2, 0.85, 0.5), 1, 0.03)
    finalize_mesh_obj("TerminalBuilding", bm, [m_conc, m_steel, m_glass, m_wood, m_sign])
    save_and_export("terminal_building", MOD_DIR, (26, 26, 14), (0, 0, 3.5))


def build_hangar():
    clear_scene()
    m_metal = make_mat("HangarMetal", (0.36, 0.38, 0.40), 0.68, 0.45, 1.0, "tex_rusted_metal.png")
    m_conc = make_mat("HangarConc", (0.48, 0.47, 0.45), 0.86, 0.0, 1.0, "tex_weathered_concrete.png")
    m_rust = make_mat("RustTrim", (0.44, 0.24, 0.16), 0.78, 0.35)
    bm = bmesh.new()
    # Floor (28 x 24)
    add_box(bm, (0, 0, 0.12), (28.0, 24.0, 0.24), 1, 0.04)
    # Side walls + exterior ribs
    for sx in (-13.7, 13.7):
        add_box(bm, (sx, 0, 4.6), (0.55, 24.0, 8.8), 0, 0.05)
        for ry in (-10, -5, 0, 5, 10):
            add_box(bm, (sx + (0.35 if sx > 0 else -0.35), ry, 4.6), (0.4, 0.5, 8.8), 2, 0.04)
    # Back wall with side exit
    add_box(bm, (-7.5, -11.7, 4.6), (12.0, 0.55, 8.8), 0, 0.05)
    add_box(bm, (7.5, -11.7, 4.6), (12.0, 0.55, 8.8), 0, 0.05)
    add_box(bm, (0, -11.7, 6.8), (4.0, 0.55, 4.4), 0, 0.04)
    # Pitched gabled roof + trusses
    for side in (-1, 1):
        rv = add_box(bm, (side * 7.2, 0, 9.8), (14.8, 24.6, 0.4), 0, 0.04)
        for v in rv:
            if (side < 0 and v.co.x > -1.0) or (side > 0 and v.co.x < 1.0):
                v.co.z += 2.2
    for ry in (-9, -3, 3, 9):
        add_box(bm, (0, ry, 8.9), (27.2, 0.35, 0.45), 2, 0.03)
    # Partially ajar sliding hangar doors at front (+Y = 11.7)
    add_box(bm, (-9.8, 11.7, 4.3), (8.0, 0.45, 8.2), 2, 0.05)
    add_box(bm, (9.8, 11.7, 4.3), (8.0, 0.45, 8.2), 2, 0.05)
    # Interior maintenance gantry & workbenches
    add_box(bm, (-10.2, -4.0, 0.7), (2.2, 5.5, 1.0), 2, 0.04)
    finalize_mesh_obj("AircraftHangar", bm, [m_metal, m_conc, m_rust])
    save_and_export("aircraft_hangar", MOD_DIR, (24, 24, 13), (0, 0, 4.5))


def build_abandoned_aircraft():
    clear_scene()
    m_hull = make_mat("AircraftHull", (0.76, 0.75, 0.72), 0.58, 0.25, 1.0, "tex_aircraft_hull.png")
    m_dark = make_mat("EngineDark", (0.16, 0.17, 0.19), 0.45, 0.72)
    m_cockpit = make_mat("CockpitGlass", (0.14, 0.24, 0.32), 0.18, 0.2, 0.75)
    bm = bmesh.new()
    # Fuselage cylinder along Y (length 20m, radius 1.55m)
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14, radius1=1.55, radius2=1.55, depth=15.0)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "X"), verts=res["verts"])
    bmesh.ops.translate(bm, vec=(0, 0, 2.8), verts=res["verts"])
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = 0
    # Tapered nose cone
    nose = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14, radius1=1.55, radius2=0.25, depth=4.0)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(-math.pi * 0.5, 3, "X"), verts=nose["verts"])
    bmesh.ops.translate(bm, vec=(0, 9.5, 2.7), verts=nose["verts"])
    for f in {f for v in nose["verts"] for f in v.link_faces}:
        f.material_index = 0
    # Cockpit visor
    add_box(bm, (0, 8.2, 3.6), (1.7, 1.4, 0.7), 2, 0.12)
    # Tail cone + vertical stabilizer + horizontal tailplane
    tail = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=1.55, radius2=0.45, depth=3.8)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "X"), verts=tail["verts"])
    bmesh.ops.translate(bm, vec=(0, -9.4, 2.9), verts=tail["verts"])
    for f in {f for v in tail["verts"] for f in v.link_faces}:
        f.material_index = 0
    vstab = add_box(bm, (0, -9.2, 5.2), (0.35, 3.2, 3.8), 0, 0.06)
    for v in vstab:
        if v.co.z > 4.5:
            v.co.y -= 1.2
    add_box(bm, (0, -9.6, 3.4), (7.6, 1.8, 0.28), 0, 0.05)
    # Swept main wings + turbofan nacelles
    for side in (-1, 1):
        wv = add_box(bm, (side * 5.6, 0.6, 2.3), (9.6, 3.2, 0.35), 0, 0.06)
        for v in wv:
            if abs(v.co.x) > 3.5:
                v.co.y -= (abs(v.co.x) - 3.5) * 0.42
                v.co.z -= (abs(v.co.x) - 3.5) * 0.05
        eng = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10, radius1=0.68, radius2=0.58, depth=2.6)
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "X"), verts=eng["verts"])
        bmesh.ops.translate(bm, vec=(side * 4.2, 0.8, 1.6), verts=eng["verts"])
        for f in {f for v in eng["verts"] for f in v.link_faces}:
            f.material_index = 1
    # Tricycle landing gear struts + wheels
    for gx, gy in ((0, 7.6), (-2.2, -0.5), (2.2, -0.5)):
        add_box(bm, (gx, gy, 1.3), (0.28, 0.28, 1.8), 1)
        whl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10, radius1=0.52, radius2=0.52, depth=0.45)
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "Y"), verts=whl["verts"])
        bmesh.ops.translate(bm, vec=(gx, gy, 0.52), verts=whl["verts"])
        for f in {f for v in whl["verts"] for f in v.link_faces}:
            f.material_index = 1
    finalize_mesh_obj("AbandonedAircraft", bm, [m_hull, m_dark, m_cockpit])
    save_and_export("abandoned_aircraft", MOD_DIR, (16, 15, 8), (0, 0, 2.5))


def build_control_tower():
    clear_scene()
    m_conc = make_mat("TowerConc", (0.56, 0.55, 0.52), 0.84, 0.0, 1.0, "tex_weathered_concrete.png")
    m_steel = make_mat("TowerSteel", (0.22, 0.25, 0.28), 0.50, 0.60)
    m_glass = make_mat("TowerGlass", (0.40, 0.58, 0.68), 0.20, 0.1, 0.50)
    bm = bmesh.new()
    # Base plinth & shaft
    add_box(bm, (0, 0, 1.5), (7.5, 7.5, 3.0), 0, 0.08)
    shaft = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=2.6, radius2=1.9, depth=10.5)
    bmesh.ops.translate(bm, vec=(0, 0, 8.25), verts=shaft["verts"])
    for f in {f for v in shaft["verts"] for f in v.link_faces}:
        f.material_index = 0
    # Observation deck floor + flared glass cab + roof + radar dome
    add_box(bm, (0, 0, 13.7), (7.6, 7.6, 0.6), 1, 0.1)
    cab = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=3.2, radius2=3.7, depth=2.6)
    bmesh.ops.translate(bm, vec=(0, 0, 15.2), verts=cab["verts"])
    for f in {f for v in cab["verts"] for f in v.link_faces}:
        f.material_index = 2
    add_box(bm, (0, 0, 16.7), (8.2, 8.2, 0.55), 1, 0.1)
    rad = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.1)
    bmesh.ops.translate(bm, vec=(0, 0, 17.8), verts=rad["verts"])
    for f in {f for v in rad["verts"] for f in v.link_faces}:
        f.material_index = 0
    add_box(bm, (2.2, 0, 18.6), (0.18, 0.18, 3.2), 1)
    finalize_mesh_obj("ControlTower", bm, [m_conc, m_steel, m_glass])
    save_and_export("control_tower", MOD_DIR, (16, 16, 13), (0, 0, 9.5))


def build_cargo_and_vehicles():
    # 1. Cargo Warehouse
    clear_scene()
    m_metal = make_mat("CargoMetal", (0.32, 0.36, 0.38), 0.72, 0.4, 1.0, "tex_rusted_metal.png")
    m_conc = make_mat("CargoConc", (0.50, 0.49, 0.46), 0.86, 0.0, 1.0, "tex_weathered_concrete.png")
    m_door = make_mat("CargoDoor", (0.48, 0.30, 0.18), 0.75, 0.3)
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.35), (22.0, 14.0, 0.7), 1, 0.05) # Raised dock
    add_box(bm, (-8.0, 8.2, 0.18), (4.2, 2.8, 0.35), 1, 0.04) # Ramp
    add_box(bm, (8.0, 8.2, 0.18), (4.2, 2.8, 0.35), 1, 0.04)
    for sx in (-10.7, 10.7):
        add_box(bm, (sx, 0, 3.6), (0.5, 14.0, 6.2), 0, 0.04)
    add_box(bm, (0, -6.7, 3.6), (21.4, 0.5, 6.2), 0, 0.04)
    add_box(bm, (0, 6.7, 5.4), (21.4, 0.45, 2.6), 0, 0.04) # Header above open loading bays
    add_box(bm, (0, 6.7, 2.6), (5.0, 0.5, 4.2), 2, 0.04) # Center pier
    add_box(bm, (0, 0, 7.0), (22.8, 14.8, 0.45), 0, 0.06)
    finalize_mesh_obj("CargoWarehouse", bm, [m_metal, m_conc, m_door])
    save_and_export("cargo_warehouse", MOD_DIR, (18, 18, 10), (0, 0, 3.0))

    # 2. Airport Bus
    clear_scene()
    m_bus = make_mat("BusPaint", (0.72, 0.66, 0.52), 0.55, 0.2)
    m_stripe = make_mat("BusStripe", (0.16, 0.28, 0.44), 0.5, 0.15)
    m_glass = make_mat("BusGlass", (0.20, 0.28, 0.34), 0.2, 0.1, 0.7)
    m_tire = make_mat("Tire", (0.10, 0.10, 0.11), 0.85, 0.0)
    bm = bmesh.new()
    add_box(bm, (0, 0, 1.55), (2.5, 9.2, 2.3), 0, 0.12)
    add_box(bm, (0, 0, 0.95), (2.54, 9.24, 0.45), 1, 0.04)
    add_box(bm, (0, 4.55, 1.85), (2.2, 0.12, 1.0), 2, 0.04)
    for sx in (-1.22, 1.22):
        add_box(bm, (sx, 0.2, 1.95), (0.1, 7.2, 0.85), 2, 0.02)
    add_box(bm, (0, -0.5, 2.85), (1.5, 2.4, 0.32), 1, 0.05) # Roof AC
    for wx in (-1.15, 1.15):
        for wy in (-2.7, 2.7):
            whl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10, radius1=0.48, radius2=0.48, depth=0.35)
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "Y"), verts=whl["verts"])
            bmesh.ops.translate(bm, vec=(wx, wy, 0.48), verts=whl["verts"])
            for f in {f for v in whl["verts"] for f in v.link_faces}:
                f.material_index = 3
    finalize_mesh_obj("AirportBus", bm, [m_bus, m_stripe, m_glass, m_tire])
    save_and_export("airport_bus", PROP_DIR, (7, 8, 4), (0, 0, 1.4))

    # 3. Baggage Cart + Luggage
    clear_scene()
    m_cart = make_mat("CartSteel", (0.26, 0.32, 0.36), 0.58, 0.5)
    m_bag1 = make_mat("BagRed", (0.55, 0.20, 0.18), 0.72, 0.0)
    m_bag2 = make_mat("BagTan", (0.52, 0.44, 0.30), 0.75, 0.0)
    m_tire2 = make_mat("CartTire", (0.10, 0.10, 0.11), 0.85, 0.0)
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.45), (1.5, 2.6, 0.15), 0, 0.02)
    add_box(bm, (0, 1.25, 0.9), (1.45, 0.1, 0.85), 0, 0.02)
    add_box(bm, (0, -1.25, 0.9), (1.45, 0.1, 0.85), 0, 0.02)
    add_box(bm, (-0.25, 0.2, 0.82), (0.75, 0.9, 0.55), 1, 0.05)
    add_box(bm, (0.30, -0.3, 0.80), (0.65, 0.85, 0.50), 2, 0.05)
    for wx in (-0.72, 0.72):
        for wy in (-0.9, 0.9):
            whl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=0.22, radius2=0.22, depth=0.16)
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "Y"), verts=whl["verts"])
            bmesh.ops.translate(bm, vec=(wx, wy, 0.22), verts=whl["verts"])
            for f in {f for v in whl["verts"] for f in v.link_faces}:
                f.material_index = 3
    finalize_mesh_obj("BaggageCart", bm, [m_cart, m_bag1, m_bag2, m_tire2])
    save_and_export("baggage_cart", PROP_DIR, (3.5, 3.5, 2.2), (0, 0, 0.6))

    # 4. Overgrown Airport Tree (for garden & perimeter)
    clear_scene()
    m_bark = make_mat("Bark", (0.28, 0.22, 0.16), 0.90, 0.0)
    m_leaf = make_mat("Foliage", (0.22, 0.38, 0.17), 0.82, 0.0)
    bm = bmesh.new()
    tr = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=0.35, radius2=0.18, depth=3.2)
    bmesh.ops.translate(bm, vec=(0, 0, 1.6), verts=tr["verts"])
    for f in {f for v in tr["verts"] for f in v.link_faces}:
        f.material_index = 0
    for cx, cy, cz, cr in ((0, 0, 4.0, 1.7), (-0.9, 0.7, 3.5, 1.2), (0.9, -0.6, 3.6, 1.25), (0.2, 0.8, 4.5, 1.1)):
        sp = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=cr)
        bmesh.ops.translate(bm, vec=(cx, cy, cz), verts=sp["verts"])
        for f in {f for v in sp["verts"] for f in v.link_faces}:
            f.material_index = 1
    finalize_mesh_obj("OvergrownTree", bm, [m_bark, m_leaf])
    save_and_export("overgrown_tree", PROP_DIR, (6, 6, 4.5), (0, 0, 2.8))


def build_extra_props():
    # 1. Service Truck
    clear_scene()
    m_cab = make_mat("TruckCab", (0.76, 0.56, 0.18), 0.55, 0.25)
    m_bed = make_mat("TruckBed", (0.34, 0.36, 0.38), 0.65, 0.4)
    m_glass = make_mat("TruckGlass", (0.20, 0.28, 0.34), 0.2, 0.1, 0.7)
    m_tire = make_mat("TruckTire", (0.10, 0.10, 0.11), 0.85, 0.0)
    bm = bmesh.new()
    add_box(bm, (0, 1.4, 1.35), (2.2, 2.0, 1.9), 0, 0.08) # Cab
    add_box(bm, (0, 2.38, 1.65), (1.9, 0.1, 0.8), 2, 0.02) # Windshield
    add_box(bm, (0, -1.2, 1.15), (2.3, 3.6, 1.1), 1, 0.05) # Cargo bed
    for wx in (-1.05, 1.05):
        for wy in (-2.0, 1.4):
            whl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10, radius1=0.45, radius2=0.45, depth=0.32)
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi * 0.5, 3, "Y"), verts=whl["verts"])
            bmesh.ops.translate(bm, vec=(wx, wy, 0.45), verts=whl["verts"])
            for f in {f for v in whl["verts"] for f in v.link_faces}:
                f.material_index = 3
    finalize_mesh_obj("ServiceTruck", bm, [m_cab, m_bed, m_glass, m_tire])
    save_and_export("service_truck", PROP_DIR, (6, 6, 3.2), (0, 0, 1.2))

    # 2. Runway Light
    clear_scene()
    m_base = make_mat("RunwayLightBase", (0.28, 0.30, 0.32), 0.55, 0.6)
    m_bulb = make_mat("RunwayLightBulb", (0.95, 0.72, 0.22), 0.2, 0.0)
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.06), (0.38, 0.38, 0.12), 0, 0.02)
    cyl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=0.10, radius2=0.08, depth=0.36)
    bmesh.ops.translate(bm, vec=(0, 0, 0.30), verts=cyl["verts"])
    for f in {f for v in cyl["verts"] for f in v.link_faces}:
        f.material_index = 0
    bulb = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.11)
    bmesh.ops.translate(bm, vec=(0, 0, 0.54), verts=bulb["verts"])
    for f in {f for v in bulb["verts"] for f in v.link_faces}:
        f.material_index = 1
    finalize_mesh_obj("RunwayLight", bm, [m_base, m_bulb])
    save_and_export("runway_light", PROP_DIR, (1.4, 1.4, 1.0), (0, 0, 0.35))

    # 3. Airport Signage
    clear_scene()
    m_post = make_mat("SignPost", (0.30, 0.33, 0.35), 0.55, 0.65)
    m_board = make_mat("SignBoard", (0.14, 0.26, 0.42), 0.50, 0.1)
    m_stripe = make_mat("SignStripe", (0.85, 0.68, 0.18), 0.45, 0.0)
    bm = bmesh.new()
    for px in (-1.2, 1.2):
        add_box(bm, (px, 0, 1.4), (0.14, 0.14, 2.8), 0, 0.01)
    add_box(bm, (0, 0, 2.25), (3.2, 0.16, 1.1), 1, 0.03)
    add_box(bm, (0, 0.09, 1.92), (2.9, 0.02, 0.18), 2, 0.0)
    finalize_mesh_obj("AirportSignage", bm, [m_post, m_board, m_stripe])
    save_and_export("airport_signage", PROP_DIR, (4.5, 4.5, 2.8), (0, 0, 1.8))

    # 4. Street Lamp
    clear_scene()
    m_pole = make_mat("LampPole", (0.24, 0.26, 0.28), 0.50, 0.7)
    m_lamp = make_mat("LampHead", (0.88, 0.86, 0.76), 0.30, 0.1)
    bm = bmesh.new()
    add_box(bm, (0, 0, 0.2), (0.45, 0.45, 0.4), 0, 0.03)
    add_box(bm, (0, 0, 3.0), (0.18, 0.18, 5.6), 0, 0.02)
    add_box(bm, (0, 0.75, 5.75), (0.22, 1.6, 0.16), 0, 0.02)
    add_box(bm, (0, 1.35, 5.62), (0.38, 0.65, 0.12), 1, 0.02)
    finalize_mesh_obj("StreetLamp", bm, [m_pole, m_lamp])
    save_and_export("street_lamp", PROP_DIR, (6, 6, 5.5), (0, 0.5, 3.5))

    # 5. Security Fence Segment
    clear_scene()
    m_fpost = make_mat("FencePost", (0.28, 0.30, 0.32), 0.58, 0.65)
    m_mesh = make_mat("FenceMesh", (0.36, 0.38, 0.40), 0.65, 0.5, 0.75)
    bm = bmesh.new()
    for fx in (-2.0, 0.0, 2.0):
        add_box(bm, (fx, 0, 1.35), (0.12, 0.12, 2.7), 0, 0.01)
    add_box(bm, (0, 0, 0.18), (4.0, 0.18, 0.36), 0, 0.02)
    add_box(bm, (0, 0, 2.55), (4.0, 0.08, 0.10), 0, 0.01)
    add_box(bm, (0, 0, 1.4), (3.9, 0.04, 2.1), 1, 0.0)
    finalize_mesh_obj("SecurityFence", bm, [m_fpost, m_mesh])
    save_and_export("security_fence", PROP_DIR, (4.5, 4.5, 2.4), (0, 0, 1.3))


if __name__ == "__main__":
    generate_all_textures()
    build_terminal()
    build_hangar()
    build_abandoned_aircraft()
    build_control_tower()
    build_cargo_and_vehicles()
    build_extra_props()
    print("SKYFALL_BLENDER_ASSETS: DONE")
