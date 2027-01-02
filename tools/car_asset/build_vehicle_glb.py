#!/usr/bin/env python3
"""Builds a Godot-ready GLB from a BeamNG-style COLLADA car (stock configuration).

Input : the car_asset folder (DAE body, DAE wheels, JBeam parts, .pc configuration).
Output: one .glb (Y-up, metres) with a body mesh and four wheel nodes named
        Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR (same order as imported_model.gd).

The model is scaled uniformly so its wheelbase equals the physics wheelbase, and
the wheel centres are placed on the physics mount points, so the visual matches
the simulation. Physics values are not changed here.

Needs: Python 3, numpy, Pillow.
"""
import argparse
import glob
import json
import math
import os
import re
import struct
import xml.etree.ElementTree as ET
from io import BytesIO

import numpy as np
from PIL import Image

C = '{http://www.collada.org/2005/11/COLLADASchema}'
# Blender Z-up -> glTF Y-up: (x, y, z) -> (x, z, -y)
Z_TO_Y = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], dtype=np.float64)


def floats(text):
    return np.array([float(v) for v in text.split()], dtype=np.float64)


def local_matrix(node):
    m = np.eye(4)
    for child in node:
        tag = child.tag.replace(C, '')
        if tag == 'matrix':
            m = m @ floats(child.text).reshape(4, 4)
        elif tag == 'translate':
            t = floats(child.text)
            mt = np.eye(4); mt[:3, 3] = t[:3]; m = m @ mt
        elif tag == 'scale':
            s = floats(child.text)
            ms = np.eye(4); ms[0, 0], ms[1, 1], ms[2, 2] = s[0], s[1], s[2]; m = m @ ms
        elif tag == 'rotate':
            ax = floats(child.text)
            a = math.radians(ax[3]); x, y, z = ax[:3] / max(np.linalg.norm(ax[:3]), 1e-9)
            c, s_ = math.cos(a), math.sin(a); t = 1 - c
            r = np.array([[t*x*x + c, t*x*y - s_*z, t*x*z + s_*y],
                          [t*x*y + s_*z, t*y*y + c, t*y*z - s_*x],
                          [t*x*z - s_*y, t*y*z + s_*x, t*z*z + c]])
            mr = np.eye(4); mr[:3, :3] = r; m = m @ mr
    return m


