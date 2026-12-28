// Shared Form Kit presentation for all eight registered entry components.
// Only one pre-filtered window is available in the form sandbox. Opaque binding
// credentials are validated again by the extension before routing or writing.
class TileRow {
  taskId: string = '';
  occurrenceDate?: string;
  title: string = '';
  detail: string = '';
  definitionKey: string = '';
  version: number = 0;
  complete: boolean = false;
  canCheck: boolean = false;
  overlap: boolean = false;
}

class TileDate {
  label: string = '';
  date: string = '';
  day: number = 0;
  week: number = 0;
  count: number = 0;
  items: TileRow[] = [];
}

class LayoutBudget {
  limit: number = 0;
  weekLimit: number = 0;
  weekHeight: number = 40;
  cellHeight: number = 20;
  calendarFont: number = 12;
  rowHeight: number = 34;
}

class TileWindow {
  layout?: LayoutBudget;
  addLabel?: string;
  title: string = '';
  date: string = '';
  total: number = 0;
  count: number = 0;
  done: number = 0;
  target?: string;
  offset: number = 0;
  until: number = 0;
  rows?: TileRow[];
  days?: TileDate[];
}

class TileFrame {
  kind: string = '';
  key: string = '';
  guard: string = '';
  number: string = '';
  size: string = '';
  identify: boolean = false;
  identifyId: string = '';
  pending?: string[];
  invalid: boolean = false;
  expired: boolean = false;
  privateMode: boolean = false;
  data?: TileWindow;
  theme: string = 'auto';
  font: string = 'normal';
  compact: boolean = false;
  accent: number = 0;
  opacity: number = 100;
  header: boolean = true;
  add: boolean = false;
}

interface TileParams {
  qh_desktop: string;
}
interface CheckParams {
  desk: string;
}

@Component
export struct DesktopTile {
  @Prop @Watch('parse') content: string = '';
  @State frame: TileFrame = new TileFrame();
  @State card: TileWindow = new TileWindow();
  @State waiting: string[] = [];
  private daysOfWeek: string[] = ['一', '二', '三', '四', '五', '六', '日'];

  aboutToAppear(): void {
    this.parse();
  }

  parse(): void {
    try {
      this.frame = JSON.parse(this.content) as TileFrame;
      this.card = this.frame.data ?? new TileWindow();
    } catch (e) {
      this.frame = new TileFrame();
      this.card = new TileWindow();
    }
    this.waiting = this.frame.pending ?? [];
  }

  private ink(): ResourceColor {
    if (this.frame.theme === 'dark') return '#E7EBF5';
    if (this.frame.theme === 'light') return '#182033';
    return $r('app.color.qh_form_ink');
  }

  private surface(): ResourceColor {
    if (this.frame.theme === 'dark') return '#171B24';
    if (this.frame.theme === 'light') return '#FFFFFF';
    return $r('app.color.qh_form_surface');
  }

  private tint(): ResourceColor {
    if (!this.frame.accent) return $r('app.color.qh_form_primary');
    const v = this.frame.accent;
    if (this.frame.theme !== 'dark') return v;
    return 0xFF000000 + Math.floor(((v >> 16 & 255)+255)/2)*65536 +
      Math.floor(((v >> 8 & 255)+255)/2)*256 + Math.floor(((v & 255)+255)/2);
  }

  private fontSizeValue(): number {
    return this.frame.font === 'large' ? 17 : this.frame.font === 'small' ? 12 : 14;
  }

  private limit(): number {
    if(this.card.layout) return this.card.layout.limit;
    if (this.frame.kind === 'monthAgenda') return 2;
    if (this.frame.size === '2×2') return this.frame.compact ? 3 : 2;
    return this.frame.font === 'large' ? 6 : this.frame.compact ? 9 : 7;
  }

  private rowKey(row: TileRow): string {
    return row.taskId + ':' + (row.occurrenceDate ?? '');
  }

  private go(target: string, row?: TileRow, date: string = ''): void {
    const action: Record<string,Object> = {
      'target':target,'key':this.frame.key,'guard':this.frame.guard,
      'date':date,'until':this.card.until,'offset':this.card.offset
    };
    if (target === 'edit' && this.frame.identify) action['identifyId'] = this.frame.identifyId;
    if (row !== undefined) {
      action['taskId'] = row.taskId;
      action['version'] = row.version;
      action['definitionKey'] = row.definitionKey;
      if (row.occurrenceDate) action['occurrenceDate'] = row.occurrenceDate;
      if (target === 'check') {
        if (this.waiting.includes(this.rowKey(row))) return;
        this.waiting = this.waiting.concat([this.rowKey(row)]);
        const params: CheckParams = { desk: JSON.stringify(action) };
        postCardAction(this, { action:'message',params:params });
        return;
      }
    }
    const params: TileParams = { qh_desktop: JSON.stringify(action) };
    postCardAction(this, { action:'router',abilityName:'EntryAbility',params:params });
  }

