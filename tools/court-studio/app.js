import { buildZip } from "./zip_builder.js";

// ============================================================================
// Templates & Constants (1:1 with Godot's CourtModLoader & BarangayCourt)
// ============================================================================

const DEFAULT_COLORS = {
  floor: "#214d8f",
  key: "#ad2629",
  lines: "#f5f5f2",
  apron: "#5c5e63",
  walls: "#c2bdb0",
  roof: "#1c6347",
  steel: "#24406b",
  banner_bg: "#ebb829",
  banner_text: "#172442",
};

const COLOR_FIELDS = [
  { key: "floor", label: "Court Floor" },
  { key: "key", label: "Key / Paint" },
  { key: "lines", label: "Court Lines" },
  { key: "apron", label: "Concrete Apron" },
  { key: "walls", label: "Perimeter Walls" },
  { key: "roof", label: "Covered Roof" },
  { key: "steel", label: "Steel Trusses" },
  { key: "banner_bg", label: "Banner Bg" },
  { key: "banner_text", label: "Banner Text" },
];

const TEXTURE_SLOTS = [
  {
    key: "floor",
    title: "Court Floor Texture",
    hint: "15m × 14m playing surface (wood, painted concrete, street graphic)",
  },
  {
    key: "key",
    title: "Key / Paint Texture",
    hint: "4.9m × 5.8m painted lane area",
  },
  {
    key: "banner",
    title: "Top Barangay Banner Image",
    hint: "Wide banner (e.g. 2048×310) — replaces text banner",
  },
  {
    key: "backboard",
    title: "Backboard Logo / Decal",
    hint: "Transparent PNG looks best on the tempered glass backboard",
  },
  {
    key: "apron",
    title: "Outer Concrete Apron Texture",
    hint: "Surrounds the playing court (asphalt, concrete, tiles)",
  },
];

const TEMPLATES = {
  barangay_4k: {
    id: "custom_barangay_4k",
    name: "Custom Barangay 4K Court",
    author: "Community Modder",
    version: "1.0",
    description: "Classic golden-hour Pinoy Barangay covered half-court.",
    lighting_preset: "golden_hour",
    hoop_style: "standard",
    banner_text: "MBBL4K  •  BARANGAY COURT",
    show_roof: true,
    show_walls: true,
    show_benches: true,
    show_banner: true,
    show_court_lines: true,
    show_key_overlay: true,
    colors: { ...DEFAULT_COLORS },
  },
  bario_pogi_sk: {
    id: "bario_pogi_sk_court",
    name: "Manila — Bario Pogi SK Court",
    author: "MBBL4K (SK Council Project)",
    version: "2.0",
    description: "Authentic Pinoy Barangay Bario Pogi SK Covered Court with cyan/yellow paint and welded tubular metal lattice hoop stand.",
    lighting_preset: "noon_sun",
    hoop_style: "portable_metal_truss",
    banner_text: "BARANGAY BARIO POGI  •  SK COVERED COURT",
    show_roof: true,
    show_walls: true,
    show_benches: true,
    show_banner: true,
    show_court_lines: true,
    show_key_overlay: true,
    colors: {
      floor: "#0c91d6",
      key: "#f6cb16",
      lines: "#f5f7f8",
      apron: "#9a958b",
      walls: "#b67e43",
      roof: "#d4d8dc",
      steel: "#3d2a20",
      banner_bg: "#0e4894",
      banner_text: "#ffd626",
    },
  },
  manila_night: {
    id: "manila_night_lights",
    name: "Manila Night Streetball",
    author: "MBBL4K Sample Mod",
    version: "1.0",
    description: "Midnight asphalt streetball under bright Manila floodlights.",
    lighting_preset: "night_streetball",
    hoop_style: "standard",
    banner_text: "TONDO NIGHTS  •  STREETBALL 4K",
    show_roof: false,
    show_walls: true,
    show_benches: true,
    show_banner: true,
    show_court_lines: true,
    show_key_overlay: true,
    colors: {
      floor: "#1f242e",
      key: "#d4551f",
      lines: "#f7e048",
      apron: "#14171f",
      walls: "#2b303c",
      roof: "#1a202c",
      steel: "#3a4559",
      banner_bg: "#111622",
      banner_text: "#ffd13b",
    },
  },
  pba_arena: {
    id: "manila_pro_arena",
    name: "Manila Pro Hardwood Arena",
    author: "Community Modder",
    version: "1.0",
    description: "Bright indoor hardwood arena with pro lighting and crimson key.",
    lighting_preset: "indoor_arena",
    banner_text: "MBBL4K  •  CHAMPIONSHIP ARENA",
    show_roof: true,
    show_walls: true,
    show_benches: true,
    show_banner: true,
    show_court_lines: true,
    colors: {
      floor: "#c69253",
      key: "#9e1c24",
      lines: "#f8f8f5",
      apron: "#1b2333",
      walls: "#1f2636",
      roof: "#141926",
      steel: "#2a354d",
      banner_bg: "#9e1c24",
      banner_text: "#f8d354",
    },
  },
  blank_glb: {
    id: "custom_blender_arena",
    name: "My Custom 3D Arena",
    author: "Community Modder",
    version: "1.0",
    description: "Full custom 3D court imported from Blender (.glb) with regulation hoop & floor.",
    lighting_preset: "indoor_arena",
    banner_text: "",
    show_roof: false,
    show_walls: false,
    show_benches: false,
    show_banner: false,
    show_court_lines: false,
    colors: {
      ...DEFAULT_COLORS,
      floor: "#31394a",
      key: "#3f4a5e",
      apron: "#1d222e",
    },
  },
};

// ============================================================================
// Application State
// ============================================================================

const state = {
  manifest: {
    ...structuredClone(TEMPLATES.barangay_4k),
    textures: { floor: "", key: "", banner: "", backboard: "", apron: "" },
    custom_court_glb: "",
    custom_court_scale: [1.0, 1.0, 1.0],
    custom_court_offset: [0.0, 0.0, 0.0],
    props: [],
  },
  // Map of manifest relative path -> { bytes: Uint8Array, url: string, name: string }
  assets: new Map(),
  selectedPropIndex: -1,
};

// ============================================================================
// Three.js 3D Viewport State (loaded dynamically so offline still works!)
// ============================================================================

let THREE = null;
let OrbitControls = null;
let GLTFLoader = null;

const vp = {
  ready: false,
  scene: null,
  camera: null,
  renderer: null,
  controls: null,
  gltfLoader: null,
  textureLoader: null,
  gridHelper: null,
  sunLight: null,
  hemiLight: null,
  rimSpot: null,
  proceduralGroup: null,
  hoopGroup: null,
  backboardLogoMesh: null,
  customCourtGroup: null,
  propsGroup: null,
  selectionBox: null,
  bannerCanvas: null,
  bannerTex: null,
  loadedTexCache: new Map(),
  loadedGlbCache: new Map(),
};

// ============================================================================
// Utility Helpers
// ============================================================================

function sanitizeSlug(str) {
  return String(str || "custom_court")
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_-]+/g, "_")
    .replace(/^_+|_+$/g, "") || "custom_court";
}

function sanitizeFileName(name) {
  return String(name || "asset.bin")
    .trim()
    .replace(/[^a-zA-Z0-9._-]+/g, "_");
}

let toastTimer = null;
function showToast(msg, durationMs = 3200) {
  const el = document.getElementById("toast");
  el.textContent = msg;
  el.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove("show"), durationMs);
}

async function readFileAsset(file) {
  const buf = await file.arrayBuffer();
  const bytes = new Uint8Array(buf);
  const url = URL.createObjectURL(new Blob([bytes]));
  return { bytes, url, name: file.name };
}

function setAsset(relPath, assetObj) {
  const prev = state.assets.get(relPath);
  if (prev && prev.url) {
    URL.revokeObjectURL(prev.url);
  }
  state.assets.set(relPath, assetObj);
  vp.loadedTexCache.delete(relPath);
  vp.loadedGlbCache.delete(relPath);
}

