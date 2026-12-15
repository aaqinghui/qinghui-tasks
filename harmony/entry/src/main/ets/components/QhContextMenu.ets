import { QhSheetHandle } from './QhFormHost';
import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';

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

/** The panel body; the page hosts it in a window-level bottom dialog. */
@ComponentV2
export struct QhContextMenu {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param title: string = '';
  @Param actions: QhContextAction[] = [];
  @Param dark: boolean = false;
  @Param bottomInset: number = 0;
  @Event onAction: (action: QhContextAction) => void = (action: QhContextAction) => {};

  private radius(): number {
    const role = qhRole(this.appearancePage, 'menu');
    return role.customRadius ? role.radius : QhRadius.xl;
  }

  build() {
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
          this.onAction(action);
        })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(action.label)
      }, (action: QhContextAction, index: number) => `${index}:${action.label}`)
      Row().height(QhSpacing.sm)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 8 + this.bottomInset })
    .background(qhRoleColors(this.dark, this.appearancePage, 'menu').surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
    })
    .borderRadius({
      topLeft: this.radius(),
      topRight: this.radius()
    })
  }
}