class Dae:
    def __init__(self, path):
        self.path = path
        self.dir = os.path.dirname(path)
        self.root = ET.parse(path).getroot()
        self.geoms = {g.get('id'): g for g in self.root.iter(C + 'geometry')}
        self.mats = {m.get('id'): m for m in self.root.iter(C + 'material')}
        self.effects = {e.get('id'): e for e in self.root.iter(C + 'effect')}
        self.images = {i.get('id'): i for i in self.root.iter(C + 'image')}
        self.scene_nodes = []  # (name, world matrix, geometry instances [(geom_id, {symbol: target})])
        vs = self.root.find(C + 'library_visual_scenes')
        if vs is not None:
            for scene in vs.findall(C + 'visual_scene'):
                for n in scene.findall(C + 'node'):
                    self._walk(n, np.eye(4))

    def _walk(self, node, parent):
        world = parent @ local_matrix(node)
        name = node.get('name') or node.get('id') or ''
        inst = []
        for ig in node.findall(C + 'instance_geometry'):
            gid = ig.get('url', '').lstrip('#')
            binds = {}
            for im in ig.iter(C + 'instance_material'):
                binds[im.get('symbol')] = im.get('target', '').lstrip('#')
            inst.append((gid, binds))
        if inst:
            self.scene_nodes.append((name, world, inst))
        for ch in node.findall(C + 'node'):
            self._walk(ch, world)

    def source_array(self, mesh, src_id):
        for s in mesh.findall(C + 'source'):
            if s.get('id') == src_id:
                acc = s.find(C + 'technique_common/' + C + 'accessor')
                stride = int(acc.get('stride', '3'))
                arr = floats(s.find(C + 'float_array').text)
                return arr.reshape(-1, stride)
        return None

    def geometry_prims(self, gid):
        """Yields (material_symbol, positions, normals, uvs) in local geometry space, triangles only."""
        g = self.geoms.get(gid)
        if g is None:
            return []
        mesh = g.find(C + 'mesh')
        if mesh is None:
            return []
        vert_inputs = {}
        for v in mesh.findall(C + 'vertices'):
            for i in v.findall(C + 'input'):
                vert_inputs[v.get('id')] = self.source_array(mesh, i.get('source').lstrip('#'))
        out = []
        for prim in list(mesh):
            tag = prim.tag.replace(C, '')
            if tag not in ('triangles', 'polylist', 'polygons'):
                continue
            inputs = prim.findall(C + 'input')
            stride = max(int(i.get('offset')) for i in inputs) + 1
            p_el = prim.find(C + 'p')
            idx = np.array([int(v) for v in p_el.text.split()], dtype=np.int64) if p_el is not None else np.zeros(0, np.int64)
            if tag == 'polylist' or tag == 'polygons':
                vcount = prim.find(C + 'vcount')
                counts = [int(v) for v in vcount.text.split()] if vcount is not None else [3] * (int(prim.get('count')))
            else:
                counts = [3] * int(prim.get('count'))
            idx = idx.reshape(-1, stride) if idx.size else np.zeros((0, stride), np.int64)
            # Fan-triangulate every polygon into corner indices (n,stride).
            corners = []
            pos_ = 0
            for c in counts:
                poly = idx[pos_:pos_ + c]
                pos_ += c
                for k in range(1, c - 1):
                    corners.append(poly[[0, k, k + 1]])
            if not corners:
                continue
            corners = np.concatenate(corners, axis=0)  # (3*T, stride)
            attrs = {}
            for i in inputs:
                sem = i.get('semantic'); off = int(i.get('offset')); src = i.get('source', '').lstrip('#')
                if sem == 'VERTEX':
                    arr = vert_inputs.get(src)
                    if arr is None:
                        arr = None
                    attrs['POSITION'] = (arr, off)
                elif sem == 'NORMAL':
                    attrs.setdefault('NORMAL', (self.source_array(mesh, src), off))
                elif sem == 'TEXCOORD' and int(i.get('set', '0')) == 0:
                    attrs.setdefault('TEXCOORD', (self.source_array(mesh, src), off))
            if 'POSITION' not in attrs or attrs['POSITION'][0] is None:
                continue
            P = attrs['POSITION'][0][corners[:, attrs['POSITION'][1]]][:, :3]
            N = None
            if 'NORMAL' in attrs and attrs['NORMAL'][0] is not None:
                N = attrs['NORMAL'][0][corners[:, attrs['NORMAL'][1]]][:, :3]
            U = None
            if 'TEXCOORD' in attrs and attrs['TEXCOORD'][0] is not None:
                U = attrs['TEXCOORD'][0][corners[:, attrs['TEXCOORD'][1]]][:, :2]
            sym = prim.get('material')
            out.append((sym, P, N, U))
        return out

    def material_info(self, target):
        """Returns dict: color (rgba), texture path or None, name."""
        info = {'name': target, 'color': [0.8, 0.8, 0.8, 1.0], 'texture': None}
        mat = self.mats.get(target)
        if mat is None:
            return info
        eff_url = mat.find(C + 'instance_effect').get('url', '').lstrip('#')
        eff = self.effects.get(eff_url)
        if eff is None:
            return info
        # Parameter lookup: sampler sid -> surface sid -> image id.
        params = {}
        for np_ in eff.iter(C + 'newparam'):
            params[np_.get('sid')] = np_
        diffuse = None
        for tech in eff.iter(C + 'technique'):
            for shader in tech:
                d = shader.find(C + 'diffuse')
                if d is not None:
                    diffuse = d
                    break
            if diffuse is not None:
                break
        if diffuse is None:
            return info
        col = diffuse.find(C + 'color')
        tex = diffuse.find(C + 'texture')
        if col is not None:
            info['color'] = list(floats(col.text)[:4]) if len(floats(col.text)) >= 4 else info['color']
        if tex is not None:
            sampler = params.get(tex.get('texture'))
            if sampler is not None and sampler.find(C + 'sampler2D') is not None:
                surf_sid = sampler.find(C + 'sampler2D').find(C + 'source').text
                surf = params.get(surf_sid)
                if surf is not None and surf.find(C + 'surface') is not None:
                    img_id = surf.find(C + 'surface').find(C + 'init_from').text
                    img = self.images.get(img_id)
                    if img is not None and img.find(C + 'init_from') is not None:
                        rel = img.find(C + 'init_from').text.strip()
                        info['texture'] = os.path.normpath(os.path.join(self.dir, rel.replace('file:///', '').replace('file://', '')))
        return info


