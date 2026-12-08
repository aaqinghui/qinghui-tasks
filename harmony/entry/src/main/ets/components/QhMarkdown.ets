import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhTextButton } from './QhPrimitives';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

import { MarkdownBlock, MarkdownInline, MarkdownListItem } from '../agent/AgentMarkdownModels';

class InlineSegment {
  text: string;
  bold: boolean;
  italic: boolean;
  strike: boolean;
  code: boolean;
  href: string;

  constructor(text: string, bold: boolean, italic: boolean, strike: boolean, code: boolean, href: string) {
    this.text = text;
    this.bold = bold;
    this.italic = italic;
    this.strike = strike;
    this.code = code;
    this.href = href;
  }
}

function flattenInlines(
  nodes: MarkdownInline[] | undefined,
  bold: boolean,
  italic: boolean,
  strike: boolean,
  href: string,
  out: InlineSegment[],
): void {
  if (nodes === undefined) {
    return;
  }
  for (const node of nodes) {
    const kind = node.kind;
    if (kind === 'text') {
      out.push(new InlineSegment(node.text ?? '', bold, italic, strike, false, href));
    } else if (kind === 'strong') {
      flattenInlines(node.inlines, true, italic, strike, href, out);
    } else if (kind === 'em') {
      flattenInlines(node.inlines, bold, true, strike, href, out);
    } else if (kind === 'strike') {
      flattenInlines(node.inlines, bold, italic, true, href, out);
    } else if (kind === 'code') {
      out.push(new InlineSegment(node.text ?? '', bold, italic, strike, true, href));
    } else if (kind === 'link') {
      flattenInlines(node.inlines, bold, italic, strike, node.href ?? '', out);
    } else if (kind === 'break') {
      out.push(new InlineSegment('\n', bold, italic, strike, false, href));
    }
  }
}

function appendInlineText(nodes: MarkdownInline[] | undefined, out: string[]): void {
  if (nodes === undefined) {
    return;
  }
  for (const node of nodes) {
    if (node.kind === 'text' || node.kind === 'code') {
      out.push(node.text ?? '');
    } else if (node.kind === 'break') {
      out.push('\n');
    } else {
      appendInlineText(node.inlines, out);
    }
  }
}

function appendBlockText(blocks: MarkdownBlock[] | undefined, out: string[]): void {
  if (blocks === undefined) {
    return;
  }
  for (const block of blocks) {
    if (block.kind === 'heading' || block.kind === 'paragraph') {
      appendInlineText(block.inlines, out);
      out.push('\n');
    } else if (block.kind === 'list') {
      (block.items ?? []).forEach((item: MarkdownListItem, index: number) => {
        if (item.task !== undefined) {
          out.push(item.task.checked === true ? '☑ ' : '☐ ');
        } else {
          out.push(block.ordered === true ? `${(block.start ?? 1) + index}. ` : '• ');
        }
        appendBlockText(item.blocks, out);
      });
    } else if (block.kind === 'quote') {
      appendBlockText(block.blocks, out);
    } else if (block.kind === 'code') {
      out.push(block.text ?? '');
      out.push('\n');
    } else if (block.kind === 'table') {
      (block.header ?? []).forEach((cell: MarkdownInline[]) => {
        appendInlineText(cell, out);
        out.push(' | ');
      });
      if ((block.header ?? []).length > 0) {
        out.push('\n');
      }
      (block.rows ?? []).forEach((row: MarkdownInline[][]) => {
        row.forEach((cell: MarkdownInline[]) => {
          appendInlineText(cell, out);
          out.push(' | ');
        });
        out.push('\n');
      });
    } else if (block.kind === 'hr') {
      out.push('\n');
    }
  }
}

export function markdownPlainText(blocks: MarkdownBlock[]): string {
  const out: string[] = [];
  appendBlockText(blocks, out);
  return out.join('').trim();
}