function removeAssetIfUnused(relPath) {
  if (!relPath) return;
  const m = state.manifest;
  const stillUsed =
    Object.values(m.textures).includes(relPath) ||
    m.custom_court_glb === relPath ||
    m.props.some((p) => p.file === relPath);
  if (!stillUsed) {
    const prev = state.assets.get(relPath);
    if (prev && prev.url) URL.revokeObjectURL(prev.url);
    state.assets.delete(relPath);
    vp.loadedTexCache.delete(relPath);
    vp.loadedGlbCache.delete(relPath);
  }
}

function getCleanManifestForExport() {
  const m = structuredClone(state.manifest);
  m.id = sanitizeSlug(m.id);
  return m;
}

// ============================================================================
// UI Initialization & Two-Way Binding
// ============================================================================

function initTabs() {
  const buttons = document.querySelectorAll(".tab-btn");
  const panes = document.querySelectorAll(".tab-pane");
  buttons.forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = btn.dataset.tab;
      buttons.forEach((b) => b.classList.toggle("active", b === btn));
      panes.forEach((p) => p.classList.toggle("active", p.id === `tab-${target}`));
    });
  });
}

function buildColorUI() {
  const grid = document.getElementById("color-grid");
  grid.innerHTML = "";
  for (const item of COLOR_FIELDS) {
    const chip = document.createElement("div");
    chip.className = "color-chip";
    chip.innerHTML = `
      <input type="color" id="col-${item.key}" value="${state.manifest.colors[item.key]}" />
      <div class="color-meta">
        <strong>${item.label}</strong>
        <code id="hex-${item.key}">${state.manifest.colors[item.key]}</code>
      </div>
    `;
    const input = chip.querySelector("input");
    const hex = chip.querySelector("code");
    input.addEventListener("input", () => {
      state.manifest.colors[item.key] = input.value;
      hex.textContent = input.value;
      onManifestChanged({ rebuildCourt: true });
    });
    grid.appendChild(chip);
  }
}

function buildTextureUI() {
  const container = document.getElementById("texture-slots");
  container.innerHTML = "";
  for (const slot of TEXTURE_SLOTS) {
    const card = document.createElement("div");
    card.className = "tex-slot";
    card.dataset.slot = slot.key;
    card.innerHTML = `
      <div class="tex-slot-header">
        <div>
          <div class="tex-slot-title">${slot.title}</div>
          <div class="tex-slot-hint">${slot.hint}</div>
        </div>
      </div>
      <div class="tex-slot-body">
        <div class="tex-thumb" id="thumb-${slot.key}">No Img</div>
        <div class="tex-slot-controls">
          <div class="file-name empty" id="texname-${slot.key}">Using solid color</div>
          <div class="slot-btn-row">
            <button class="btn btn-sm btn-cyan" id="btn-pick-tex-${slot.key}">Upload Image</button>
            <button class="btn btn-sm btn-danger" id="btn-clear-tex-${slot.key}">Clear</button>
          </div>
        </div>
      </div>
      <input class="hidden-input" id="input-tex-${slot.key}" type="file" accept=".png,.jpg,.jpeg,.webp,image/png,image/jpeg,image/webp" />
    `;

    const fileInput = card.querySelector(`#input-tex-${slot.key}`);
    card.querySelector(`#btn-pick-tex-${slot.key}`).addEventListener("click", () => fileInput.click());
    card.querySelector(`#btn-clear-tex-${slot.key}`).addEventListener("click", () => {
      const oldPath = state.manifest.textures[slot.key];
      state.manifest.textures[slot.key] = "";
      removeAssetIfUnused(oldPath);
      syncUIFromState();
      onManifestChanged({ rebuildCourt: true });
    });

    const handleFile = async (file) => {
      if (!file) return;
      const oldPath = state.manifest.textures[slot.key];
      const ext = (file.name.split(".").pop() || "png").toLowerCase();
      const relPath = `textures/${slot.key}.${ext}`;
      const asset = await readFileAsset(file);
      setAsset(relPath, asset);
      state.manifest.textures[slot.key] = relPath;
      if (oldPath && oldPath !== relPath) removeAssetIfUnused(oldPath);
      syncUIFromState();
      onManifestChanged({ rebuildCourt: true });
      showToast(`Loaded ${slot.title}: ${file.name}`);
    };

    fileInput.addEventListener("change", (e) => {
      handleFile(e.target.files[0]);
      fileInput.value = "";
    });

    card.addEventListener("dragover", (e) => {
      e.preventDefault();
      card.classList.add("drag-over");
    });
    card.addEventListener("dragleave", () => card.classList.remove("drag-over"));
    card.addEventListener("drop", (e) => {
      e.preventDefault();
      card.classList.remove("drag-over");
      const file = e.dataTransfer.files[0];
      if (file) handleFile(file);
    });

    container.appendChild(card);
  }
}