class MaterialTextures:
    """Base colour maps from BeamNG main.materials.json. Paths are rooted at the
    assets folder ('/vehicles/...'); the .dds file is used when it exists, and a
    matching file from `overrides` (for example tmv2107_long) wins over the original."""

    def __init__(self, json_path, vehicles_dir, overrides=()):
        self.mats = json.load(open(json_path, encoding='utf-8'))
        self.vehicles = vehicles_dir
        # (original folder, replacement folder): the replacement is tried first.
        self.overrides = list(overrides)

    def texture(self, name):
        key = name[:-len('-material')] if name.endswith('-material') else name
        mat = self.mats.get(key)
        if not mat:
            return None
        for stage in mat.get('Stages', []):
            if stage.get('baseColorMap'):
                return self._resolve(stage['baseColorMap'])
        return None

    def _resolve(self, ref):
        rel = ref.lstrip('/')
        if rel.startswith('vehicles/'):
            rel = rel[len('vehicles/'):]
        stem = os.path.splitext(rel)[0]
        stems = [stem]
        for old, new in self.overrides:
            if stem.startswith(old + '/'):
                stems.insert(0, new + stem[len(old):])
        for cand_stem in stems:
            for ext in ('.dds', '.png', '.jpg'):
                cand = os.path.join(self.vehicles, cand_stem + ext)
                if os.path.exists(cand):
                    return cand
        return None


def parse_jbeam_flex_meshes(car_dir, part_names):
    """Returns {part: set(mesh names)} from the flexbodies blocks of the named JBeam parts."""
    found = {}
    key_re = re.compile(r'"([^"\n]+)"\s*:\s*\{')
    for f in glob.glob(os.path.join(car_dir, '**', '*.jbeam'), recursive=True):
        txt = open(f, encoding='utf-8', errors='replace').read()
        for m in key_re.finditer(txt):
            name = m.group(1)
            if name not in part_names:
                continue
            body = _brace_block(txt, m.end() - 1)
            fi = body.find('"flexbodies"')
            if fi < 0:
                continue
            fb = _bracket_block(body, body.find('[', fi))
            for mesh in re.findall(r'^\s*\[\s*"([^"]+)"\s*,', fb, re.M):
                if mesh != 'mesh':
                    found.setdefault(name, set()).add(mesh)
    return found


def _brace_block(txt, start):
    depth = 0; in_str = False; i = start
    while i < len(txt):
        ch = txt[i]
        if ch == '"' and txt[i - 1] != '\\':
            in_str = not in_str
        elif not in_str:
            if ch == '{': depth += 1
            elif ch == '}':
                depth -= 1
                if depth == 0:
                    return txt[start:i + 1]
        i += 1
    return txt[start:]


def _bracket_block(txt, start):
    depth = 0; in_str = False; i = start
    while i < len(txt):
        ch = txt[i]
        if ch == '"' and txt[i - 1] != '\\':
            in_str = not in_str
        elif not in_str:
            if ch == '[': depth += 1
            elif ch == ']':
                depth -= 1
                if depth == 0:
                    return txt[start:i + 1]
        i += 1
    return txt[start:]


def to_png_or_jpeg_bytes(path, max_size):
    im = Image.open(path).convert('RGBA')
    if max(im.size) > max_size:
        im.thumbnail((max_size, max_size))
    alpha = im.getchannel('A').getextrema()
    buf = BytesIO()
    if alpha[0] == 255:
        im.convert('RGB').save(buf, 'JPEG', quality=88)
        return buf.getvalue(), 'image/jpeg'
    im.save(buf, 'PNG', optimize=True)
    return buf.getvalue(), 'image/png'


