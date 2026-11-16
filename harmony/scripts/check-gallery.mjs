import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const harmonyDir = path.resolve(scriptDir, '..');
const repoDir = path.resolve(harmonyDir, '..');
const etsDir = path.join(harmonyDir, 'entry/src/main/ets');
const themeFile = path.join(etsDir, 'theme/QinghuiTheme.ets');
const dataFile = path.join(etsDir, 'data/GalleryData.ets');

const readJson = (file) => JSON.parse(fs.readFileSync(file, 'utf8'));
let gallery = readJson(path.join(repoDir, 'design/parity/gallery-data.json'));
try {
  const mainGallery = execFileSync(
    'git',
    ['-C', repoDir, 'show', 'main:design/parity/gallery-data.json'],
    { encoding: 'utf8' },
  );
  gallery = JSON.parse(mainGallery);
} catch {
  // 独立检出没有 main 引用时，使用当前工作树的共享数据。
}
const tokens = readJson(path.join(repoDir, 'design/tokens.json'));
const themeSource = fs.readFileSync(themeFile, 'utf8');
const dataSource = fs.readFileSync(dataFile, 'utf8');

const errors = [];
const fixtureValues = [
  ...Object.values(gallery.buttons),
  ...Object.values(gallery.chips),
  ...Object.values(gallery.fields),
  ...gallery.tasks.flatMap((task) => [task.title, task.note]),
  gallery.empty.title,
  gallery.empty.body,
  gallery.section.title,
  gallery.dialog.title,
  gallery.dialog.body,
  gallery.dialog.confirm,
  gallery.dialog.cancel,
  gallery.snackbar.message,
  gallery.snackbar.action,
];

for (const value of fixtureValues) {
  if (!dataSource.includes(value)) {
    errors.push(`GalleryData.ets 缺少固定文案：${value}`);
  }
}

const tokenColors = [
  ...Object.values(tokens.color.brandSeeds.qinghui),
  ...Object.values(tokens.color.light),
  ...Object.values(tokens.color.dark),
];
for (const color of tokenColors) {
  if (!themeSource.includes(color)) {
    errors.push(`QinghuiTheme.ets 缺少 token 颜色：${color}`);
  }
}

const sourceFiles = [];
const walk = (dir) => {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walk(fullPath);
    } else if (entry.name.endsWith('.ets')) {
      sourceFiles.push(fullPath);
    }
  }
};
walk(path.join(etsDir, 'components'));
walk(path.join(etsDir, 'pages'));

for (const file of sourceFiles) {
  if (file === themeFile) {
    continue;
  }
  const source = fs.readFileSync(file, 'utf8');
  if (/#[0-9a-fA-F]{3,8}\b|rgba?\(/.test(source)) {
    errors.push(`非主题文件出现裸颜色：${path.relative(repoDir, file)}`);
  }
}

if (errors.length > 0) {
  console.error(errors.join('\n'));
  process.exit(1);
}

console.log(`Gallery parity OK: ${fixtureValues.length} 条固定文案，${tokenColors.length} 个 token 颜色`);