function initFormBindings() {
  const bindText = (id, key, opts = {}) => {
    const el = document.getElementById(id);
    el.addEventListener("input", () => {
      state.manifest[key] = opts.slug ? sanitizeSlug(el.value) : el.value;
      onManifestChanged({ rebuildCourt: Boolean(opts.rebuildCourt) });
    });
  };
  bindText("f-id", "id");
  bindText("f-name", "name");
  bindText("f-author", "author");
  bindText("f-version", "version");
  bindText("f-desc", "description");
  bindText("f-banner-text", "banner_text", { rebuildCourt: true });

  document.getElementById("f-lighting").addEventListener("change", (e) => {
    state.manifest.lighting_preset = e.target.value;
    onManifestChanged({ updateLighting: true });
  });

  document.getElementById("f-hoop-style").addEventListener("change", (e) => {
    state.manifest.hoop_style = e.target.value;
    onManifestChanged({ rebuildCourt: true });
  });

  const bindToggle = (id, key) => {
    const el = document.getElementById(id);
    el.addEventListener("change", () => {
      state.manifest[key] = el.checked;
      onManifestChanged({ rebuildCourt: true });
    });
  };
  bindToggle("t-roof", "show_roof");
  bindToggle("t-walls", "show_walls");
  bindToggle("t-benches", "show_benches");
  bindToggle("t-banner", "show_banner");
  bindToggle("t-lines", "show_court_lines");
  bindToggle("t-key-overlay", "show_key_overlay");

  document.getElementById("btn-reset-colors").addEventListener("click", () => {
    state.manifest.colors = { ...DEFAULT_COLORS };
    syncUIFromState();
    onManifestChanged({ rebuildCourt: true });
    showToast("Reset palette to Barangay 4K defaults");
  });

  // Template Selector
  document.getElementById("template-select").addEventListener("change", (e) => {
    const key = e.target.value;
    if (!key || !TEMPLATES[key]) return;
    const tpl = structuredClone(TEMPLATES[key]);
    state.manifest = {
      ...state.manifest,
      ...tpl,
    };
    e.target.value = "";
    syncUIFromState();
    onManifestChanged({ rebuildCourt: true, updateLighting: true });
    showToast(`Loaded template: ${tpl.name}`);
  });

  // Custom Court GLB Upload
  const courtInput = document.getElementById("input-court-glb");
  const courtDrop = document.getElementById("custom-court-dropzone");

  const handleCourtGlb = async (file) => {
    if (!file) return;
    const oldPath = state.manifest.custom_court_glb;
    const relPath = `models/${sanitizeFileName(file.name)}`;
    const asset = await readFileAsset(file);
    setAsset(relPath, asset);
    state.manifest.custom_court_glb = relPath;
    if (oldPath && oldPath !== relPath) removeAssetIfUnused(oldPath);
    syncUIFromState();
    onManifestChanged({ reloadCustomCourt: true });
    showToast(`Loaded custom 3D court: ${file.name}`);
  };

  document.getElementById("btn-pick-court-glb").addEventListener("click", () => courtInput.click());
  courtInput.addEventListener("change", (e) => {
    handleCourtGlb(e.target.files[0]);
    courtInput.value = "";
  });
  courtDrop.addEventListener("dragover", (e) => {
    e.preventDefault();
    courtDrop.classList.add("drag-over");
  });
  courtDrop.addEventListener("dragleave", () => courtDrop.classList.remove("drag-over"));
  courtDrop.addEventListener("drop", (e) => {
    e.preventDefault();
    courtDrop.classList.remove("drag-over");
    handleCourtGlb(e.dataTransfer.files[0]);
  });

  document.getElementById("btn-clear-court-glb").addEventListener("click", () => {
    const oldPath = state.manifest.custom_court_glb;
    state.manifest.custom_court_glb = "";
    removeAssetIfUnused(oldPath);
    syncUIFromState();
    onManifestChanged({ reloadCustomCourt: true });
  });

  document.getElementById("btn-hide-procedural").addEventListener("click", () => {
    state.manifest.show_roof = false;
    state.manifest.show_walls = false;
    state.manifest.show_benches = false;
    state.manifest.show_banner = false;
    syncUIFromState();
    onManifestChanged({ rebuildCourt: true });
    showToast("Hidden procedural roof, walls, benches & banner");
  });

  // Custom Court Transform Inputs
  const ccFields = [
    ["cc-sx", "custom_court_scale", 0],
    ["cc-sy", "custom_court_scale", 1],
    ["cc-sz", "custom_court_scale", 2],
    ["cc-ox", "custom_court_offset", 0],
    ["cc-oy", "custom_court_offset", 1],
    ["cc-oz", "custom_court_offset", 2],
  ];
  for (const [id, field, idx] of ccFields) {
    document.getElementById(id).addEventListener("input", (e) => {
      const val = parseFloat(e.target.value);
      state.manifest[field][idx] = Number.isFinite(val) ? val : (field.includes("scale") ? 1 : 0);
      onManifestChanged({ updateCustomCourtTransform: true });
    });
  }

  // Props GLB Upload & Inspector
  const propInput = document.getElementById("input-prop-glb");
  document.getElementById("btn-add-prop-glb").addEventListener("click", () => propInput.click());
  propInput.addEventListener("change", async (e) => {
    for (const file of Array.from(e.target.files)) {
      const cleanName = sanitizeFileName(file.name);
      const relPath = `props/${cleanName}`;
      const asset = await readFileAsset(file);
      setAsset(relPath, asset);
      const baseName = cleanName.replace(/\.(glb|gltf)$/i, "");
      state.manifest.props.push({
        name: baseName,
        file: relPath,
        position: [0.0, 0.0, 2.0],
        rotation_deg: [0.0, 0.0, 0.0],
        scale: [1.0, 1.0, 1.0],
      });
      state.selectedPropIndex = state.manifest.props.length - 1;
    }
    propInput.value = "";
    syncUIFromState();
    onManifestChanged({ reloadProps: true });
    showToast("Added custom 3D prop!");
  });

  const bindPropVec = (id, key, idx) => {
    document.getElementById(id).addEventListener("input", (e) => {
      const prop = state.manifest.props[state.selectedPropIndex];
      if (!prop) return;
      const val = parseFloat(e.target.value);
      prop[key][idx] = Number.isFinite(val) ? val : (key === "scale" ? 1 : 0);
      onManifestChanged({ updatePropTransforms: true });
    });
  };
  document.getElementById("prop-name").addEventListener("input", (e) => {
    const prop = state.manifest.props[state.selectedPropIndex];
    if (!prop) return;
    prop.name = e.target.value;
    renderPropList();
    updateManifestPreview();
  });
  bindPropVec("prop-px", "position", 0);
  bindPropVec("prop-py", "position", 1);
  bindPropVec("prop-pz", "position", 2);
  bindPropVec("prop-rx", "rotation_deg", 0);
  bindPropVec("prop-ry", "rotation_deg", 1);
  bindPropVec("prop-rz", "rotation_deg", 2);
  bindPropVec("prop-sx", "scale", 0);
  bindPropVec("prop-sy", "scale", 1);
  bindPropVec("prop-sz", "scale", 2);

  document.getElementById("btn-dup-prop").addEventListener("click", () => {
    const prop = state.manifest.props[state.selectedPropIndex];
    if (!prop) return;
    const copy = structuredClone(prop);
    copy.name = `${prop.name}_copy`;
    copy.position[0] = Number((copy.position[0] + 1.5).toFixed(2));
    state.manifest.props.push(copy);
    state.selectedPropIndex = state.manifest.props.length - 1;
    syncUIFromState();
    onManifestChanged({ reloadProps: true });
  });

  document.getElementById("btn-del-prop").addEventListener("click", () => {
    if (state.selectedPropIndex < 0) return;
    const removed = state.manifest.props.splice(state.selectedPropIndex, 1)[0];
    state.selectedPropIndex = Math.min(state.selectedPropIndex, state.manifest.props.length - 1);
    if (removed) removeAssetIfUnused(removed.file);
    syncUIFromState();
    onManifestChanged({ reloadProps: true });
  });

  // Manifest Drawer Toggle & Copy
  document.getElementById("drawer-header").addEventListener("click", (e) => {
    if (e.target.closest("#btn-copy-json")) return;
    document.getElementById("manifest-drawer").classList.toggle("open");
  });
  document.getElementById("btn-copy-json").addEventListener("click", async () => {
    const json = JSON.stringify(getCleanManifestForExport(), null, 2);
    try {
      await navigator.clipboard.writeText(json);
      showToast("Copied court_manifest.json to clipboard!");
    } catch {
      showToast("Open the JSON drawer below to copy manually.");
    }
  });

  // Topbar Import / Install / Export
  document.getElementById("btn-import-folder").addEventListener("click", () => {
    document.getElementById("input-import-folder").click();
  });
  document.getElementById("input-import-folder").addEventListener("change", handleImportFolder);
  document.getElementById("btn-install-folder").addEventListener("click", handleDirectInstallToMods);
  document.getElementById("btn-export-zip").addEventListener("click", handleExportZip);

  // Camera Preset Buttons
  document.querySelectorAll(".cam-btn[data-cam]").forEach((btn) => {
    btn.addEventListener("click", () => {
      document.querySelectorAll(".cam-btn[data-cam]").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      setCameraPreset(btn.dataset.cam);
    });
  });

  document.getElementById("btn-toggle-grid").addEventListener("click", (e) => {
    if (!vp.gridHelper) return;
    vp.gridHelper.visible = !vp.gridHelper.visible;
    e.currentTarget.classList.toggle("active", vp.gridHelper.visible);
  });
}

