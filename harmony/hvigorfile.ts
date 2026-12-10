import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import { appTasks } from '@ohos/hvigor-ohos-plugin';

// Also runs for Studio builds, so a page cannot bypass the production wiring check.
const repo = resolve(__dirname, '..');
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['tools/check_ui_presentations.py', 'harmony'],
  { cwd: repo, stdio: 'inherit' });
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['tools/check_qh_visual_ownership.py'],
  { cwd: repo, stdio: 'inherit' });
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['tools/check_control_tokens.py'],
  { cwd: repo, stdio: 'inherit' });
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['tools/generate_control_policy.py', '--root', '.', '--design-root', '.', '--check'],
  { cwd: repo, stdio: 'inherit' });
execFileSync(process.platform === 'win32' ? 'python' : 'python3', ['tools/check_behavior_vectors.py'],
  { cwd: repo, stdio: 'inherit' });

export default {
  system: appTasks,
  plugins: []
}
