// Convert GDRE-compressed .gdc files for 0.05fix into the uncompressed
// Android export form: GDSC | version | decompressed_size=0 | raw bytecode.
// Usage: node gdc_to_android.js <src_dir> <out_dir>
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const srcDir = process.argv[2];
const outDir = process.argv[3];
if (!srcDir || !outDir) throw new Error('usage: node gdc_to_android.js <src_dir> <out_dir>');
const expected = fs.readdirSync(path.join(__dirname,'new_mod'), {recursive:true})
  .filter(n => n.endsWith('.gd')).map(n => path.basename(n)+'c');
fs.mkdirSync(outDir, { recursive: true });
const actual = fs.readdirSync(srcDir).filter(n => n.endsWith('.gdc')).sort();
if (JSON.stringify(actual) !== JSON.stringify([...expected].sort())) {
  throw new Error('unexpected source set: ' + JSON.stringify(actual));
}
for (const name of expected) {
  const data = fs.readFileSync(path.join(srcDir, name));
  if (data.subarray(0, 4).toString('latin1') !== 'GDSC') throw new Error('not GDSC: ' + name);
  const version = data.readUInt32LE(4);
  const storedSize = data.readUInt32LE(8);
  if (version !== 101) throw new Error(`unexpected bytecode version ${version}: ${name}`);
  let raw;
  if (storedSize === 0) {
    raw = data.subarray(12);
  } else {
    const frame = data.subarray(12);
    if (frame[0] !== 0x28 || frame[1] !== 0xb5 || frame[2] !== 0x2f || frame[3] !== 0xfd) throw new Error('no zstd frame: ' + name);
    raw = zlib.zstdDecompressSync(frame);
    if (raw.length !== storedSize) throw new Error(`size mismatch ${name}: ${raw.length} vs ${storedSize}`);
  }
  const out = Buffer.alloc(12 + raw.length);
  out.write('GDSC', 0, 'latin1');
  out.writeUInt32LE(version, 4);
  out.writeUInt32LE(0, 8);
  raw.copy(out, 12);
  fs.writeFileSync(path.join(outDir, name), out);
  console.log(`${name}: stored ${data.length} -> uncompressed ${out.length} (raw ${raw.length}, version ${version})`);
}