function syncUIFromState() {
  const m = state.manifest;
  document.getElementById("f-id").value = m.id;
  document.getElementById("f-name").value = m.name;
  document.getElementById("f-author").value = m.author;
  document.getElementById("f-version").value = m.version;
  document.getElementById("f-desc").value = m.description;
  document.getElementById("f-lighting").value = m.lighting_preset;
  document.getElementById("f-hoop-style").value = m.hoop_style || "standard";
  document.getElementById("f-banner-text").value = m.banner_text;

  document.getElementById("t-roof").checked = Boolean(m.show_roof);
  document.getElementById("t-walls").checked = Boolean(m.show_walls);
  document.getElementById("t-benches").checked = Boolean(m.show_benches);
  document.getElementById("t-banner").checked = Boolean(m.show_banner);
  document.getElementById("t-lines").checked = Boolean(m.show_court_lines);
  document.getElementById("t-key-overlay").checked = m.show_key_overlay !== false;

  // Colors
  for (const item of COLOR_FIELDS) {
    const val = m.colors[item.key] || DEFAULT_COLORS[item.key];
    const colEl = document.getElementById(`col-${item.key}`);
    const hexEl = document.getElementById(`hex-${item.key}`);
    if (colEl) colEl.value = val;
    if (hexEl) hexEl.textContent = val;
  }

  // Textures
  for (const slot of TEXTURE_SLOTS) {
    const relPath = m.textures[slot.key] || "";
    const thumb = document.getElementById(`thumb-${slot.key}`);
    const nameEl = document.getElementById(`texname-${slot.key}`);
    const asset = state.assets.get(relPath);
    if (relPath && asset) {
      thumb.innerHTML = `<img src="${asset.url}" alt="${slot.title}" />`;
      nameEl.textContent = relPath;
      nameEl.classList.remove("empty");
    } else if (relPath) {
      thumb.textContent = "Linked";
      nameEl.textContent = `${relPath} (path only)`;
      nameEl.classList.remove("empty");
    } else {
      thumb.textContent = "No Img";
      nameEl.textContent = "Using solid color";
      nameEl.classList.add("empty");
    }
  }

  // Custom Court GLB
  const glbLabel = document.getElementById("court-glb-filename");
  if (m.custom_court_glb) {
    glbLabel.textContent = m.custom_court_glb;
    glbLabel.classList.remove("empty");
  } else {
    glbLabel.textContent = "No custom court GLB uploaded";
    glbLabel.classList.add("empty");
  }

  document.getElementById("cc-sx").value = m.custom_court_scale[0];
  document.getElementById("cc-sy").value = m.custom_court_scale[1];
  document.getElementById("cc-sz").value = m.custom_court_scale[2];
  document.getElementById("cc-ox").value = m.custom_court_offset[0];
  document.getElementById("cc-oy").value = m.custom_court_offset[1];
  document.getElementById("cc-oz").value = m.custom_court_offset[2];

  renderPropList();
  renderPropInspector();
  updateManifestPreview();
}

function renderPropList() {
  const list = document.getElementById("prop-list");
  list.innerHTML = "";
  if (state.manifest.props.length === 0) {
    list.innerHTML = `<div style="color:var(--text-dim);font-size:11.5px;padding:4px 0;">No custom props added yet. Upload any Blender <code>.glb</code> (bleachers, jeepney, scoreboard, floodlights, crowd).</div>`;
    return;
  }
  state.manifest.props.forEach((prop, idx) => {
    const row = document.createElement("div");
    row.className = "prop-item" + (idx === state.selectedPropIndex ? " selected" : "");
    row.innerHTML = `
      <div class="prop-item-info">
        <strong>${prop.name || "Prop " + (idx + 1)}</strong>
        <span>${prop.file} · pos [${prop.position.join(", ")}]</span>
      </div>
    `;
    row.addEventListener("click", () => {
      state.selectedPropIndex = idx;
      renderPropList();
      renderPropInspector();
      updateSelectionHighlight();
    });
    list.appendChild(row);
  });
}

function renderPropInspector() {
  const box = document.getElementById("prop-inspector");
  const prop = state.manifest.props[state.selectedPropIndex];
  if (!prop) {
    box.style.display = "none";
    return;
  }
  box.style.display = "flex";
  document.getElementById("prop-name").value = prop.name || "";
  document.getElementById("prop-px").value = prop.position[0];
  document.getElementById("prop-py").value = prop.position[1];
  document.getElementById("prop-pz").value = prop.position[2];
  document.getElementById("prop-rx").value = prop.rotation_deg[0];
  document.getElementById("prop-ry").value = prop.rotation_deg[1];
  document.getElementById("prop-rz").value = prop.rotation_deg[2];
  document.getElementById("prop-sx").value = prop.scale[0];
  document.getElementById("prop-sy").value = prop.scale[1];
  document.getElementById("prop-sz").value = prop.scale[2];
}

function updateManifestPreview() {
  const clean = getCleanManifestForExport();
  document.getElementById("manifest-pre").textContent = JSON.stringify(clean, null, 2);
  document.getElementById("asset-count-badge").textContent =
    `${state.assets.size} uploaded asset${state.assets.size === 1 ? "" : "s"}`;
}

function onManifestChanged(opts = {}) {
  updateManifestPreview();
  if (!vp.ready) return;
  if (opts.updateLighting) applyLightingPreset();
  if (opts.rebuildCourt) rebuildProceduralCourt();
  if (opts.reloadCustomCourt) syncCustomCourtGlb();
  if (opts.updateCustomCourtTransform) applyCustomCourtTransform();
  if (opts.reloadProps) syncPropsGlb();
  if (opts.updatePropTransforms) {
    applyPropTransforms();
    renderPropList();
  }
}

// ============================================================================
// Import / Direct Folder Install / Offline ZIP Export
// ============================================================================

async function handleImportFolder(e) {
  const files = Array.from(e.target.files || []);
  e.target.value = "";
  if (files.length === 0) return;

  const manifestFile = files.find((f) => f.name === "court_manifest.json");
  if (!manifestFile) {
    showToast("No court_manifest.json found in selected folder.");
    return;
  }

  let parsed;
  try {
    parsed = JSON.parse(await manifestFile.text());
  } catch {
    showToast("Invalid JSON in court_manifest.json.");
    return;
  }

  // Figure out relative prefix from webkitRelativePath
  const relManifest = manifestFile.webkitRelativePath || "court_manifest.json";
  const prefix = relManifest.includes("/")
    ? relManifest.slice(0, relManifest.lastIndexOf("/") + 1)
    : "";

  // Clear old assets
  for (const asset of state.assets.values()) {
    if (asset.url) URL.revokeObjectURL(asset.url);
  }
  state.assets.clear();
  vp.loadedTexCache.clear();
  vp.loadedGlbCache.clear();

  // Merge manifest with defaults
  const base = structuredClone(TEMPLATES.barangay_4k);
  state.manifest = {
    ...base,
    ...parsed,
    colors: { ...DEFAULT_COLORS, ...(parsed.colors || {}) },
    textures: {
      floor: "",
      key: "",
      banner: "",
      backboard: "",
      apron: "",
      ...(parsed.textures || {}),
    },
    custom_court_glb: parsed.custom_court_glb || "",
    custom_court_scale: Array.isArray(parsed.custom_court_scale) ? parsed.custom_court_scale : [1, 1, 1],
    custom_court_offset: Array.isArray(parsed.custom_court_offset) ? parsed.custom_court_offset : [0, 0, 0],
    props: Array.isArray(parsed.props) ? parsed.props : [],
  };

  // Load all non-manifest files into state.assets
  for (const file of files) {
    if (file === manifestFile) continue;
    const rawRel = file.webkitRelativePath || file.name;
    const rel = rawRel.startsWith(prefix) ? rawRel.slice(prefix.length) : rawRel;
    if (!rel) continue;
    const asset = await readFileAsset(file);
    setAsset(rel, asset);
  }

  state.selectedPropIndex = state.manifest.props.length > 0 ? 0 : -1;
  syncUIFromState();
  onManifestChanged({
    rebuildCourt: true,
    updateLighting: true,
    reloadCustomCourt: true,
    reloadProps: true,
  });
  showToast(`Imported court mod "${state.manifest.name}" (${state.assets.size} assets)`);
}

function collectPackFiles() {
  const manifest = getCleanManifestForExport();
  const files = [
    {
      path: "court_manifest.json",
      data: JSON.stringify(manifest, null, 2) + "\n",
    },
  ];
  for (const [relPath, asset] of state.assets.entries()) {
    files.push({ path: relPath, data: asset.bytes });
  }
  return { manifest, files };
}

