import assert from "node:assert/strict";
import { markdownToAst } from "../src/markdown.mjs";

function kinds(ast) {
  return ast.blocks.map((block) => block.kind);
}

const rich = markdownToAst([
  "# 标题",
  "",
  "普通 **粗体** 和 *斜体* 以及 ~~删除~~、`代码`、[链接](https://example.com)。",
  "",
  "- 项目一",
  "- [x] 已完成",
  "",
  "1. 第一",
  "2. 第二",
  "",
  "> 引用",
  "",
  "```kotlin",
  "val x = 1",
  "```",
  "",
  "| 时间 | 安排 |",
  "| --- | :---: |",
  "| 09:00 | 回学校 |",
  "",
  "---",
  "",
  "![图](https://example.com/a.png)",
].join("\n"));

assert.deepEqual(kinds(rich), [
  "heading", "paragraph", "list", "list", "quote", "code", "table", "hr", "paragraph",
]);
assert.equal(markdownToAst("![](https://example.com/empty.png)").blocks.length, 0);
assert.equal(markdownToAst("![图示](https://example.com/a.png)").blocks[0].inlines[0].text, "图示");
assert.equal(rich.blocks[0].level, 1);
const paragraph = rich.blocks[1];
assert.deepEqual(paragraph.inlines.map((node) => node.kind), [
  "text", "strong", "text", "em", "text", "strike", "text", "code", "text", "link", "text",
]);
assert.equal(paragraph.inlines[9].href, "https://example.com");
assert.equal(rich.blocks[2].items[0].blocks[0].inlines[0].text, "项目一");
assert.equal(rich.blocks[2].items[1].task.checked, true);
assert.equal(rich.blocks[2].items[1].blocks[0].inlines[0].text, "已完成");
assert.equal(rich.blocks[3].start, 1);
assert.equal(rich.blocks[5].lang, "kotlin");
assert.equal(rich.blocks[5].text.trim(), "val x = 1");
assert.deepEqual(rich.blocks[6].align, ["left", "center"]);
assert.equal(rich.blocks[6].header.length, 2);
assert.equal(rich.blocks[6].rows.length, 1);
assert.equal(rich.blocks[8].inlines[0].text, "图");

const unsafe = markdownToAst("[危险](javascript:alert(1)) [数据](data:text/html,x) [邮件](mailto:a@b.com)");
assert.equal(unsafe.blocks[0].inlines[0].kind, "text");
assert.ok(unsafe.blocks[0].inlines[0].text.includes("[危险]"));
assert.ok(unsafe.blocks[0].inlines[0].text.includes("[数据]"));
assert.equal(unsafe.blocks[0].inlines[1].kind, "link");
assert.equal(unsafe.blocks[0].inlines[1].href, "mailto:a@b.com");

const html = markdownToAst("<script>alert(1)</script>");
assert.equal(html.blocks[0].kind, "paragraph");
assert.ok(html.blocks[0].inlines[0].text.includes("<script>"));

const truncated = markdownToAst("x".repeat(70 * 1024));
assert.equal(truncated.truncated, true);
assert.ok(truncated.blocks.length > 0);

console.log(JSON.stringify({
  ok: true,
  blocks: kinds(rich),
  inlineKinds: paragraph.inlines.map((node) => node.kind),
  tableAlign: rich.blocks[6].align,
}, null, 2));
