const fs = require('fs');
const validator = require('gltf-validator');
(async () => {
  let bad = 0;
  for (const file of process.argv.slice(2)) {
    const r = await validator.validateBytes(new Uint8Array(fs.readFileSync(file)));
    const { numErrors, numWarnings, messages } = r.issues;
    console.log(`${file}: ${numErrors} errors, ${numWarnings} warnings`);
    for (const m of messages.filter((m) => m.severity < 2)) console.log(`  ${m.code} ${m.pointer || ''} ${m.message}`);
    bad += numErrors;
  }
  process.exit(bad ? 1 : 0);
})();