async function handleExportZip() {
  const { manifest, files } = collectPackFiles();
  const zipBytes = buildZip(files);
  const blob = new Blob([zipBytes], { type: "application/zip" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `${manifest.id}.zip`;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 4000);
  showToast(`Exported ${manifest.id}.zip (${files.length} files) — drop into mods/courts/ and press F1 in-game!`);
}

async function handleDirectInstallToMods() {
  if (typeof window.showDirectoryPicker !== "function") {
    showToast("Direct folder install requires Chrome or Edge on localhost. Use Export .ZIP instead!");
    return;
  }

  try {
    const rootHandle = await window.showDirectoryPicker({ mode: "readwrite" });
    const { manifest, files } = collectPackFiles();
    const modDir = await rootHandle.getDirectoryHandle(manifest.id, { create: true });

    for (const entry of files) {
      const parts = entry.path.split("/");
      let dir = modDir;
      for (let i = 0; i < parts.length - 1; i++) {
        dir = await dir.getDirectoryHandle(parts[i], { create: true });
      }
      const fileHandle = await dir.getFileHandle(parts[parts.length - 1], { create: true });
      const writable = await fileHandle.createWritable();
      await writable.write(entry.data);
      await writable.close();
    }

    showToast(`Installed to ${rootHandle.name}/${manifest.id}/! Press F1 -> Rescan Mods in MBBL4K.`);
  } catch (err) {
    if (err && err.name === "AbortError") return;
    console.error(err);
    showToast("Could not write folder — try Export .ZIP Mod Pack instead.");
  }
}

// ============================================================================
// Three.js Live 3D Court Renderer
// ============================================================================

async function initThree() {
  const wrap = document.getElementById("viewport-canvas-wrap");
  try {
    THREE = await import("three");
    const orbitMod = await import("three/addons/controls/OrbitControls.js");
    const gltfMod = await import("three/addons/loaders/GLTFLoader.js");
    OrbitControls = orbitMod.OrbitControls;
    GLTFLoader = gltfMod.GLTFLoader;
  } catch (err) {
    console.warn("Three.js CDN load failed (offline mode):", err);
    document.getElementById("offline-banner").classList.add("visible");
    return;
  }

  vp.scene = new THREE.Scene();
  vp.camera = new THREE.PerspectiveCamera(48, wrap.clientWidth / Math.max(1, wrap.clientHeight), 0.1, 200);

  vp.renderer = new THREE.WebGLRenderer({ antialias: true });
  vp.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  vp.renderer.setSize(wrap.clientWidth, wrap.clientHeight);
  vp.renderer.shadowMap.enabled = true;
  vp.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  vp.renderer.toneMapping = THREE.ACESFilmicToneMapping;
  vp.renderer.toneMappingExposure = 1.05;
  wrap.appendChild(vp.renderer.domElement);

  vp.controls = new OrbitControls(vp.camera, vp.renderer.domElement);
  vp.controls.enableDamping = true;
  vp.controls.dampingFactor = 0.08;
  vp.controls.maxPolarAngle = Math.PI * 0.49;

  vp.gltfLoader = new GLTFLoader();
  vp.textureLoader = new THREE.TextureLoader();

  // Lights
  vp.hemiLight = new THREE.HemisphereLight(0xfff1d6, 0x3b4860, 0.85);
  vp.scene.add(vp.hemiLight);

  vp.sunLight = new THREE.DirectionalLight(0xffe0b2, 1.8);
  vp.sunLight.position.set(14, 18, 12);
  vp.sunLight.castShadow = true;
  vp.sunLight.shadow.mapSize.set(2048, 2048);
  vp.sunLight.shadow.camera.near = 2;
  vp.sunLight.shadow.camera.far = 65;
  const d = 18;
  vp.sunLight.shadow.camera.left = -d;
  vp.sunLight.shadow.camera.right = d;
  vp.sunLight.shadow.camera.top = d;
  vp.sunLight.shadow.camera.bottom = -d;
  vp.scene.add(vp.sunLight);

  vp.rimSpot = new THREE.SpotLight(0xfff4d9, 0, 35, Math.PI * 0.35, 0.5, 1.2);
  vp.rimSpot.position.set(0, 12, -1);
  vp.rimSpot.target.position.set(0, 0, -4.5);
  vp.scene.add(vp.rimSpot);
  vp.scene.add(vp.rimSpot.target);

  // Reference Grid (off by default)
  vp.gridHelper = new THREE.GridHelper(30, 30, 0x38bdf8, 0x1e2b42);
  vp.gridHelper.position.y = 0.015;
  vp.gridHelper.visible = false;
  vp.scene.add(vp.gridHelper);

  // Groups
  vp.proceduralGroup = new THREE.Group();
  vp.hoopGroup = new THREE.Group();
  vp.customCourtGroup = new THREE.Group();
  vp.propsGroup = new THREE.Group();
  vp.scene.add(vp.proceduralGroup, vp.hoopGroup, vp.customCourtGroup, vp.propsGroup);

  vp.ready = true;
  buildRegulationHoop();
  applyLightingPreset();
  rebuildProceduralCourt();
  setCameraPreset("2k");

  // Resize observer
  const ro = new ResizeObserver(() => {
    const w = wrap.clientWidth;
    const h = Math.max(1, wrap.clientHeight);
    vp.camera.aspect = w / h;
    vp.camera.updateProjectionMatrix();
    vp.renderer.setSize(w, h);
  });
  ro.observe(wrap);

  // Animation loop
  const animate = () => {
    requestAnimationFrame(animate);
    vp.controls.update();
    vp.renderer.render(vp.scene, vp.camera);
  };
  animate();
}

function setCameraPreset(preset) {
  if (!vp.ready) return;
  if (preset === "2k") {
    vp.camera.position.set(0, 6.2, 10.5);
    vp.controls.target.set(0, 1.6, -4.2);
  } else if (preset === "broadcast") {
    vp.camera.position.set(13.5, 6.8, 4.2);
    vp.controls.target.set(0, 1.5, -2.5);
  } else if (preset === "top") {
    vp.camera.position.set(0, 21.5, 0.01);
    vp.controls.target.set(0, 0, -0.8);
  } else if (preset === "hoop") {
    vp.camera.position.set(3.2, 4.0, -1.6);
    vp.controls.target.set(0, 3.15, -5.55);
  }
  vp.controls.update();
}

function applyLightingPreset() {
  if (!vp.ready) return;
  const preset = state.manifest.lighting_preset;
  if (preset === "night_streetball") {
    vp.scene.background = new THREE.Color(0x0b1121);
    vp.scene.fog = new THREE.Fog(0x0b1121, 24, 60);
    vp.hemiLight.color.setHex(0x526b9c);
    vp.hemiLight.groundColor.setHex(0x161c2c);
    vp.hemiLight.intensity = 0.65;
    vp.sunLight.color.setHex(0xd6e6ff);
    vp.sunLight.intensity = 1.05;
    vp.sunLight.position.set(-8, 16, 10);
    vp.rimSpot.intensity = 55;
  } else if (preset === "noon_sun") {
    vp.scene.background = new THREE.Color(0x88c7f7);
    vp.scene.fog = new THREE.Fog(0x9bd2fa, 34, 85);
    vp.hemiLight.color.setHex(0xdcf0ff);
    vp.hemiLight.groundColor.setHex(0x6e737b);
    vp.hemiLight.intensity = 1.0;
    vp.sunLight.color.setHex(0xffffff);
    vp.sunLight.intensity = 2.15;
    vp.sunLight.position.set(8, 24, 9);
    vp.rimSpot.intensity = 0;
  } else if (preset === "indoor_arena") {
    vp.scene.background = new THREE.Color(0x161c29);
    vp.scene.fog = new THREE.Fog(0x161c29, 30, 75);
    vp.hemiLight.color.setHex(0xfff5e4);
    vp.hemiLight.groundColor.setHex(0x283042);
    vp.hemiLight.intensity = 0.95;
    vp.sunLight.color.setHex(0xfff8ed);
    vp.sunLight.intensity = 1.65;
    vp.sunLight.position.set(4, 22, 6);
    vp.rimSpot.intensity = 45;
  } else {
    // golden_hour
    vp.scene.background = new THREE.Color(0xdc9a68);
    vp.scene.fog = new THREE.Fog(0xdc9a68, 30, 80);
    vp.hemiLight.color.setHex(0xffdfc2);
    vp.hemiLight.groundColor.setHex(0x4a4350);
    vp.hemiLight.intensity = 0.85;
    vp.sunLight.color.setHex(0xffcc88);
    vp.sunLight.intensity = 2.0;
    vp.sunLight.position.set(16, 13, 12);
    vp.rimSpot.intensity = 0;
  }
}

function getThreeTexture(relPath) {
  if (!relPath) return null;
  if (vp.loadedTexCache.has(relPath)) return vp.loadedTexCache.get(relPath);
  const asset = state.assets.get(relPath);
  if (!asset) return null;
  const tex = vp.textureLoader.load(asset.url);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 8;
  vp.loadedTexCache.set(relPath, tex);
  return tex;
}

function makeBannerCanvasTexture(text, bgHex, fgHex) {
  if (!vp.bannerCanvas) {
    vp.bannerCanvas = document.createElement("canvas");
    vp.bannerCanvas.width = 1024;
    vp.bannerCanvas.height = 160;
  }
  const ctx = vp.bannerCanvas.getContext("2d");
  ctx.fillStyle = bgHex || "#ebb829";
  ctx.fillRect(0, 0, 1024, 160);

  // Subtle top/bottom accent stripes
  ctx.fillStyle = fgHex || "#172442";
  ctx.fillRect(0, 0, 1024, 12);
  ctx.fillRect(0, 148, 1024, 12);

  ctx.fillStyle = fgHex || "#172442";
  ctx.font = "900 54px Inter, Segoe UI, sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText(text || "MBBL4K  •  BARANGAY COURT", 512, 82);

  if (vp.bannerTex) vp.bannerTex.dispose();
  vp.bannerTex = new THREE.CanvasTexture(vp.bannerCanvas);
  vp.bannerTex.colorSpace = THREE.SRGBColorSpace;
  return vp.bannerTex;
}

function addThreePipe(parent, p0, p1, radius, mat) {
  const v0 = new THREE.Vector3(...p0);
  const v1 = new THREE.Vector3(...p1);
  const diff = new THREE.Vector3().subVectors(v1, v0);
  const len = diff.length();
  if (len < 0.001) return;
  const mesh = new THREE.Mesh(new THREE.CylinderGeometry(radius, radius, len, 8), mat);
  mesh.position.copy(v0).add(v1).multiplyScalar(0.5);
  mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), diff.normalize());
  mesh.castShadow = true;
  parent.add(mesh);
}

