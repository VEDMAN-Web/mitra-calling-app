/**
 * Starts the server on PORT=5100 with test-friendly timings, runs e2e, then kills server.
 * Writes ALL output to _e2e_out.txt
 */
const { spawn, spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const http = require('http');

const proj = 'e:\\Mohit Kikani - SBT Client Project Work\\project\\mitra-calling-app';
const outFile = path.join(proj, '_e2e_out.txt');

// Start with partial output immediately so we can tell it ran
fs.writeFileSync(outFile, 'Script started at ' + new Date().toISOString() + '\n', 'utf8');

const serverEnv = Object.assign({}, process.env, {
  PORT: '5100',
  PRESENCE_GRACE_MS: '5000',
  RING_TIMEOUT_MS: '3000',
  CALL_RECONNECT_GRACE_MS: '3000',
});

function appendOut(s) {
  fs.appendFileSync(outFile, s + '\n', 'utf8');
  process.stdout.write(s + '\n');
}

appendOut('Starting server on port 5100...');
const server = spawn('npx', ['tsx', 'src/server.ts'], {
  cwd: proj,
  env: serverEnv,
  shell: true,
  stdio: ['ignore', 'pipe', 'pipe'],
});

let serverOut = '';
server.stdout.on('data', d => { serverOut += d.toString(); });
server.stderr.on('data', d => { serverOut += d.toString(); });
server.on('error', err => { appendOut('Server spawn error: ' + err.message); });

function waitForServer(retries, delay) {
  return new Promise((resolve, reject) => {
    function attempt(n) {
      const req = http.get('http://localhost:5100/health', (res) => {
        resolve(true);
      });
      req.on('error', () => {
        if (n <= 0) return reject(new Error('Server did not start in time'));
        setTimeout(() => attempt(n - 1), delay);
      });
      req.setTimeout(2000, () => { req.destroy(); });
    }
    attempt(retries);
  });
}

waitForServer(30, 1500)
  .then(() => {
    appendOut('Server is up. Running e2e tests...');
    const r = spawnSync('npx', ['tsx', 'tests/e2e-partner.ts'], {
      cwd: proj,
      env: Object.assign({}, process.env, {
        API_BASE: 'http://localhost:5100/api',
        PRESENCE_GRACE_MS: '5000',
        RING_TIMEOUT_MS: '3000',
        CALL_RECONNECT_GRACE_MS: '3000',
      }),
      shell: true,
      encoding: 'utf8',
      timeout: 180000,
    });
    appendOut('=== E2E STDOUT ===');
    appendOut(r.stdout || '(empty)');
    appendOut('=== E2E STDERR ===');
    appendOut(r.stderr || '(empty)');
    appendOut('=== E2E EXIT CODE: ' + r.status + ' ===');
    appendOut('DONE');
    server.kill('SIGTERM');
    process.exit(r.status === 0 ? 0 : 1);
  })
  .catch(err => {
    appendOut('ERROR: Failed to start server: ' + err.message);
    appendOut('Server output: ' + serverOut);
    server.kill('SIGTERM');
    process.exit(1);
  });
