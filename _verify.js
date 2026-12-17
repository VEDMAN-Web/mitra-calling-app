const { execSync, spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const proj = 'e:\\Mohit Kikani - SBT Client Project Work\\project\\mitra-calling-app';
const out = [];

function run(label, cmd) {
  out.push(`\n=== ${label} ===`);
  const r = spawnSync(cmd, { shell: true, cwd: proj, encoding: 'utf8' });
  out.push(`stdout: ${r.stdout || '(empty)'}`);
  out.push(`stderr: ${r.stderr || '(empty)'}`);
  out.push(`status: ${r.status}`);
  out.push(`signal: ${r.signal || 'none'}`);
  return r.status;
}

const buildCode = run('BUILD', 'npm run build');
const e2eCode = run('TEST:E2E', 'npm run test:e2e');
const unitCode = run('TEST:UNIT', 'npm run test:unit');

out.push('\n=== SUMMARY ===');
out.push(`build: ${buildCode === 0 ? 'PASS' : 'FAIL (' + buildCode + ')'}`);
out.push(`test:e2e: ${e2eCode === 0 ? 'PASS' : 'FAIL (' + e2eCode + ')'}`);
out.push(`test:unit: ${unitCode === 0 ? 'PASS' : 'FAIL (' + unitCode + ')'}`);

const result = out.join('\n');
fs.writeFileSync(path.join(proj, '_verify_out.txt'), result, 'utf8');
process.stdout.write(result + '\n');