class Glb:
    def __init__(self):
        self.buf = bytearray()
        self.views = []
        self.accessors = []
        self.meshes = []
        self.materials = []
        self.images = []
        self.textures = []
        self.nodes = []

    def _view(self, data, target=None):
        while len(self.buf) % 4:
            self.buf.append(0)
        off = len(self.buf)
        self.buf.extend(data)
        v = {'buffer': 0, 'byteOffset': off, 'byteLength': len(data)}
        if target:
            v['target'] = target
        self.views.append(v)
        return len(self.views) - 1

    def _accessor(self, arr, ctype, typ, target=None, minmax=False):
        data = arr.tobytes()
        vi = self._view(data, target)
        a = {'bufferView': vi, 'componentType': ctype, 'count': len(arr), 'type': typ}
        if minmax:
            a['min'] = arr.min(axis=0).tolist(); a['max'] = arr.max(axis=0).tolist()
        self.accessors.append(a)
        return len(self.accessors) - 1

    def material_index(self, key, color, texture_index, alpha_blend, metallic, roughness):
        m = {'name': key, 'doubleSided': True,
             'pbrMetallicRoughness': {'baseColorFactor': color, 'metallicFactor': metallic, 'roughnessFactor': roughness}}
        if texture_index is not None:
            m['pbrMetallicRoughness']['baseColorTexture'] = {'index': texture_index}
        if alpha_blend:
            m['alphaMode'] = 'BLEND'
        self.materials.append(m)
        return len(self.materials) - 1

    def add_texture(self, data, mime):
        vi = self._view(data)
        self.images.append({'bufferView': vi, 'mimeType': mime})
        self.textures.append({'source': len(self.images) - 1, 'sampler': 0})
        return len(self.textures) - 1

    def add_mesh(self, name, prims):
        """prims: list of (material_index, positions(N,3), normals(N,3), uvs(N,2) or None) with N corners."""
        out = []
        for mat, P, N, U in prims:
            # Deduplicate vertices: triangles share corners, which shrinks the buffers a lot.
            cols = [P.astype(np.float32), N.astype(np.float32)]
            if U is not None:
                cols.append(U.astype(np.float32))
            rows = np.ascontiguousarray(np.hstack(cols))
            uniq, inv = np.unique(rows, axis=0, return_inverse=True)
            inv = inv.reshape(-1)
            uniq = uniq.astype(np.float32)
            a_pos = self._accessor(np.ascontiguousarray(uniq[:, 0:3]), 5126, 'VEC3', 34962, minmax=True)
            a_nrm = self._accessor(np.ascontiguousarray(uniq[:, 3:6]), 5126, 'VEC3', 34962)
            attrs = {'POSITION': a_pos, 'NORMAL': a_nrm}
            if U is not None:
                attrs['TEXCOORD_0'] = self._accessor(np.ascontiguousarray(uniq[:, 6:8]), 5126, 'VEC2', 34962)
            if len(uniq) < 65535:
                a_idx = self._accessor(inv.astype(np.uint16), 5123, 'SCALAR', 34963)
            else:
                a_idx = self._accessor(inv.astype(np.uint32), 5125, 'SCALAR', 34963)
            out.append({'attributes': attrs, 'indices': a_idx, 'material': mat})
        self.meshes.append({'name': name, 'primitives': out})
        return len(self.meshes) - 1

    def add_node(self, name, mesh=None, translation=None, children=None):
        n = {'name': name}
        if mesh is not None:
            n['mesh'] = mesh
        if translation is not None:
            n['translation'] = [float(v) for v in translation]
        if children:
            n['children'] = children
        self.nodes.append(n)
        return len(self.nodes) - 1

    def save(self, path, root_name):
        root_children = list(range(len(self.nodes)))
        root = self.add_node(root_name, children=[i for i in root_children if self.nodes[i].get('_top', True)])
        gltf = {
            'asset': {'version': '2.0', 'generator': 'MITYATA build_vehicle_glb'},
            'scene': 0,
            'scenes': [{'nodes': [root]}],
            'nodes': [{k: v for k, v in n.items() if k != '_top'} for n in self.nodes],
            'meshes': self.meshes, 'materials': self.materials, 'accessors': self.accessors,
            'bufferViews': self.views, 'buffers': [{'byteLength': len(self.buf)}],
            'samplers': [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 10497, 'wrapT': 10497}],
        }
        if self.images:
            gltf['images'] = self.images; gltf['textures'] = self.textures
        js = json.dumps(gltf, separators=(',', ':')).encode('utf-8')
        js += b' ' * ((4 - len(js) % 4) % 4)
        bin_ = bytes(self.buf)
        bin_ += b'\0' * ((4 - len(bin_) % 4) % 4)
        total = 12 + 8 + len(js) + 8 + len(bin_)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, total))
            f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
            f.write(struct.pack('<II', len(bin_), 0x004E4942)); f.write(bin_)


# ---------------------------------------------------------------- build --

