import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { QhTextButton } from './QhPrimitives';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { MarkdownBlock, MarkdownInline, MarkdownListItem, markdownPlainText } from '../agent/AgentMarkdownModels';

const MARKDOWN_TABLE_CELL_WIDTH: number = 120;
const MARKDOWN_LIST_MARKER_WIDTH: number = 20;
const MARKDOWN_QUOTE_BAR_WIDTH: number = 3;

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

function safeOpenLink(context: common.UIAbilityContext | undefined, url: string): void {
  if (context === undefined) {
    return;
  }
  if (!/^(https?:|mailto:)/i.test(url.trim())) {
    return;
  }
  context.openLink(url.trim()).catch(() => {});
}

function tableWidth(block: MarkdownBlock): number {
  let columns = (block.header ?? []).length;
  (block.rows ?? []).forEach((row: MarkdownInline[][]) => {
    columns = Math.max(columns, row.length);
  });
  return Math.max(1, columns) * MARKDOWN_TABLE_CELL_WIDTH;
}

function tableAlign(align: string[], index: number): TextAlign {
  if (align.length > index && align[index] === 'center') {
    return TextAlign.Center;
  }
  if (align.length > index && align[index] === 'right') {
    return TextAlign.End;
  }
  return TextAlign.Start;
}

@ComponentV2
export struct QhMarkdownInlineText {
  @Param inlines: MarkdownInline[] = [];
  @Param dark: boolean = false;
  @Param baseSize: number = QhType.bodyLargeSize;
  @Param lineHeight: number = QhType.bodyLargeLine;
  @Param fontWeight: FontWeight = QhWeights.regular;
  @Param color: string = '';
  @Param textAlign: TextAlign = TextAlign.Start;
  @Event onOpenLink: (url: string) => void = () => {};

  private segments(): InlineSegment[] {
    const result: InlineSegment[] = [];
    flattenInlines(this.inlines, false, false, false, '', result);
    return result;
  }

  build() {
    Text() {
      ForEach(this.segments(), (segment: InlineSegment, index: number) => {
        if (segment.code) {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('monospace')
            .fontWeight(segment.bold ? QhWeights.bold : this.fontWeight)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(qhColors(this.dark).ink)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: qhColors(this.dark).ink
            })
            .textBackgroundStyle({ color: qhColors(this.dark).controlSurface })
        } else if (segment.href.length > 0) {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('HarmonyOS Sans')
            .fontWeight(segment.bold ? QhWeights.bold : this.fontWeight)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(qhColors(this.dark).primary)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.Underline,
              color: qhColors(this.dark).primary
            })
            .onClick(() => {
              this.onOpenLink(segment.href);
            })
        } else {
          Span(segment.text)
            .fontSize(this.baseSize)
            .fontFamily('HarmonyOS Sans')
            .fontWeight(segment.bold ? QhWeights.bold : this.fontWeight)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(this.color.length > 0 ? this.color : qhColors(this.dark).ink)
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: qhColors(this.dark).ink
            })
        }
      }, (segment: InlineSegment, index: number) => `${index}:${segment.text}:${segment.href}`)
    }
    .width('100%')
    .lineHeight(this.lineHeight)
    .textAlign(this.textAlign)
    .copyOption(CopyOptions.LocalDevice)
  }
}

@ComponentV2
struct QhMarkdownCodeBlock {
  @Param text: string = '';
  @Param lang: string = '';
  @Param dark: boolean = false;

  build() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Text(this.lang.length > 0 ? this.lang : '代码')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .layoutWeight(1)
        QhTextButton({
          label: '复制',
          dark: this.dark,
          onTap: () => {
            const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.text);
            pasteboard.getSystemPasteboard().setData(data).catch(() => {});
          }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.sm, right: QhSpacing.xs, top: QhSpacing.xxs })
      Scroll() {
        Column() {
          Text(this.text)
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontFamily('monospace')
            .fontColor(qhColors(this.dark).ink)
            .textAlign(TextAlign.Start)
            .padding({ left: QhSpacing.sm, right: QhSpacing.sm, bottom: QhSpacing.sm })
        }
        .width('auto')
        .height('auto')
        .alignItems(HorizontalAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .width('100%')
      .height('auto')
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).controlSurface)
    .borderRadius(QhRadius.md)
  }
}