function buildRegulationHoop() {
  disposeGroup(vp.hoopGroup);
  const isTruss = state.manifest.hoop_style === "portable_metal_truss";

  if (isTruss) {
    // Pinoy portable welded galvanized steel tubular lattice truss stand
    const steelMat = new THREE.MeshStandardMaterial({ color: 0xaab4be, roughness: 0.42, metalness: 0.72 });
    const rustMat = new THREE.MeshStandardMaterial({ color: 0x8a4b2a, roughness: 0.78, metalness: 0.35 });
    const concMat = new THREE.MeshStandardMaterial({ color: 0x76746e, roughness: 0.94 });
    const wheelMat = new THREE.MeshStandardMaterial({ color: 0x1d2024, roughness: 0.85 });

    const hw = 0.62;
    const zF = -7.20;
    const zB = -8.48;
    const zTB = -8.10;
    const y0 = 0.13;
    const yM = 1.12;
    const yTF = 2.15;
    const yTB = 2.02;

    for (const sx of [-hw, hw]) {
      for (const sz of [zF, zB]) {
        const w = new THREE.Mesh(new THREE.CylinderGeometry(0.068, 0.068, 0.05, 12), wheelMat);
        w.rotation.z = Math.PI / 2;
        w.position.set(sx, 0.068, sz);
        vp.hoopGroup.add(w);
      }
    }

    addThreePipe(vp.hoopGroup, [-hw, y0, zF], [hw, y0, zF], 0.032, steelMat);
    addThreePipe(vp.hoopGroup, [-hw, y0, zB], [hw, y0, zB], 0.032, steelMat);
    addThreePipe(vp.hoopGroup, [-hw, y0, zF], [-hw, y0, zB], 0.032, steelMat);
    addThreePipe(vp.hoopGroup, [hw, y0, zF], [hw, y0, zB], 0.032, steelMat);

    // Concrete counterweight blocks
    for (let r = 0; r < 3; r++) {
      const blk = new THREE.Mesh(new THREE.BoxGeometry(1.16, 0.14, 0.54), concMat);
      blk.position.set(0, y0 + 0.10 + r * 0.155, zB + 0.34);
      vp.hoopGroup.add(blk);
    }

    for (const sx of [-hw, hw]) {
      const pFB = [sx, y0, zF];
      const pBB = [sx, y0, zB];
      const pFM = [sx, yM, zF];
      const pBM = [sx, yM, (zB + zTB) * 0.5];
      const pFT = [sx, yTF, zF];
      const pBT = [sx, yTB, zTB];
      addThreePipe(vp.hoopGroup, pFB, pFT, 0.032, steelMat);
      addThreePipe(vp.hoopGroup, pBB, pBT, 0.032, steelMat);
      addThreePipe(vp.hoopGroup, pFM, pBM, 0.02, steelMat);
      addThreePipe(vp.hoopGroup, pFT, pBT, 0.03, steelMat);
      addThreePipe(vp.hoopGroup, pFB, pBM, 0.02, steelMat);
      addThreePipe(vp.hoopGroup, pBB, pFM, 0.02, rustMat);
      addThreePipe(vp.hoopGroup, pFM, pBT, 0.02, steelMat);
      addThreePipe(vp.hoopGroup, pBM, pFT, 0.02, rustMat);

      // Angled truss boom up to backboard
      const xBB = sx > 0 ? 0.56 : -0.56;
      const l0 = new THREE.Vector3(sx, yTF, zF);
      const l1 = new THREE.Vector3(xBB, 3.01, -5.88);
      const u0 = new THREE.Vector3(sx, yTB, zTB);
      const u1 = new THREE.Vector3(xBB, 3.77, -5.88);
      addThreePipe(vp.hoopGroup, l0.toArray(), l1.toArray(), 0.032, steelMat);
      addThreePipe(vp.hoopGroup, u0.toArray(), u1.toArray(), 0.032, rustMat);
      for (let i = 0; i < 4; i++) {
        const t0 = i / 4;
        const t1 = (i + 1) / 4;
        const pa = new THREE.Vector3().lerpVectors(l0, l1, t0);
        const pb = new THREE.Vector3().lerpVectors(u0, u1, t0);
        const pc = new THREE.Vector3().lerpVectors(l0, l1, t1);
        const pd = new THREE.Vector3().lerpVectors(u0, u1, t1);
        addThreePipe(vp.hoopGroup, pa.toArray(), pd.toArray(), 0.018, steelMat);
        addThreePipe(vp.hoopGroup, pb.toArray(), pc.toArray(), 0.018, i % 2 ? rustMat : steelMat);
      }
    }
    addThreePipe(vp.hoopGroup, [-hw, yM, zF], [hw, yM, zF], 0.02, steelMat);
    addThreePipe(vp.hoopGroup, [-hw, yTF, zF], [hw, yTF, zF], 0.03, steelMat);
    addThreePipe(vp.hoopGroup, [-hw, yTB, zTB], [hw, yTB, zTB], 0.03, steelMat);
    // Rear X-brace behind acrylic glass
    addThreePipe(vp.hoopGroup, [-0.85, 3.88, -5.86], [0, 3.06, -5.86], 0.022, steelMat);
    addThreePipe(vp.hoopGroup, [0.85, 3.88, -5.86], [0, 3.06, -5.86], 0.022, steelMat);
  } else {
    const steelMat = new THREE.MeshStandardMaterial({ color: 0x222938, roughness: 0.45, metalness: 0.65 });
    const padMat = new THREE.MeshStandardMaterial({ color: 0x162447, roughness: 0.8 });

    // Support Pole behind baseline (Z = -7.25)
    const pole = new THREE.Mesh(new THREE.BoxGeometry(0.26, 3.6, 0.26), steelMat);
    pole.position.set(0, 1.8, -7.25);
    pole.castShadow = true;
    vp.hoopGroup.add(pole);

    const pad = new THREE.Mesh(new THREE.BoxGeometry(0.36, 2.1, 0.36), padMat);
    pad.position.set(0, 1.05, -7.25);
    vp.hoopGroup.add(pad);

    const boom = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.22, 1.55), steelMat);
    boom.position.set(0, 3.35, -6.55);
    boom.castShadow = true;
    vp.hoopGroup.add(boom);
  }

  // Backboard Glass (1.80m × 1.05m at Z = -5.80, center Y = 3.40)
  const glassMat = new THREE.MeshPhysicalMaterial({
    color: 0xdff2ff,
    transparent: true,
    opacity: 0.28,
    roughness: 0.08,
    metalness: 0.05,
  });
  const glass = new THREE.Mesh(new THREE.BoxGeometry(1.80, 1.05, 0.04), glassMat);
  glass.position.set(0, 3.40, -5.825);
  vp.hoopGroup.add(glass);

  // Backboard Frame & Shooter's Square (maroon on truss style, white on standard)
  const frameMat = new THREE.MeshStandardMaterial({
    color: isTruss ? 0x7d2224 : 0xf5f5f2,
    roughness: 0.4,
  });
  const addBar = (w, h, x, y, z) => {
    const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, 0.055), frameMat);
    m.position.set(x, y, z);
    vp.hoopGroup.add(m);
  };
  addBar(1.84, 0.05, 0, 3.925, -5.82);
  addBar(1.84, 0.05, 0, 2.875, -5.82);
  addBar(0.05, 1.08, -0.90, 3.40, -5.82);
  addBar(0.05, 1.08, 0.90, 3.40, -5.82);
  // Shooter's Square (0.59m × 0.45m)
  addBar(0.61, 0.036, 0, 3.48, -5.79);
  addBar(0.61, 0.036, 0, 3.05, -5.79);
  addBar(0.036, 0.45, -0.295, 3.265, -5.79);
  addBar(0.036, 0.45, 0.295, 3.265, -5.79);

  // Backboard Mod Logo Overlay Quad
  const logoGeo = new THREE.PlaneGeometry(1.76, 1.01);
  const logoMat = new THREE.MeshBasicMaterial({ transparent: true, opacity: 1.0, visible: false });
  vp.backboardLogoMesh = new THREE.Mesh(logoGeo, logoMat);
  vp.backboardLogoMesh.position.set(0, 3.40, -5.785);
  vp.hoopGroup.add(vp.backboardLogoMesh);

  // Regulation Rim at (0, 3.05, -5.425), radius 0.2286m
  const rimMat = new THREE.MeshStandardMaterial({
    color: isTruss ? 0x9e3126 : 0xff5500,
    roughness: 0.35,
    metalness: 0.72,
  });
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.2286, 0.014, 12, 32), rimMat);
  rim.rotation.x = Math.PI / 2;
  rim.position.set(0, 3.05, -5.425);
  rim.castShadow = true;
  vp.hoopGroup.add(rim);

  // Nylon Net Cone
  const netMat = new THREE.MeshStandardMaterial({
    color: 0xf4f6f9,
    wireframe: true,
    transparent: true,
    opacity: 0.85,
  });
  const net = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.135, 0.44, 12, 5, true), netMat);
  net.position.set(0, 2.83, -5.425);
  vp.hoopGroup.add(net);
}