AXIS = np.diag([-1.0, 1.0, -1.0]) @ Z_TO_Y  # Blender Z-up, front at -Y  ->  Godot Y-up, front at -Z, driver left (-X)


def ensure_normals(P, N):
    if N is not None:
        return N
    tri = P.reshape(-1, 3, 3)
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    return np.repeat(n, 3, axis=0)


def transform_prims(dae, world, prims):
    """Applies a Blender world matrix, then AXIS. Returns a list of (symbol, P, N, U)."""
    out = []
    det = np.linalg.det(world[:3, :3])
    for sym, P, N, U in prims:
        Pw = (world[:3, :3] @ P.T + world[:3, 3:4]).T
        if N is not None:
            nm = np.linalg.inv(world[:3, :3]).T
            N = (nm @ N.T).T
            N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
        if det < 0:  # mirrored node: keep triangles front-facing
            Pw = Pw.reshape(-1, 3, 3)[:, [0, 2, 1]].reshape(-1, 3)
            if N is not None:
                N = N.reshape(-1, 3, 3)[:, [0, 2, 1]].reshape(-1, 3)
            if U is not None:
                U = U.reshape(-1, 3, 2)[:, [0, 2, 1]].reshape(-1, 2)
        Pa = (AXIS @ Pw.T).T
        Na = (AXIS @ N.T).T if N is not None else None
        out.append((sym, Pa, Na, U))
    return out