function safeOpenLink(context: common.UIAbilityContext | undefined, url: string): void {
  if (context === undefined) {
    return;
  }
  if (!/^(https?:|mailto:)/i.test(url.trim())) {
    return;
  }
  context.openLink(url.trim()).catch(() => {});
}

@ComponentV2
export struct QhMarkdownInlineText {
  @Param inlines: MarkdownInline[] = [];
  @Param dark: boolean = false;
  @Param baseSize: number = QhType.bodyLargeSize;
  @Param bold: boolean = false;
  @Param color: string = '';
  @Event onOpenLink: (url: string) => void = () => {};

  private segments(): InlineSegment[] {
    const result: InlineSegment[] = [];
    flattenInlines(this.inlines, this.bold, false, false, '', result);
    return result;
  }

  build() {
    Text() {
      ForEach(this.segments(), (segment: InlineSegment, index: number) => {
        if (segment.code) {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('monospace')
            .fontWeight(segment.bold ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(qhColors(this.dark).ink)
            .textBackgroundStyle({ color: qhColors(this.dark).controlSurface, radius: 4 })
        } else if (segment.href.length > 0) {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('HarmonyOS Sans')
            .fontWeight(segment.bold ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(qhColors(this.dark).primary)
            .decoration({ type: TextDecorationType.Underline, color: qhColors(this.dark).primary })
            .onClick(() => {
              this.onOpenLink(segment.href);
            })
        } else {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('HarmonyOS Sans')
            .fontWeight(segment.bold ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(this.color.length > 0 ? this.color : qhColors(this.dark).ink)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: qhColors(this.dark).primary
            })
        }
      }, (segment: InlineSegment, index: number) => `${index}:${segment.text}:${segment.href}`)
    }
    .width('100%')
    .copyOption(CopyOptions.LocalDevice)
  }
}

@ComponentV2
export struct QhMarkdownMessage {
  @Param blocks: MarkdownBlock[] = [];
  @Param fallback: string = '';
  @Param rawText: string = '';
  @Param showActions: boolean = true;
  @Param dark: boolean = false;
  @Event onOpenLink: (url: string) => void = () => {};

  private openLink(url: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) {
      safeOpenLink(context, url);
    }
  }

  private codeHeight(text: string): number {
    const lines = text.split('\n').length;
    return Math.max(72, Math.min(320, 40 + lines * 20));
  }

  @Builder
  blockView(block: MarkdownBlock) {
    if (block.kind === 'heading') {
      QhMarkdownInlineText({
        inlines: block.inlines ?? [],
        dark: this.dark,
        baseSize: (block.level ?? 1) <= 1 ? QhType.headlineSize
          : (block.level ?? 1) === 2 ? QhType.titleLargeSize : QhType.titleMediumSize,
        bold: true,
        onOpenLink: (url: string) => { this.openLink(url); }
      })
    } else if (block.kind === 'paragraph') {
      QhMarkdownInlineText({
        inlines: block.inlines ?? [],
        dark: this.dark,
        onOpenLink: (url: string) => { this.openLink(url); }
      })
    } else if (block.kind === 'list') {
      this.listView(block)
    } else if (block.kind === 'quote') {
      Column({ space: QhSpacing.xs }) {
        ForEach(block.blocks ?? [], (child: MarkdownBlock, index: number) => {
          this.blockView(child)
        }, (child: MarkdownBlock, index: number) => `${block.kind}:${index}:${child.kind}`)
      }
      .width('100%')
      .padding({ left: QhSpacing.sm })
      .border({ width: { left: 3 }, color: qhColors(this.dark).line })
    } else if (block.kind === 'code') {
      this.codeView(block)
    } else if (block.kind === 'table') {
      this.tableView(block)
    } else if (block.kind === 'hr') {
      Row()
        .width('100%')
        .height(1)
        .backgroundColor(qhColors(this.dark).line)
    }
  }