  @Builder
  heading() {
    Row({space:6}) {
      if (this.frame.header) {
        Text(this.card.title)
          .fontSize(this.fontSizeValue()+1).fontWeight(FontWeight.Bold).fontColor(this.tint())
          .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
          .onClick(() => this.go('open'))
      } else {
        Blank()
      }
      if (this.frame.header && (this.frame.kind === 'today' || this.frame.kind === 'list')) {
        Text(String(this.card.total)).fontSize(12).fontColor(this.ink())
      }
      if (this.frame.add) {
        Text('＋').fontSize(23).fontColor(this.tint()).width(36).height(36)
          .textAlign(TextAlign.Center).accessibilityText(this.card.addLabel ?? '快速添加')
          .onClick(() => this.go('add'))
      }
    }.width('100%').height(this.card.layout?.rowHeight ?? 36)
  }

  @Builder
  listRows() {
    if ((this.card.rows ?? []).length === 0) {
      Text('暂无待办').fontColor(this.ink()).fontSize(this.fontSizeValue()).layoutWeight(1)
    } else {
      ForEach((this.card.rows ?? []).slice(0,this.limit()), (item: TileRow) => {
        Row({space:4}) {
          if (item.canCheck && !this.waiting.includes(this.rowKey(item))) {
            Text('○').fontSize(20).fontColor(this.tint()).width(28).height('100%').textAlign(TextAlign.Center)
              .accessibilityText('完成'+item.title)
              .onClick(() => this.go('check',item))
          }
          Text(this.waiting.includes(this.rowKey(item)) ? '打开确认' : item.title)
            .fontColor(this.ink()).fontSize(this.fontSizeValue())
            .backgroundColor(this.frame.opacity < 75 ? this.surface():Color.Transparent)
            .decoration({type:item.complete ? TextDecorationType.LineThrough : TextDecorationType.None})
            .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis}).layoutWeight(1)
            .onClick(() => this.go(this.waiting.includes(this.rowKey(item)) ? 'retry':'task',item))
          if (item.detail && this.frame.size !== '2×2') {
            Text(item.detail).fontSize(11).fontColor(this.ink()).constraintSize({maxWidth:'40%'})
              .maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis})
              .onClick(() => this.go(this.waiting.includes(this.rowKey(item)) ? 'retry':'task',item))
          }
        }.width('100%').height(this.card.layout?.rowHeight ?? (this.frame.compact ? 26 : 32))
      }, (t: TileRow) => this.rowKey(t)+this.frame.guard+String(t.version))
      if (this.card.count > this.limit()) {
        Text('还有 '+String(this.card.count-this.limit())+' 项').fontSize(12).fontColor(this.tint())
          .onClick(() => this.go(this.frame.kind === 'monthAgenda'?'date':'open',undefined,this.card.date))
      }
    }
  }

  @Builder
  fiveDays() {
    Row({space:3}) {
      ForEach(this.card.days ?? [], (day: TileDate) => {
        Column({space:4}) {
          Text('周'+this.daysOfWeek[day.week-1]).fontSize(12).fontColor(this.ink())
          Text(day.label || String(day.day)).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.tint())
          ForEach(day.items.slice(0,this.card.layout?.weekLimit ?? 4), (item: TileRow) => {
            Column() {
              Text((item.overlap?'! ':'')+item.title).fontSize(11).fontColor(item.overlap?this.tint():this.ink()).maxLines(1)
                .textOverflow({overflow:TextOverflow.Ellipsis})
              Text(item.detail).fontSize(10).fontColor(this.tint()).maxLines(1)
            }.width('100%').height(this.card.layout?.weekHeight ?? 40).justifyContent(FlexAlign.Center)
              .onClick(() => this.go('task',item,day.date))
          }, (item: TileRow) => this.rowKey(item)+String(item.version))
          if (day.count > (this.card.layout?.weekLimit ?? 4)) {
            Text('+'+String(day.count-(this.card.layout?.weekLimit ?? 4))).fontSize(12).fontColor(this.tint())
          }
        }.height('100%').layoutWeight(1).onClick(() => this.go('date',undefined,day.date))
      }, (day: TileDate) => JSON.stringify(day))
    }.width('100%').layoutWeight(1)
    if(this.card.layout?.weekLimit === 0 && this.limit()>0) {
      this.listRows()
    }
  }

  @Builder
  month() {
    Row() {
      ForEach(this.daysOfWeek,(day:string) => {
        Text(day).height(this.card.layout?.cellHeight ?? 25).fontSize(String(this.card.layout?.calendarFont ?? 11)+'vp').fontColor(this.tint()).textAlign(TextAlign.Center).layoutWeight(1)
      })
    }.width('100%')
    Flex({wrap:FlexWrap.Wrap}) {
      ForEach(this.daysOfWeek.slice(0,(this.card.days?.[0]?.week ?? 1)-1),(d:string) => {
        Text('').width('14.28%').height(this.card.layout?.cellHeight ?? 25)
      })
      ForEach(this.card.days ?? [],(day: TileDate) => {
        Text(String(day.day)+(day.count>0?'·':'')).width('14.28%').height(this.card.layout?.cellHeight ?? 25)
          .fontSize(String(this.card.layout?.calendarFont ?? 12)+'vp').maxLines(1).textAlign(TextAlign.Center)
          .fontColor(day.date === this.card.date ? this.surface():this.ink())
          .backgroundColor(day.date === this.card.date ? this.tint():Color.Transparent)
          .borderRadius(12).accessibilityText(day.date+'，'+String(day.count)+'项')
          .onClick(() => this.go('date',undefined,day.date))
      },(day:TileDate) => JSON.stringify(day))
    }.width('100%')
    if(this.limit()>0){this.listRows()}
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor(this.surface())
        .opacity((this.frame.opacity ?? 100)/100)
      Column({space:2}) {
        if (this.frame.identify) {
          Text('小组件 · '+this.frame.number).fontSize(18).fontColor(this.ink())
        } else if (this.frame.data === undefined) {
          Text(this.frame.invalid ? '来源不可用 · 重新选择' :
            this.frame.expired ? '打开清辉更新' : '点此设置 '+(this.frame.number ?? ''))
            .fontSize(14).fontColor(this.ink()).textAlign(TextAlign.Center)
        } else if (this.frame.privateMode) {
          Text(this.card.title).fontSize(this.fontSizeValue()).fontColor(this.ink())
          Text(String(this.card.total)+' 项').fontSize(26).fontColor(this.tint())
          Text(this.card.date).fontSize(11).fontColor(this.ink())
        } else if (this.frame.kind === 'assistant' || this.frame.kind === 'quickAdd') {
          Text(this.frame.kind === 'assistant'?'✧':'＋').fontSize(32).fontColor(this.tint())
          Text(this.card.title).fontSize(this.fontSizeValue()).fontColor(this.ink())
          if (this.card.target) {
            Text(this.card.target).fontSize(12).fontColor(this.tint()).maxLines(1)
          }
        } else if (this.frame.kind === 'dayProgress') {
          Progress({value:this.card.done,total:Math.max(1,this.card.done+this.card.total),type:ProgressType.Ring})
            .width(64).height(64).color(this.tint())
          Text(this.card.done+this.card.total === 0 ? '暂无安排' :
            '已完成 '+this.card.done+'/'+(this.card.done+this.card.total)).fontSize(this.fontSizeValue()).fontColor(this.ink())
        } else if (this.frame.kind === 'nextTask') {
          if (this.card.rows && this.card.rows.length > 0) {
            Text(this.card.rows[0].detail).fontColor(this.tint()).fontSize(this.fontSizeValue())
            Text(this.card.rows[0].title).fontColor(this.ink()).fontSize(this.fontSizeValue()+2).maxLines(2)
              .textOverflow({overflow:TextOverflow.Ellipsis})
          } else {
            Text('近期没有定时安排').fontSize(14).fontColor(this.ink())
          }
        } else {
          if (this.frame.header || this.frame.add) {
            this.heading()
          }
          if (this.frame.kind === 'fiveDays') {
            this.fiveDays()
          } else if (this.frame.kind === 'monthAgenda') {
            this.month()
          } else {
            this.listRows()
          }
        }
      }.padding(10).width('100%').height('100%').justifyContent(FlexAlign.Center)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          if (this.frame.kind === 'nextTask' && this.card.rows && this.card.rows.length > 0) {
            this.go('task',this.card.rows[0]);
          } else {
            this.go(this.frame.data === undefined || this.frame.identify ? 'edit':'open');
          }
        })
    }.width('100%').height('100%').borderRadius(16).clip(true)
  }
}
