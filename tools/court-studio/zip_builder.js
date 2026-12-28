/**
 * Pure-JS zero-dependency ZIP archive builder (STORE / method 0 with IEEE CRC32).
 * Produces standard PKZIP files natively readable by Godot 4's ZIPReader, Windows Explorer, macOS, and Python zipfile.
 */

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[i] = c >>> 0;
  }
  return table;
})();

export function crc32(bytes) {
  let crc = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function getDosDateTime(date = new Date()) {
  const year = Math.max(1980, date.getFullYear());
  const dosTime =
    ((date.getHours() & 0x1f) << 11) |
    ((date.getMinutes() & 0x3f) << 5) |
    ((date.getSeconds() >> 1) & 0x1f);
  const dosDate =
    (((year - 1980) & 0x7f) << 9) |
    (((date.getMonth() + 1) & 0x0f) << 5) |
    (date.getDate() & 0x1f);
  return { dosTime, dosDate };
}

/**
 * Build a ZIP Uint8Array from an array of { path: string, data: Uint8Array | string }.
 * Paths use forward slashes (e.g. "court_manifest.json", "textures/floor.png").
 */
export function buildZip(entries) {
  const encoder = new TextEncoder();
  const now = getDosDateTime();

  const prepared = entries.map((entry) => {
    const cleanPath = String(entry.path).replace(/^\/+/, "").replace(/\\/g, "/");
    const nameBytes = encoder.encode(cleanPath);
    const dataBytes =
      typeof entry.data === "string"
        ? encoder.encode(entry.data)
        : entry.data instanceof Uint8Array
          ? entry.data
          : new Uint8Array(entry.data);
    return {
      nameBytes,
      dataBytes,
      crc: crc32(dataBytes),
      offset: 0,
    };
  });

  // Calculate total byte size
  let localTotal = 0;
  let centralTotal = 0;
  for (const item of prepared) {
    item.offset = localTotal;
    localTotal += 30 + item.nameBytes.length + item.dataBytes.length;
    centralTotal += 46 + item.nameBytes.length;
  }
  const eocdSize = 22;
  const totalSize = localTotal + centralTotal + eocdSize;

  const out = new Uint8Array(totalSize);
  const view = new DataView(out.buffer);
  let ptr = 0;

  // 1. Local file headers + raw file data
  for (const item of prepared) {
    view.setUint32(ptr, 0x04034b50, true); // Local file header signature
    view.setUint16(ptr + 4, 20, true);     // Version needed (2.0)
    view.setUint16(ptr + 6, 0x0800, true); // General purpose flag: UTF-8 filename
    view.setUint16(ptr + 8, 0, true);      // Compression method: 0 (STORE)
    view.setUint16(ptr + 10, now.dosTime, true);
    view.setUint16(ptr + 12, now.dosDate, true);
    view.setUint32(ptr + 14, item.crc, true);
    view.setUint32(ptr + 18, item.dataBytes.length, true);
    view.setUint32(ptr + 22, item.dataBytes.length, true);
    view.setUint16(ptr + 26, item.nameBytes.length, true);
    view.setUint16(ptr + 28, 0, true);     // Extra field length
    ptr += 30;

    out.set(item.nameBytes, ptr);
    ptr += item.nameBytes.length;

    out.set(item.dataBytes, ptr);
    ptr += item.dataBytes.length;
  }

  // 2. Central directory records
  const centralStart = ptr;
  for (const item of prepared) {
    view.setUint32(ptr, 0x02014b50, true); // Central directory signature
    view.setUint16(ptr + 4, 20, true);     // Version made by
    view.setUint16(ptr + 6, 20, true);     // Version needed
    view.setUint16(ptr + 8, 0x0800, true); // UTF-8 flag
    view.setUint16(ptr + 10, 0, true);     // Method 0 (STORE)
    view.setUint16(ptr + 12, now.dosTime, true);
    view.setUint16(ptr + 14, now.dosDate, true);
    view.setUint32(ptr + 16, item.crc, true);
    view.setUint32(ptr + 20, item.dataBytes.length, true);
    view.setUint32(ptr + 24, item.dataBytes.length, true);
    view.setUint16(ptr + 28, item.nameBytes.length, true);
    view.setUint16(ptr + 30, 0, true);     // Extra length
    view.setUint16(ptr + 32, 0, true);     // Comment length
    view.setUint16(ptr + 34, 0, true);     // Disk start
    view.setUint16(ptr + 36, 0, true);     // Internal attrs
    view.setUint32(ptr + 38, 0, true);     // External attrs
    view.setUint32(ptr + 42, item.offset, true);
    ptr += 46;

    out.set(item.nameBytes, ptr);
    ptr += item.nameBytes.length;
  }

  // 3. End of Central Directory record
  view.setUint32(ptr, 0x06054b50, true);
  view.setUint16(ptr + 4, 0, true);
  view.setUint16(ptr + 6, 0, true);
  view.setUint16(ptr + 8, prepared.length, true);
  view.setUint16(ptr + 10, prepared.length, true);
  view.setUint32(ptr + 12, centralTotal, true);
  view.setUint32(ptr + 16, centralStart, true);
  view.setUint16(ptr + 20, 0, true);

  return out;
}
