/**
 * PM2 Ecosystem Configuration for Agent ${AGENT_ID}
 *
 * Auto-generated at launch — do not edit manually.
 * Customize ecosystem.agent.template.cjs in .har/ to change processes.
 *
 * The primary app is the Rails monolith, run as Procfile.dev runs it:
 * Puma (web), the Tailwind watcher (css) and Sidekiq (worker).
 */

// Launch writes this file (and .env.agent.N) to the work dir root,
// so __dirname IS the work dir — repo root or the agent's git worktree.
const fs = require('fs');
const path = require('path');

const agentEnvPath = path.resolve(__dirname, '.env.agent.${AGENT_ID}');
const env = {};
try {
  for (const line of fs.readFileSync(agentEnvPath, 'utf8').split('\n')) {
    const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
    if (m && !line.trimStart().startsWith('#')) env[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
} catch {}

const prefix = 'har-${HARNESS_PROJECT_NAME}-agent-${AGENT_ID}';
const common = {
  interpreter: 'none',
  cwd: __dirname,
  watch: false,
  autorestart: true,
  kill_timeout: 5000,
  merge_logs: true,
  time: true,
};

module.exports = {
  apps: [
    {
      ...common,
      name: `${prefix}-web`,
      script: 'bin/rails',
      args: `server -b 127.0.0.1 -p ${env.API_PORT} --pid tmp/pids/server-agent-${AGENT_ID}.pid`,
      env: { ...env, PORT: env.API_PORT },
    },
    {
      ...common,
      name: `${prefix}-css`,
      script: 'bin/rails',
      args: 'tailwindcss:watch[always]',
      env: { ...env },
    },
    {
      ...common,
      name: `${prefix}-worker`,
      script: 'bundle',
      args: 'exec sidekiq',
      env: { ...env },
    },
  ],
};