def simplify_group(P, N, ratio):
    """Reduces a merged, untextured triangle group to about `ratio` of its triangles."""
    import pyfqmr
    if ratio >= 1.0 or len(P) < 600:
        return P, N
    verts, inv = np.unique(P, axis=0, return_inverse=True)
    faces = inv.reshape(-1, 3)
    mesh = pyfqmr.Simplify()
    mesh.setMesh(verts.astype(np.float64), faces.astype(np.int32))
    mesh.simplify_mesh(target_count=max(64, int(len(faces) * ratio)), aggressiveness=7,
                       preserve_border=True, verbose=False)
    v, f, _ = mesh.getMesh()
    v = np.asarray(v, dtype=np.float64); f = np.asarray(f, dtype=np.int64)
    # Area-weighted vertex normals for the simplified surface.
    tri = v[f]
    fn = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    vn = np.zeros_like(v)
    for k in range(3):
        np.add.at(vn, f[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12)
    return tri.reshape(-1, 3), vn[f].reshape(-1, 3)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--ratio', type=float, default=0.35, help='triangle share kept for the body (0..1)')
    ap.add_argument('--car-root', default='car_asset/vehicles')
    ap.add_argument('--config', default='vaz2107_by_tmv/07_early_1983.pc')
    ap.add_argument('--body-dae', default='vaz2107_by_tmv/Jbeam/2107tmv.dae')
    ap.add_argument('--wheel-dae', default='common/wheels/wheels_4lug/vaz2107tmv_wheels.dae')
    ap.add_argument('--out', default='assets/models/lada_2107_tmv.glb')
    ap.add_argument('--wheelbase', type=float, default=2.65)
    ap.add_argument('--wheel-radius', type=float, default=0.31)
    ap.add_argument('--track', type=float, default=1.55)
    ap.add_argument('--max-texture', type=int, default=512)
    ap.add_argument('--no-textures', action='store_true')
    args = ap.parse_args()

    root = args.car_root
    cfg = json.load(open(os.path.join(root, args.config), encoding='utf-8'))
    paint = cfg['paints'][0]['baseColor']
    slots = {k: v for k, v in cfg['parts'].items() if v}
    main_part = cfg['mainPartName']
    need = set(slots.values()) | {main_part}
    flex = {}
    for sub in ('vaz2107_by_tmv', 'common'):
        for k, v in parse_jbeam_flex_meshes(os.path.join(root, sub), need).items():
            flex.setdefault(k, set()).update(v)

    tire_f, tire_r = slots['tire_F_13x5'], slots['tire_R_13x5']
    wheel_f, wheel_r = slots['wheel_F_4'], slots['wheel_R_4']
    brake_f, brake_r = slots.get('2107tmv_brake_F'), slots.get('2107tmv_brake_R')
    wheel_parts = {tire_f, tire_r, wheel_f, wheel_r, brake_f, brake_r}
    # Brake discs and drums sit at the origin in the DAE; JBeam places them at each hub,
    # so they are attached to the wheel assembly of their axle.
    wheel_meshes = {
        'F': flex.get(tire_f, set()) | flex.get(wheel_f, set()) | flex.get(brake_f, set()),
        'R': flex.get(tire_r, set()) | flex.get(wheel_r, set()) | flex.get(brake_r, set()),
    }
    all_wheel_mesh = wheel_meshes['F'] | wheel_meshes['R']
    body_meshes = set()
    for p in need - wheel_parts:
        body_meshes |= flex.get(p, set())
    body_meshes -= all_wheel_mesh

    mat_tex = None
    if not args.no_textures:
        # Glass and interior maps come from tmv2107_long when that folder has the same file.
        mat_tex = MaterialTextures(os.path.join(root, 'vaz2107_by_tmv', 'main.materials.json'), root,
                                   overrides=[('vaz2107_by_tmv/txt', 'tmv2107_long/txt')])

    body = Dae(os.path.join(root, args.body_dae))
    wheels = Dae(os.path.join(root, args.wheel_dae))

    # Body: every occurrence of each node (named mesh) with its world transform.
    body_prims = []
    missing_body = set(body_meshes)
    brake_mat_name = None
    for name, world, inst in body.scene_nodes:
        if name in body_meshes:
            missing_body.discard(name)
            for gid, binds in inst:
                prims = body.geometry_prims(gid)
                for sym, P, N, U in transform_prims(body, world, prims):
                    info = body.material_info(binds.get(sym, sym))
                    body_prims.append((info, P, ensure_normals(P, N), U))
        if name == '2107tmv_taillight_glass_07_L' and brake_mat_name is None:
            for gid, binds in inst:
                brake_mat_name = body.material_info(next(iter(binds.values()), ''))['name']
    if missing_body:
        print('WARNING body meshes not found:', sorted(missing_body))

    # Wheels: geometry from the wheel file (falls back to body file); both centred at origin.
    wheel_sets = {}
    for axle, names in wheel_meshes.items():
        prims_all = []
        missing = set(names)
        for src in (wheels, body):
            for name, world, inst in src.scene_nodes:
                if name in names and name in missing:
                    missing.discard(name)
                    for gid, binds in inst:
                        for sym, P, N, U in transform_prims(src, world, src.geometry_prims(gid)):
                            info = src.material_info(binds.get(sym, sym))
                            prims_all.append((info, P, ensure_normals(P, N), U))
        if missing:
            print('WARNING wheel meshes not found', axle, sorted(missing))
        wheel_sets[axle] = prims_all

    # Frame: front axle centre and rear axle centre from the body geometry (Blender space).
    def centre_y(name_list):
        pts = []
        for name, world, inst in body.scene_nodes:
            if name in name_list:
                for gid, binds in inst:
                    for sym, P, N, U in body.geometry_prims(gid):
                        pts.append((world[:3, :3] @ P.T + world[:3, 3:4]).T)
        A = np.vstack(pts)
        lo, hi = A.min(0), A.max(0)
        return (lo + hi) / 2

    front_c = centre_y(['2107tmv_hubs_F'])
    rear_c = centre_y(['2107tmv_suspension_R'])
    wb_dae = abs(rear_c[1] - front_c[1])
    s = args.wheelbase / wb_dae
    mid_y = (front_c[1] + rear_c[1]) / 2
    hub_z = front_c[2]  # same ground clearance at both axles: use the measured front hub height
    # Godot: x = -x_b, y = z_b, z = y_b.  Final = s * p + t
    t = np.array([0.0, args.wheel_radius - s * hub_z, -s * mid_y])

    # Wheel radius per axle in the wheel file, then scaled to the physics wheel radius.
    wheel_scale = {}
    wheel_nodes_geom = {}
    for axle, prims in wheel_sets.items():
        P_all = np.vstack([p[1] for p in prims])
        centre = (P_all.min(0) + P_all.max(0)) / 2
        r = np.max(np.hypot(P_all[:, 1] - centre[1], P_all[:, 2] - centre[2]))
        wheel_scale[axle] = args.wheel_radius / r
        wheel_nodes_geom[axle] = [(info, s_ * wheel_scale[axle] * (P - centre), (N * 1.0 if N is not None else None), U)
                                  for info, P, N, U in prims for s_ in [1.0]]
        # Normals are unit length and stay unchanged under uniform scale.

    # Final body placement.
    glb = Glb()
    tex_cache = {}

    def mat_for(info):
        name = info['name']
        col = list(info['color'])
        metallic, rough, blend = 0.0, 0.6, False
        low = name.lower()
        paint_part = bool(re.search(r'2_main|vaz2107tmv_main$|vaz2107tmv_main-|paint', low)) and 'detals' not in low
        if paint_part:
            col = list(paint)[:3] + [1.0]
            # The main body map is a dark rust/grime layer, not a paint mask: use the paint colour alone.
            info['texture'] = None
            metallic, rough = 0.6, 0.35
        elif 'glass' in low:
            col = [0.06, 0.09, 0.12, 0.4]
            blend, rough = True, 0.05
        elif 'chrome' in low or 'metall' in low:
            metallic, rough = 0.85, 0.25
        tex_idx = None
        if not info['texture'] and mat_tex is not None and not paint_part:
            info['texture'] = mat_tex.texture(info['name'])
        if info['texture'] and os.path.exists(info['texture']):
            key = info['texture']
            if key not in tex_cache:
                data, mime = to_png_or_jpeg_bytes(key, args.max_texture)
                tex_cache[key] = glb.add_texture(data, mime)
            tex_idx = tex_cache[key]
        return (name, tuple(round(c, 3) for c in col), tex_idx, blend, metallic, rough)

    def build_groups(prims, transform):
        groups = {}
        for info, P, N, U in prims:
            key = mat_for(info)
            if U is None and key[2] is not None:
                key = (key[0], key[1], None, key[3], key[4], key[5])
            P2 = transform(P)
            groups.setdefault(key, []).append((P2, N, U))
        out = []
        for key, items in groups.items():
            Ps = np.vstack([i[0] for i in items])
            Ns = np.vstack([i[1] for i in items])
            Us = np.vstack([i[2] for i in items]) if items[0][2] is not None else None
            out.append((key, Ps, Ns, Us))
        return out

    def material_index(key):
        name, col, tex, blend, metallic, rough = key
        return glb.material_index(name, list(col), tex, blend, metallic, rough)

    body_groups = build_groups(body_prims, lambda P: s * P + t)
    body_prim_list = []
    for key, Ps, Ns, Us in body_groups:
        if key[2] is None:  # untextured: UVs are unused, so the group can be simplified
            Ps, Ns = simplify_group(Ps, Ns, args.ratio)
            Us = None
        body_prim_list.append((material_index(key), Ps, Ns, Us))
    body_mesh = glb.add_mesh('Body', body_prim_list)
    body_node = glb.add_node('Body', mesh=body_mesh)

    # Wheels: one mesh per axle, four nodes at the physics mount points.
    track, wb, r = args.track, args.wheelbase, args.wheel_radius
    mounts = {
        'FL': (-track / 2, r, -wb / 2), 'FR': (track / 2, r, -wb / 2),
        'RL': (-track / 2, r, wb / 2), 'RR': (track / 2, r, wb / 2),
    }
    wheel_node_ids = {}
    for axle in ('F', 'R'):
        groups = build_groups([(info, P, N, U) for info, P, N, U in
                               [(g[0], g[1], g[2], g[3]) for g in wheel_nodes_geom[axle]]],
                              lambda P: P)
        prim_list = [(material_index(k), Ps, Ns, Us) for k, Ps, Ns, Us in groups]
        mesh = glb.add_mesh('Wheel_' + axle, prim_list)
        for corner in [c for c in mounts if c[0] == axle]:
            wheel_node_ids[corner] = glb.add_node('Wheel_' + corner, mesh=mesh, translation=mounts[corner])
    # Body node is the first child of the root; wheels are children of the root too.
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    glb.save(args.out, 'Lada2107')

    print('wheelbase DAE %.3f m -> scale %.4f' % (wb_dae, s))
    print('front centre (blender)', np.round(front_c, 3), 'rear centre', np.round(rear_c, 3))
    print('wheel scale F %.4f R %.4f' % (wheel_scale['F'], wheel_scale['R']))
    print('body prims %d, body materials %d, textures %d' % (len(body_prims), len(glb.materials), len(glb.textures)))
    print('brake material:', brake_mat_name)
    print('written', args.out, os.path.getsize(args.out) // 1024, 'KB')


if __name__ == '__main__':
    main()
