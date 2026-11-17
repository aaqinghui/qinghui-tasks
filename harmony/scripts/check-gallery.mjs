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
const iconManifest = readJson(path.join(repoDir, 'design/icons/icons.json'));
const themeSource = fs.readFileSync(themeFile, 'utf8');
const dataSource = fs.readFileSync(dataFile, 'utf8');
const galleryPageFile = path.join(etsDir, 'pages/Gallery.ets');
const galleryPageSource = fs.readFileSync(galleryPageFile, 'utf8');

const errors = [];
let glyphCallCount = 0;
try {
  execFileSync(
    process.execPath,
    [path.join(scriptDir, 'generate-icons.mjs'), '--check'],
    { encoding: 'utf8', stdio: 'pipe' },
  );
} catch (error) {
  errors.push(error.stdout?.trim() || error.message);
}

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
  const glyphCalls = source.match(/\bQhGlyph\s*\(/g) ?? [];
  glyphCallCount += glyphCalls.length;
  if (glyphCalls.length > 0) {
    errors.push(
      `QhGlyph 仍被页面或组件使用：${path.relative(repoDir, file)} (${glyphCalls.length})`,
    );
  }
}

const sectionNumbers = ['01', '02', '03', '04', '05', '06', '07'];
let previousSectionIndex = -1;
for (const number of sectionNumbers) {
  const index = galleryPageSource.indexOf(`number: '${number}'`);
  if (index < 0) {
    errors.push(`Gallery 缺少组件分段：${number}`);
  } else if (index <= previousSectionIndex) {
    errors.push(`Gallery 组件分段顺序错误：${number}`);
  }
  previousSectionIndex = index;
}
if (!galleryPageSource.includes("iconMode: boolean = false")) {
  errors.push('Gallery 默认应进入组件目录而不是图标总览');
}
if (!galleryPageSource.includes('QH_ICON_SOURCE_COUNT')) {
  errors.push('Gallery 图标总览缺少共享图标计数');
}

if (errors.length > 0) {
  console.error(errors.join('\n'));
  process.exit(1);
}

console.log(
  `Gallery parity OK: ${fixtureValues.length} 条固定文案，` +
  `${tokenColors.length} 个 token 颜色，` +
  `${iconManifest.icons.length} 个共享 SVG，` +
  `QhGlyph 页面调用 ${glyphCallCount}`,
);
