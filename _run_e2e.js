/**
 * Starts the server on PORT=5100 with test-friendly timings, runs e2e, then kills server.
 */
const { spawn, spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const proj = 'e:\\Mohit Kikani - SBT Client Project Work\\project\\mitra-calling-app';
const outFile = path.join(proj, '_e2e_out.txt');

const serverEnv = Object.assign({}, process.env, {
  PORT: '5100',
  PRESENCE_GRACE_MS: '5000',
  RING_TIMEOUT_MS: '3000',
  CALL_RECONNECT_GRACE_MS: '3000',
});

console.log('Starting server on port 5100...');
const server = spawn('npx', ['tsx', 'src/server.ts'], {
  cwd: proj,
  env: serverEnv,
  shell: true,
  stdio: ['ignore', 'pipe', 'pipe'],
});

let serverOut = '';
server.stdout.on('data', d => { serverOut += d.toString(); });
server.stderr.on('data', d => { serverOut += d.toString(); });

// Wait for server to be ready
function waitForServer(retries, delay) {
  return new Promise((resolve, reject) => {
    function attempt(n) {
      const http = require('http');
      const req = http.get('http://localhost:5100/health', (res) => {
        resolve(true);
      });
      req.on('error', () => {
        if (n <= 0) return reject(new Error('Server did not start in time'));
        setTimeout(() => attempt(n - 1), delay);
      });
      req.setTimeout(1000, () => { req.destroy(); });
    }
    attempt(retries);
  });
}

waitForServer(30, 1000)
  .then(() => {
    console.log('Server ready. Running e2e tests...');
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
    const result = [
      '=== E2E STDOUT ===',
      r.stdout || '(empty)',
      '=== E2E STDERR ===',
      r.stderr || '(empty)',
      '=== E2E EXIT ===',
      String(r.status),
    ].join('\n');
    console.log(result);
    fs.writeFileSync(outFile, result, 'utf8');
    server.kill('SIGTERM');
    process.exit(r.status === 0 ? 0 : 1);
  })
  .catch(err => {
    console.error('Failed to start server:', err.message);
    console.error('Server output:', serverOut);
    fs.writeFileSync(outFile, 'SERVER FAILED: ' + err.message + '\n' + serverOut, 'utf8');
    server.kill('SIGTERM');
    process.exit(1);
  });