function disposeGroup(group) {
  group.traverse((obj) => {
    if (obj.geometry) obj.geometry.dispose();
    if (obj.material) {
      const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
      mats.forEach((m) => m.dispose());
    }
  });
  group.clear();
}

function rebuildProceduralCourt() {
  if (!vp.ready) return;
  disposeGroup(vp.proceduralGroup);
  buildRegulationHoop();

  const m = state.manifest;
  const col = m.colors;

  // Backboard Logo Texture Update
  const bbTex = getThreeTexture(m.textures.backboard);
  if (vp.backboardLogoMesh) {
    if (bbTex) {
      vp.backboardLogoMesh.material.map = bbTex;
      vp.backboardLogoMesh.material.visible = true;
      vp.backboardLogoMesh.material.needsUpdate = true;
    } else {
      vp.backboardLogoMesh.material.map = null;
      vp.backboardLogoMesh.material.visible = false;
    }
  }

  // 1. Outer Concrete Apron
  const apronTex = getThreeTexture(m.textures.apron);
  const apronMat = new THREE.MeshStandardMaterial({
    color: apronTex ? 0xffffff : col.apron,
    map: apronTex || null,
    roughness: 0.88,
  });
  const apron = new THREE.Mesh(new THREE.BoxGeometry(22.0, 0.08, 19.0), apronMat);
  apron.position.set(0, -0.045, 0.2);
  apron.receiveShadow = true;
  vp.proceduralGroup.add(apron);

  // 2. Main Half-Court Floor (15.0m × 14.0m)
  const floorTex = getThreeTexture(m.textures.floor);
  const floorMat = new THREE.MeshStandardMaterial({
    color: floorTex ? 0xffffff : col.floor,
    map: floorTex || null,
    roughness: 0.52,
  });
  const floor = new THREE.Mesh(new THREE.PlaneGeometry(15.0, 14.0), floorMat);
  floor.rotation.x = -Math.PI / 2;
  floor.position.set(0, 0.0, 0.0);
  floor.receiveShadow = true;
  vp.proceduralGroup.add(floor);

  // 3. Key / Painted Lane (4.9m × 5.8m)
  const keyTex = getThreeTexture(m.textures.key);
  if (m.show_key_overlay !== false || keyTex) {
    const keyMat = new THREE.MeshStandardMaterial({
      color: keyTex ? 0xffffff : col.key,
      map: keyTex || null,
      roughness: 0.5,
    });
    const keyMesh = new THREE.Mesh(new THREE.PlaneGeometry(4.9, 5.8), keyMat);
    keyMesh.rotation.x = -Math.PI / 2;
    keyMesh.position.set(0, 0.005, -4.1);
    keyMesh.receiveShadow = true;
    vp.proceduralGroup.add(keyMesh);
  }

  // 4. Procedural Regulation Lines (3PT Arc, Key Outline, Free Throw Circle, Boundary)
  if (m.show_court_lines) {
    const lineMat = new THREE.MeshBasicMaterial({ color: col.lines });
    const addLineRect = (w, l, x, z) => {
      const strip = new THREE.Mesh(new THREE.PlaneGeometry(w, l), lineMat);
      strip.rotation.x = -Math.PI / 2;
      strip.position.set(x, 0.009, z);
      vp.proceduralGroup.add(strip);
    };
    const lw = 0.06;
    // Outer boundary
    addLineRect(15.0, lw, 0, -7.0);
    addLineRect(15.0, lw, 0, 7.0);
    addLineRect(lw, 14.0, -7.5, 0);
    addLineRect(lw, 14.0, 7.5, 0);
    // Key lines
    addLineRect(4.9, lw, 0, -1.2);
    addLineRect(lw, 5.8, -2.45, -4.1);
    addLineRect(lw, 5.8, 2.45, -4.1);

    // Free Throw Circle (radius 1.80m at Z = -1.2)
    const ftRing = new THREE.Mesh(new THREE.RingGeometry(1.77, 1.83, 48), lineMat);
    ftRing.rotation.x = -Math.PI / 2;
    ftRing.position.set(0, 0.009, -1.2);
    vp.proceduralGroup.add(ftRing);

    // 3PT Arc (radius 6.75m centered at rim Z = -5.425, corner straights at X = ±6.60)
    const cornerZ = -5.425 + Math.sqrt(6.75 * 6.75 - 6.60 * 6.60); // ≈ -4.01
    const cornerLen = cornerZ - (-7.0);
    addLineRect(lw, cornerLen, -6.60, -7.0 + cornerLen * 0.5);
    addLineRect(lw, cornerLen, 6.60, -7.0 + cornerLen * 0.5);

    const startAngle = Math.acos(6.60 / 6.75);
    const arcGeo = new THREE.RingGeometry(6.72, 6.78, 64, 1, startAngle, Math.PI - startAngle * 2);
    const arcMesh = new THREE.Mesh(arcGeo, lineMat);
    arcMesh.rotation.x = Math.PI / 2;
    arcMesh.position.set(0, 0.009, -5.425);
    vp.proceduralGroup.add(arcMesh);
  }

  // 5. Perimeter Walls
  if (m.show_walls) {
    const wallMat = new THREE.MeshStandardMaterial({ color: col.walls, roughness: 0.9 });
    const addWall = (w, h, d, x, y, z) => {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), wallMat);
      mesh.position.set(x, y, z);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      vp.proceduralGroup.add(mesh);
    };
    addWall(19.8, 3.6, 0.3, 0, 1.8, -8.8);
    addWall(0.3, 3.2, 18.0, -9.75, 1.6, 0.2);
    addWall(0.3, 3.2, 18.0, 9.75, 1.6, 0.2);
    addWall(19.8, 1.3, 0.3, 0, 0.65, 9.2);
  }

  // 6. Covered Roof & Steel Columns / Trusses
  if (m.show_roof) {
    const steelMat = new THREE.MeshStandardMaterial({ color: col.steel, roughness: 0.5, metalness: 0.5 });
    const roofMat = new THREE.MeshStandardMaterial({
      color: col.roof,
      roughness: 0.65,
      metalness: 0.2,
      side: THREE.DoubleSide,
    });
    const zCols = [-7.8, -2.5, 2.8, 8.1];
    for (const z of zCols) {
      for (const sx of [-9.4, 9.4]) {
        const post = new THREE.Mesh(new THREE.BoxGeometry(0.28, 7.6, 0.28), steelMat);
        post.position.set(sx, 3.8, z);
        post.castShadow = true;
        vp.proceduralGroup.add(post);
      }
      // Cross truss beam
      const truss = new THREE.Mesh(new THREE.BoxGeometry(19.0, 0.28, 0.22), steelMat);
      truss.position.set(0, 7.55, z);
      vp.proceduralGroup.add(truss);
    }
    // Pitched Roof Panels (left & right slopes)
    const leftRoof = new THREE.Mesh(new THREE.BoxGeometry(10.6, 0.12, 17.8), roofMat);
    leftRoof.position.set(-5.0, 8.45, 0.15);
    leftRoof.rotation.z = 0.16;
    vp.proceduralGroup.add(leftRoof);

    const rightRoof = new THREE.Mesh(new THREE.BoxGeometry(10.6, 0.12, 17.8), roofMat);
    rightRoof.position.set(5.0, 8.45, 0.15);
    rightRoof.rotation.z = -0.16;
    vp.proceduralGroup.add(rightRoof);
  }

  // 7. Sideline Benches
  if (m.show_benches) {
    const woodMat = new THREE.MeshStandardMaterial({ color: 0x8c5a32, roughness: 0.8 });
    const legMat = new THREE.MeshStandardMaterial({ color: 0x2b3445, roughness: 0.5, metalness: 0.5 });
    for (const sx of [-8.65, 8.65]) {
      for (const bz of [-2.4, 2.4]) {
        const seat = new THREE.Mesh(new THREE.BoxGeometry(0.55, 0.08, 2.8), woodMat);
        seat.position.set(sx, 0.48, bz);
        seat.castShadow = true;
        vp.proceduralGroup.add(seat);
        for (const lz of [-1.1, 1.1]) {
          const leg = new THREE.Mesh(new THREE.BoxGeometry(0.45, 0.45, 0.1), legMat);
          leg.position.set(sx, 0.225, bz + lz);
          vp.proceduralGroup.add(leg);
        }
      }
    }
  }

  // 8. Top Barangay Banner (at Z = -8.54, Y = 4.65, size 7.6m × 1.15m)
  if (m.show_banner) {
    const customBannerTex = getThreeTexture(m.textures.banner);
    const tex = customBannerTex || makeBannerCanvasTexture(m.banner_text, col.banner_bg, col.banner_text);
    const bannerMat = new THREE.MeshStandardMaterial({ map: tex, roughness: 0.55 });
    const banner = new THREE.Mesh(new THREE.BoxGeometry(7.6, 1.15, 0.08), bannerMat);
    banner.position.set(0, 4.65, -8.54);
    banner.castShadow = true;
    vp.proceduralGroup.add(banner);
  }
}

