import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhChip } from './QhPrimitives';

@ComponentV2
export struct QhSettingsSectionTitle {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param title: string = '';
  @Param dark: boolean = false;

  build() {
    Text(this.title)
      .width('100%')
      .padding({
        left: QhSpacing.xxs,
        top: qhRole(this.page || this.appearancePage, 'heading').gap,
        bottom: 7
      })
      .fontSize(QhType.labelLargeSize)
      .lineHeight(QhType.labelLargeLine)
      .fontWeight(QhWeights.medium)
      .fontColor(qhRole(this.page || this.appearancePage, 'heading').accent.length > 0
        ? qhRoleColors(this.dark, this.page || this.appearancePage, 'heading').primary
        : qhColors(this.dark).mutedStrong)
  }
}

@ComponentV2
export struct QhSettingsSurface {
  @Param page: string = 'settings';
  @Param dark: boolean = false;
  @BuilderParam content: () => void;

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .backgroundColor(qhRole(this.page, 'card').accent.length > 0
      ? qhRoleColors(this.dark, this.page, 'card').primarySoft
      : qhColors(this.dark).surface)
    .borderRadius(qhRole(this.page, 'card').radius)
    .clip(true)
  }
}

@ComponentV2
export struct QhSettingsIconTile {
  @Param icon: string = '';
  @Param dark: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhIcon({ name: this.icon, color: qhColors(this.dark).mutedStrong, iconSize: 19 })
    }
    .width(34)
    .height(34)
    .borderRadius(11)
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

@ComponentV2
export struct QhSettingsActionRow {
  @Param page: string = 'settings';
  @Param dark: boolean = false;
  @Param icon: string = '';
  @Param title: string = '';
  @Param description: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: QhSpacing.sm }) {
      QhSettingsIconTile({ icon: this.icon, dark: this.dark })
      Text(this.title)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontWeight(QhWeights.medium)
        .fontColor(qhColors(this.dark).ink)
      if (this.description.length > 0) {
        Text(this.description)
          .constraintSize({ maxWidth: 150 })
          .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .textAlign(TextAlign.End)
      }
      QhIcon({
        name: 'chevron_right',
        color: qhRole(this.page, 'row').accent.length > 0
          ? qhRoleColors(this.dark, this.page, 'row').primary
          : qhColors(this.dark).mutedStrong,
        iconSize: 16
      })
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
    .borderRadius(qhRole(this.page, 'row').radius)
    .focusable(true)
    .onClick(() => {
      this.onTap();
    })
    .accessibilityGroup(true)
    .accessibilityText(this.description.length > 0 ? `${this.title}，${this.description}` : this.title)
  }
}

@ComponentV2
export struct QhSettingsChoiceGrid {
  @Param page: string = 'settings';
  @Param values: string[] = [];
  @Param labels: string[] = [];
  @Param leadingColors: string[] = [];
  @Param selectedIndex: number = -1;
  @Param columns: number = 3;
  @Param dark: boolean = false;
  @Event onSelect: (index: number) => void = (_index: number) => {};

  build() {
    GridRow({
      columns: Math.max(1, Math.min(this.columns, this.values.length)),
      gutter: { x: QhSpacing.xxs, y: QhSpacing.xxs }
    }) {
      ForEach(this.values, (value: string, index: number) => {
        GridCol() {
          QhChip({
            label: this.labels[index] ?? value,
            selected: this.selectedIndex === index,
            segment: true,
            leadingColor: this.leadingColors[index] ?? '',
            dark: this.dark,
            onTap: () => { this.onSelect(index); }
          })
        }
      }, (value: string, index: number) => `${index}:${value}`)
    }
    .width('100%')
  }
}