  @Builder
  listView(block: MarkdownBlock) {
    Column({ space: QhSpacing.xs }) {
      ForEach(block.items ?? [], (item: MarkdownListItem, index: number) => {
        Row({ space: QhSpacing.xs }) {
          Text(item.task !== undefined
            ? (item.task.checked === true ? '☑' : '☐')
            : (block.ordered === true ? `${(block.start ?? 1) + index}.` : '•'))
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
            .width(20)
          Column({ space: QhSpacing.xxs }) {
            ForEach(item.blocks ?? [], (child: MarkdownBlock, childIndex: number) => {
              this.blockView(child)
            }, (child: MarkdownBlock, childIndex: number) => `item:${index}:${childIndex}:${child.kind}`)
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (item: MarkdownListItem, index: number) => `list:${index}`)
    }
    .width('100%')
  }

  @Builder
  codeView(block: MarkdownBlock) {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Text((block.lang ?? '').length > 0 ? (block.lang ?? '') : '代码')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .layoutWeight(1)
        QhTextButton({
          label: '复制',
          dark: this.dark,
          onTap: () => {
            const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, block.text ?? '');
            pasteboard.getSystemPasteboard().setData(data).catch(() => {});
          }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.sm, right: QhSpacing.xs, top: QhSpacing.xxs })
      Scroll() {
        Column() {
          Text(block.text ?? '')
            .fontSize(QhType.bodySmallSize)
            .fontFamily('monospace')
            .fontColor(qhColors(this.dark).ink)
            .textAlign(TextAlign.Start)
            .padding({ left: QhSpacing.sm, right: QhSpacing.sm, bottom: QhSpacing.sm })
        }
        .alignItems(HorizontalAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .width('100%')
      .height(this.codeHeight(block.text ?? ''))
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).controlSurface)
    .borderRadius(12)
  }

  @Builder
  tableView(block: MarkdownBlock) {
    Column() {
      if ((block.header ?? []).length > 0) {
        this.tableRow(block.header ?? [], block.align ?? [], true)
      }
      ForEach(block.rows ?? [], (row: MarkdownInline[][], index: number) => {
        this.tableRow(row, block.align ?? [], false)
      }, (row: MarkdownInline[][], index: number) => `row:${index}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tableRow(cells: MarkdownInline[][], align: string[], header: boolean) {
    Row() {
      ForEach(cells, (cell: MarkdownInline[], index: number) => {
        Column() {
          QhMarkdownInlineText({
            inlines: cell,
            dark: this.dark,
            bold: header,
            onOpenLink: (url: string) => { this.openLink(url); }
          })
        }
        .layoutWeight(1)
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .alignItems(align.length > index && align[index] === 'center'
          ? HorizontalAlign.Center
          : (align.length > index && align[index] === 'right' ? HorizontalAlign.End : HorizontalAlign.Start))
        .backgroundColor(header ? qhColors(this.dark).controlSurface : Color.Transparent)
      }, (cell: MarkdownInline[], index: number) => `cell:${index}`)
    }
    .alignItems(VerticalAlign.Top)
  }

  build() {
    if (this.blocks.length === 0) {
      Text(this.fallback)
        .width('100%')
        .fontSize(QhType.bodyLargeSize)
        .fontColor(qhColors(this.dark).ink)
    } else {
      Column({ space: QhSpacing.xs }) {
        ForEach(this.blocks, (block: MarkdownBlock, index: number) => {
          this.blockView(block)
        }, (block: MarkdownBlock, index: number) => `block:${index}:${block.kind}`)
        if (this.showActions) {
          Row({ space: QhSpacing.xs }) {
            Blank()
            QhTextButton({
              label: '复制',
              dark: this.dark,
              onTap: () => {
                const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, markdownPlainText(this.blocks));
                pasteboard.getSystemPasteboard().setData(data).catch(() => {});
              }
            })
            QhTextButton({
              label: '复制 Markdown',
              dark: this.dark,
              onTap: () => {
                const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.rawText);
                pasteboard.getSystemPasteboard().setData(data).catch(() => {});
              }
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .height('auto')
    }
  }
}