async function loadGlbTemplate(relPath) {
  if (!vp.ready || !relPath) return null;
  if (vp.loadedGlbCache.has(relPath)) {
    return vp.loadedGlbCache.get(relPath).clone(true);
  }
  const asset = state.assets.get(relPath);
  if (!asset) return null;
  return new Promise((resolve) => {
    vp.gltfLoader.load(
      asset.url,
      (gltf) => {
        gltf.scene.traverse((obj) => {
          if (obj.isMesh) {
            obj.castShadow = true;
            obj.receiveShadow = true;
          }
        });
        vp.loadedGlbCache.set(relPath, gltf.scene);
        resolve(gltf.scene.clone(true));
      },
      undefined,
      (err) => {
        console.error("Failed to preview GLB:", relPath, err);
        showToast(`Could not preview GLB: ${relPath}`);
        resolve(null);
      }
    );
  });
}

async function syncCustomCourtGlb() {
  if (!vp.ready) return;
  vp.customCourtGroup.clear();
  const relPath = state.manifest.custom_court_glb;
  if (!relPath) return;
  const model = await loadGlbTemplate(relPath);
  if (!model) return;
  vp.customCourtGroup.add(model);
  applyCustomCourtTransform();
}

function applyCustomCourtTransform() {
  if (!vp.ready) return;
  const s = state.manifest.custom_court_scale;
  const o = state.manifest.custom_court_offset;
  vp.customCourtGroup.scale.set(s[0], s[1], s[2]);
  vp.customCourtGroup.position.set(o[0], o[1], o[2]);
}

async function syncPropsGlb() {
  if (!vp.ready) return;
  vp.propsGroup.clear();
  for (let i = 0; i < state.manifest.props.length; i++) {
    const prop = state.manifest.props[i];
    const holder = new THREE.Group();
    holder.userData.propIndex = i;
    const model = await loadGlbTemplate(prop.file);
    if (model) {
      holder.add(model);
    } else {
      // Placeholder wireframe box when manifest references an unuploaded prop path
      const box = new THREE.Mesh(
        new THREE.BoxGeometry(1, 1, 1),
        new THREE.MeshBasicMaterial({ color: 0xf5b82e, wireframe: true })
      );
      box.position.y = 0.5;
      holder.add(box);
    }
    vp.propsGroup.add(holder);
  }
  applyPropTransforms();
}

function applyPropTransforms() {
  if (!vp.ready) return;
  const degToRad = Math.PI / 180;
  vp.propsGroup.children.forEach((holder, i) => {
    const prop = state.manifest.props[i];
    if (!prop) return;
    holder.position.set(prop.position[0], prop.position[1], prop.position[2]);
    holder.rotation.set(
      prop.rotation_deg[0] * degToRad,
      prop.rotation_deg[1] * degToRad,
      prop.rotation_deg[2] * degToRad
    );
    holder.scale.set(prop.scale[0], prop.scale[1], prop.scale[2]);
  });
  updateSelectionHighlight();
}

function updateSelectionHighlight() {
  if (!vp.ready) return;
  if (vp.selectionBox) {
    vp.scene.remove(vp.selectionBox);
    vp.selectionBox.dispose();
    vp.selectionBox = null;
  }
  const holder = vp.propsGroup.children[state.selectedPropIndex];
  if (!holder) return;
  vp.selectionBox = new THREE.BoxHelper(holder, 0xf5b82e);
  vp.scene.add(vp.selectionBox);
}

// ============================================================================
// Bootstrap
// ============================================================================

initTabs();
buildColorUI();
buildTextureUI();
initFormBindings();
syncUIFromState();
initThree();
