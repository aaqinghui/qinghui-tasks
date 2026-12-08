import { QhFormHost, QhSheetHandle } from './QhFormHost';
import { qhRole } from '../theme/AppearanceTheme';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';

export class QhContextAction {
  label: string;
  destructive: boolean;
  onAction: () => void;

  constructor(label: string, onAction: () => void, destructive: boolean = false) {
    this.label = label;
    this.onAction = onAction;
    this.destructive = destructive;
  }
}

/** A bottom action menu for long-press targets; dismisses before invoking the action. */
@ComponentV2
export struct QhContextMenu {
  @Param page: string = '';
  @Param title: string = '';
  @Param actions: QhContextAction[] = [];
  @Param dark: boolean = false;
  @Event onDismiss: () => void = () => {};

  build() {
    QhFormHost({
      presentation: 'sheet',
      customPanel: true,
      dismissOnBackdrop: true,
      page: this.page,
      dark: this.dark,
      onDismiss: this.onDismiss,
      body: () => { this.panel() }
    })
  }

  @Builder
  panel() {
    Column({ space: 2 }) {
      QhSheetHandle({ dark: this.dark })
      if (this.title.length > 0) {
        Text(this.title)
          .width('100%')
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 14, right: 14, top: 4, bottom: 8 })
      }
      ForEach(this.actions, (action: QhContextAction, index: number) => {
        Row() {
          Text(action.label)
            .fontSize(QhType.bodyLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(action.destructive ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 14, right: 14, top: 13, bottom: 13 })
        .onClick(() => {
          action.onAction();
          this.onDismiss();
        })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(action.label)
      }, (action: QhContextAction, index: number) => `${index}:${action.label}`)
      Row().height(QhSpacing.sm)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 8 })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({
      topLeft: qhRole(this.page, 'sheet').radius,
      topRight: qhRole(this.page, 'sheet').radius
    })
  }
}