@ComponentV2
struct QhMarkdownTableBlock {
  @Param block: MarkdownBlock = { kind: 'table' };
  @Param dark: boolean = false;
  @Event onOpenLink: (url: string) => void = () => {};

  private openLink(url: string): void {
    this.onOpenLink(url);
  }

  @Builder
  tableRow(cells: MarkdownInline[][], align: string[], header: boolean) {
    Row() {
      ForEach(cells, (cell: MarkdownInline[], index: number) => {
        Column() {
          QhMarkdownInlineText({
            inlines: cell,
            dark: this.dark,
            baseSize: QhType.bodyMediumSize,
            lineHeight: QhType.bodyMediumLine,
            fontWeight: header ? QhWeights.semibold : QhWeights.regular,
            textAlign: tableAlign(align, index),
            onOpenLink: (url: string) => { this.openLink(url); }
          })
        }
        .width(MARKDOWN_TABLE_CELL_WIDTH)
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .backgroundColor(header ? qhColors(this.dark).controlSurface : Color.Transparent)
      }, (cell: MarkdownInline[], index: number) => `cell:${index}`)
    }
    .width(tableWidth(this.block))
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Scroll() {
      Column() {
        if ((this.block.header ?? []).length > 0) {
          this.tableRow(this.block.header ?? [], this.block.align ?? [], true)
        }
        ForEach(this.block.rows ?? [], (row: MarkdownInline[][], index: number) => {
          this.tableRow(row, this.block.align ?? [], false)
        }, (row: MarkdownInline[][], index: number) => `row:${index}`)
      }
      .width(tableWidth(this.block))
      .height('auto')
      .alignItems(HorizontalAlign.Start)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
    .width('100%')
    .height('auto')
  }
}

@ComponentV2
export struct QhMarkdownMessage {
  @Param blocks: MarkdownBlock[] = [];
  @Param fallback: string = '';
  @Param rawText: string = '';
  @Param showActions: boolean = true;
  @Param truncated: boolean = false;
  @Param dark: boolean = false;
  @Event onOpenLink: (url: string) => void = () => {};

  private openLink(url: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context !== undefined) {
      safeOpenLink(context, url);
    }
  }

  @Builder
  headingView(block: MarkdownBlock) {
    QhMarkdownInlineText({
      inlines: block.inlines ?? [],
      dark: this.dark,
      baseSize: (block.level ?? 1) <= 1 ? QhType.headlineSize
        : (block.level ?? 1) === 2 ? QhType.titleLargeSize
          : (block.level ?? 1) === 3 ? QhType.titleMediumSize : QhType.bodyLargeSize,
      lineHeight: (block.level ?? 1) <= 1 ? QhType.headlineLine
        : (block.level ?? 1) === 2 ? QhType.titleLargeLine
          : (block.level ?? 1) === 3 ? QhType.titleMediumLine : QhType.bodyLargeLine,
      fontWeight: (block.level ?? 1) <= 1 || (block.level ?? 1) >= 4
        ? QhWeights.bold : QhWeights.semibold,
      onOpenLink: (url: string) => { this.openLink(url); }
    })
  }

  @Builder
  blockView(block: MarkdownBlock) {
    if (block.kind === 'heading') {
      this.headingView(block)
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
      .border({ width: { left: MARKDOWN_QUOTE_BAR_WIDTH }, color: qhColors(this.dark).line })
    } else if (block.kind === 'code') {
      QhMarkdownCodeBlock({
        text: block.text ?? '',
        lang: block.lang ?? '',
        dark: this.dark,
      })
    } else if (block.kind === 'table') {
      QhMarkdownTableBlock({
        block: block,
        dark: this.dark,
        onOpenLink: (url: string) => { this.openLink(url); }
      })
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
            .lineHeight(QhType.bodyLargeLine)
            .fontColor(item.task !== undefined && item.task.checked === true ? qhColors(this.dark).muted : qhColors(this.dark).ink)
            .constraintSize({ minWidth: MARKDOWN_LIST_MARKER_WIDTH })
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
        if (this.truncated) {
          Text('内容过长，仅显示前一部分')
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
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
