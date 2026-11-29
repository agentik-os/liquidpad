import sharp from "sharp";
import { writeFileSync } from "node:fs";

const SRC = process.argv[2] ?? "public/icon.png";  // source image: pass a path, or use the app icon
const APP = new URL("../app", import.meta.url).pathname;

// --- apple-icon (180) + a Next app/icon.png (the tab/PWA icon) ---
writeFileSync(`${APP}/apple-icon.png`, await sharp(SRC).resize(180, 180).png().toBuffer());
writeFileSync(`${APP}/icon.png`, await sharp(SRC).resize(512, 512).png().toBuffer());

// --- favicon.ico (multi-size, PNG-embedded entries: 16/32/48) ---
const sizes = [16, 32, 48];
const pngs = await Promise.all(sizes.map((s) => sharp(SRC).resize(s, s).png().toBuffer()));
const header = Buffer.alloc(6);
header.writeUInt16LE(0, 0);            // reserved
header.writeUInt16LE(1, 2);            // type = icon
header.writeUInt16LE(sizes.length, 4); // count
let offset = 6 + 16 * sizes.length;
const entries = [], datas = [];
sizes.forEach((s, i) => {
  const png = pngs[i];
  const e = Buffer.alloc(16);
  e.writeUInt8(s >= 256 ? 0 : s, 0);   // width
  e.writeUInt8(s >= 256 ? 0 : s, 1);   // height
  e.writeUInt8(0, 2);                  // palette
  e.writeUInt8(0, 3);                  // reserved
  e.writeUInt16LE(1, 4);               // color planes
  e.writeUInt16LE(32, 6);              // bits per pixel
  e.writeUInt32LE(png.length, 8);      // size
  e.writeUInt32LE(offset, 12);         // offset
  offset += png.length;
  entries.push(e); datas.push(png);
});
writeFileSync(`${APP}/favicon.ico`, Buffer.concat([header, ...entries, ...datas]));

console.log("wrote app/favicon.ico, app/apple-icon.png, app/icon.png");
