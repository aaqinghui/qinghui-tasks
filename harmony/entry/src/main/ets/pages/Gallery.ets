import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { uiAppearance, window } from '@kit.ArkUI';
import { GalleryButtons, GalleryChips, GalleryFields, GallerySnackbar, GALLERY_TASKS,
  GalleryTask } from '../data/GalleryData';
import { QhGallerySectionHeading } from '../components/GalleryChrome';
import { QhEmptyState, QhGalleryTaskRow, QhSectionHeader } from '../components/QhBusiness';
import { QhBottomSheet, QhDialog, QhSnackbar } from '../components/QhFeedback';
import { QhIcon } from '../components/QhIcon';
import { QhMenu } from '../components/QhMenu';
import { ThemePalette } from '../data/AppPreferences';
import { QH_ICON_NAMES, QH_ICON_SOURCE_COUNT } from '../data/QhIconNames';
import { QhBottomBar, QhSegmented, QhTopBar } from '../components/QhNavigation';
import { QhDatePickerDialog, QhTimePickerDialog } from '../components/QhPickers';
import {
  QhButton,
  QhCheckbox,
  QhChip,
  QhDivider,
  QhFloatingActionButton,
  QhIconButton,
  QhProgress,
  QhRadioButton,
  QhSwitch,
  QhTaskCheckbox,
  QhTextButton,
  QhTextField
} from '../components/QhPrimitives';
import {
  QhBorder,
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  QhColors,
  qhColors
} from '../theme/QinghuiTheme';

@Entry
@ComponentV2
struct Gallery {
  private scroller: Scroller = new Scroller();
  @Local dark: boolean = false;
  @Local iconMode: boolean = false;
  @Local bottomSelected: number = 0;
  @Local segmentSelected: number = 0;
  @Local filterSelected: boolean = true;
  @Local categorySelected: boolean = false;
  @Local tagSelected: boolean = true;
  @Local taskChecked: boolean = true;
  @Local plainChecked: boolean = false;
  @Local switchOn: boolean = true;
  @Local radioSelected: boolean = true;
  @Local fieldTitle: string = GalleryFields.title;
  @Local fieldNote: string = GalleryFields.note;
  @Local errorField: string = '';
  @Local showDialog: boolean = false;
  @Local showSheet: boolean = false;
  @Local showSnackbar: boolean = false;
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local menuPalette: string = ThemePalette.qinghui;
  @Local menuLargeFont: boolean = false;
  @Local menuManualSort: boolean = true;
  @Local menuOpen: boolean = false;
  @Local sectionExpanded: boolean = true;
  @Local sectionCollapsedExpanded: boolean = false;

  aboutToAppear(): void {
    this.applySystemBars();
  }

  onPageShow(): void {
    try {
      this.menuLargeFont = uiAppearance.getFontScale() >= 1.4;
    } catch (_) {
      this.menuLargeFont = false;
    }
  }

  private applySystemBars(): void {
    const colors: QhColors = qhColors(this.dark);
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return;
    }
    window.getLastWindow(hostContext as common.UIAbilityContext)
      .then((windowClass: window.Window) => {
        windowClass.setWindowSystemBarProperties({
          statusBarColor: colors.surface,
          statusBarContentColor: colors.ink,
          navigationBarColor: colors.surface,
          navigationBarContentColor: colors.ink,
          enableStatusBarAnimation: true,
          enableNavigationBarAnimation: true
        }).catch((error: BusinessError) => {
          console.error(`Qh Gallery system bar update failed: ${error.message}`);
        });
      })
      .catch((error: BusinessError) => {
        console.error(`Qh Gallery window lookup failed: ${error.message}`);
      });
  }

  private setDark(dark: boolean): void {
    if (this.dark === dark) {
      return;
    }
    this.dark = dark;
    this.applySystemBars();
  }

  private revealSnackbar(): void {
    this.showSnackbar = true;
  }

  @Builder
  utilityHeader() {
    Row({ space: QhSpacing.sm }) {
      Column({ space: 1 }) {
        Text('Qh Gallery')
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text('组件目录 · 固定 fixture')
          .fontSize(10)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhSegmented({
        labels: ['组件', '图标'],
        selected: this.iconMode ? 1 : 0,
        dark: this.dark,
        compact: true,
        onSelect: (index: number) => {
          this.iconMode = index === 1;
        }
      })
        .width(84)
      QhSegmented({
        labels: ['浅', '深'],
        selected: this.dark ? 1 : 0,
        dark: this.dark,
        compact: true,
        onSelect: (index: number) => {
          this.setDark(index === 1);
        }
      })
        .width(66)
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({
      left: QhSpacing.md,
      right: QhSpacing.md,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buttonsSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '01',
        title: '基础按钮',
        note: 'QhButton · QhTextButton · QhIconButton · QhFAB',
        dark: this.dark
      })
      Column({ space: QhSpacing.sm }) {
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: GalleryButtons.primary,
            tone: 'primary',
            dark: this.dark,
            onTap: () => {
              this.revealSnackbar();
            }
          })
          QhButton({
            label: GalleryButtons.secondary,
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.revealSnackbar();
            }
          })
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: GalleryButtons.danger,
            tone: 'danger',
            dark: this.dark,
            onTap: () => {
              this.showDialog = true;
            }
          })
          QhTextButton({
            label: GalleryButtons.text,
            dark: this.dark,
            onTap: () => {}
          })
          Blank()
        }
        .width('100%')
        Row({ space: QhSpacing.sm }) {
          QhIconButton({
            icon: 'add',
            label: GalleryButtons.primary,
            dark: this.dark,
            onTap: () => {
              this.showSheet = true;
            }
          })
          QhIconButton({
            icon: 'search',
            label: '搜索',
            dark: this.dark,
            isEnabled: false,
            onTap: () => {}
          })
          QhIconButton({
            icon: 'settings',
            label: '设置',
            dark: this.dark,
            onTap: () => {}
          })
          QhFloatingActionButton({
            dark: this.dark,
            onTap: () => {
              this.showSheet = true;
            }
          })
          Blank()
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: GalleryButtons.loading,
            tone: 'primary',
            dark: this.dark,
            loading: true,
            onTap: () => {}
          })
          QhButton({
            label: GalleryButtons.text,
            tone: 'secondary',
            dark: this.dark,
            isEnabled: false,
            onTap: () => {}
          })
          Blank()
        }
        .width('100%')
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  selectionSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '02',
        title: '选择控件',
        note: 'QhChip · 完成框 · QhCheckbox · QhSwitch · QhRadioButton',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        Flex({ wrap: FlexWrap.Wrap, direction: FlexDirection.Row }) {
          QhChip({
            label: GalleryChips.filter,
            selected: this.filterSelected,
            dark: this.dark,
            onTap: () => {
              this.filterSelected = !this.filterSelected;
            }
          })
            .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
          QhChip({
            label: GalleryChips.category,
            selected: this.categorySelected,
            dark: this.dark,
            onTap: () => {
              this.categorySelected = !this.categorySelected;
            }
          })
            .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
          QhChip({
            label: GalleryChips.tag,
            selected: this.tagSelected,
            dark: this.dark,
            onTap: () => {
              this.tagSelected = !this.tagSelected;
            }
          })
            .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
          QhChip({
            label: GalleryChips.priority,
            selected: false,
            dark: this.dark,
            isEnabled: false,
            onTap: () => {}
          })
            .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        }
        .width('100%')
        Column() {
          Row({ space: QhSpacing.xs }) {
            QhTaskCheckbox({
              checked: false,
              dark: this.dark,
              onCheckedChange: (checked: boolean) => {}
            })
            Text(GalleryChips.filter)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).ink)
            Blank()
            QhTaskCheckbox({
              checked: this.taskChecked,
              primary: true,
              dark: this.dark,
              onCheckedChange: (checked: boolean) => {
                this.taskChecked = checked;
              }
            })
            Text(GalleryChips.category)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).ink)
          }
          .width('100%')
          .height(QhControl.minTouch)
          .alignItems(VerticalAlign.Center)
          QhDivider({ dark: this.dark, inset: QhSpacing.xs })
          Row({ space: QhSpacing.xs }) {
            QhCheckbox({
              checked: this.plainChecked,
              dark: this.dark,
              onCheckedChange: (checked: boolean) => {
                this.plainChecked = checked;
              }
            })
            Text(GalleryChips.tag)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).ink)
            Blank()
            QhSwitch({
              checked: this.switchOn,
              dark: this.dark,
              onCheckedChange: (checked: boolean) => {
                this.switchOn = checked;
              }
            })
          }
          .width('100%')
          .height(QhControl.minTouch)
          .alignItems(VerticalAlign.Center)
          QhDivider({ dark: this.dark, inset: QhSpacing.xs })
          Row({ space: QhSpacing.xs }) {
            QhRadioButton({
              selected: this.radioSelected,
              dark: this.dark,
              onTap: () => {
                this.radioSelected = true;
              }
            })
            Text(GalleryChips.priority)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).ink)
            Blank()
            QhTaskCheckbox({
              indeterminate: true,
              dark: this.dark,
              isEnabled: false,
              onCheckedChange: (checked: boolean) => {}
            })
          }
          .width('100%')
          .height(QhControl.minTouch)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  inputSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '03',
        title: '输入控件',
        note: '单行 · 多行 · 错误 · 禁用',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        QhTextField({
          value: this.fieldTitle,
          label: '标题',
          placeholder: GalleryFields.placeholder,
          dark: this.dark,
          onValueChange: (value: string) => {
            this.fieldTitle = value;
          }
        })
        QhTextField({
          value: this.fieldNote,
          placeholder: GalleryFields.placeholder,
          dark: this.dark,
          multiline: true,
          onValueChange: (value: string) => {
            this.fieldNote = value;
          }
        })
        QhTextField({
          value: this.errorField,
          label: '标题',
          placeholder: GalleryFields.placeholder,
          helper: GalleryFields.error,
          dark: this.dark,
          isError: true,
          onValueChange: (value: string) => {
            this.errorField = value;
          }
        })
        QhTextField({
          value: GalleryFields.note,
          label: '描述',
          placeholder: GalleryFields.placeholder,
          dark: this.dark,
          isEnabled: false,
          onValueChange: (value: string) => {}
        })
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  menuExample() {
    QhMenu({
      triggerId: 'qh-gallery-menu',
      triggerLabel: '菜单示例',
      dark: this.dark,
      largeFont: this.menuLargeFont,
      palette: this.menuPalette,
      open: this.menuOpen,
      onVisibilityChange: (visible: boolean) => {
        this.menuOpen = visible;
      },
      items: [
        { id: 'select', label: '多选任务', icon: 'checklist', action: () => { this.revealSnackbar(); } },
        {
          id: 'sort', label: '排序方式', icon: 'sort', value: this.menuManualSort ? '手动' : '日期',
          sectionStart: true, opensSubmenu: true
        }
      ],
      submenuTitle: '排序方式',
      submenuItems: [
        { id: 'date', label: '按日期', selected: !this.menuManualSort, action: () => { this.menuManualSort = false; } },
        { id: 'manual', label: '手动排序', selected: this.menuManualSort, action: () => { this.menuManualSort = true; } },
        { id: 'priority', label: '按优先级', enabled: false }
      ]
    })
  }

  @Builder
  navigationSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '04',
        title: '导航控件',
        note: 'QhTopBar · QhMenu · QhSegmented · QhBottomBar',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        QhSegmented({
          labels: ['清辉蓝', '海松青'],
          selected: this.menuPalette === ThemePalette.ocean ? 1 : 0,
          dark: this.dark,
          onSelect: (index: number) => {
            this.menuPalette = index === 1 ? ThemePalette.ocean : ThemePalette.qinghui;
          }
        })
        Column() {
          QhTopBar({
            title: '任务',
            subtitle: '今天',
            dark: this.dark,
            showBack: true,
            showSearch: true,
            showMore: false,
            onBack: () => {},
            onSearch: () => {
              this.revealSnackbar();
            },
            trailingAction: () => {
              this.menuExample();
            }
          })
        }
        .width('100%')
        .clip(true)
        .borderRadius(QhRadius.md)
        QhSegmented({
          labels: ['列表', '日', '月'],
          selected: this.segmentSelected,
          dark: this.dark,
          onSelect: (index: number) => {
            this.segmentSelected = index;
          }
        })
        Column() {
          QhBottomBar({
            sections: ['tasks', 'matrix', 'calendar'],
            selectedSection: this.bottomSelected === 1
              ? 'matrix'
              : (this.bottomSelected === 2 ? 'calendar' : 'tasks'),
            dark: this.dark,
            onSelect: (section: string) => {
              this.bottomSelected = section === 'matrix'
                ? 1
                : (section === 'calendar' ? 2 : 0);
            }
          })
        }
        .width('100%')
        .clip(true)
        .borderRadius(QhRadius.md)
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  feedbackSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '05',
        title: '反馈控件',
        note: 'QhDialog · QhSheet · QhSnackbar · QhProgress · QhDivider',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        Row({ space: QhSpacing.md }) {
          Column({ space: QhSpacing.xs }) {
            QhProgress({ value: 72, dark: this.dark })
            QhDivider({ dark: this.dark })
          }
          .layoutWeight(1)
          QhProgress({ value: 68, dark: this.dark, circular: true })
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: '弹窗',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.showDialog = true;
            }
          })
          QhButton({
            label: '底部面板',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.showSheet = true;
            }
          })
          Blank()
        }
        .width('100%')
        QhSnackbar({
          message: GallerySnackbar.message,
          action: GallerySnackbar.action,
          dark: this.dark,
          onAction: () => {
            this.revealSnackbar();
          }
        })
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  businessSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '06',
        title: '业务组件',
        note: 'QhTaskRow · QhSectionHeader · QhEmptyState',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        Column({ space: QhSpacing.xs }) {
          QhSectionHeader({
            dark: this.dark,
            expanded: this.sectionExpanded,
            onToggle: () => {
              this.sectionExpanded = !this.sectionExpanded;
            }
          })
          QhSectionHeader({
            dark: this.dark,
            expanded: this.sectionCollapsedExpanded,
            onToggle: () => {
              this.sectionCollapsedExpanded = !this.sectionCollapsedExpanded;
            }
          })
        }
        .width('100%')
        Column() {
          ForEach(GALLERY_TASKS, (task: GalleryTask, index: number) => {
            QhGalleryTaskRow({
              task: task,
              dark: this.dark,
              showDivider: index < GALLERY_TASKS.length - 1,
              onToggle: () => {
                this.revealSnackbar();
              },
              onTap: () => {
                this.revealSnackbar();
              }
            })
          }, (task: GalleryTask, index: number) => `${index}-${task.title}`)
        }
        .width('100%')
        .clip(true)
        Column() {
          QhEmptyState({ dark: this.dark, iconKind: 'inbox' })
        }
        .width('100%')
        .clip(true)
        Column() {
          QhEmptyState({
            dark: this.dark,
            title: '任务暂时无法读取',
            body: '本地数据初始化失败，请重试。',
            iconKind: 'close',
            tone: 'danger'
          })
        }
        .width('100%')
        .clip(true)
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  pickerSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '07',
        title: '日期与时间',
        note: 'QhDatePickerDialog · QhTimePickerDialog',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: '打开日期选择器',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.showDatePicker = true;
            }
          })
          QhButton({
            label: '不可用日期',
            tone: 'secondary',
            dark: this.dark,
            isEnabled: false,
            onTap: () => {}
          })
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: '打开时间选择器',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.showTimePicker = true;
            }
          })
          QhButton({
            label: '不可用时间',
            tone: 'secondary',
            dark: this.dark,
            isEnabled: false,
            onTap: () => {}
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.lg)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  componentDirectory() {
    Scroll(this.scroller) {
      Column({ space: QhSpacing.lg }) {
        this.buttonsSection()
        this.selectionSection()
        this.inputSection()
        this.navigationSection()
        this.feedbackSection()
        this.businessSection()
        this.pickerSection()
        Row().height(QhSpacing.xl)
      }
      .width('100%')
      .padding({
        left: 14,
        right: 14,
        top: QhSpacing.sm,
        bottom: QhSpacing.sm
      })
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .padding({ bottom: QhSpacing.xs })
  }

  @Builder
  iconCell(name: string) {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(40)
          .height(40)
          .borderRadius(12)
          .backgroundColor(qhColors(this.dark).canvas)
        QhIcon({
          name: name,
          color: qhColors(this.dark).ink,
          iconSize: QhControl.iconLg
        })
      }
      .width(40)
      .height(40)
      Text(name)
        .width('100%')
        .height(24)
        .fontSize(8)
        .fontColor(qhColors(this.dark).mutedStrong)
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .maxFontScale(1.2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(57)
    .height(68)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  iconOverview() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        QhGallerySectionHeading({
          number: '08',
          title: '共享 SVG 图标',
          note: `${QH_ICON_SOURCE_COUNT} / ${QH_ICON_SOURCE_COUNT} 语义覆盖 · 24 × 24 · 2px · round`,
          dark: this.dark
        })
        Column({ space: QhSpacing.sm }) {
          Flex({ wrap: FlexWrap.Wrap, direction: FlexDirection.Row }) {
            ForEach(QH_ICON_NAMES, (name: string) => {
              this.iconCell(name)
            }, (name: string) => name)
          }
          .width('100%')
          Text('图标由 design/icons/svg 生成，页面统一通过 QhIcon 使用。')
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .padding(QhSpacing.xs)
        .backgroundColor(qhColors(this.dark).surface)
        .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
        .borderRadius(QhRadius.lg)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: QhSpacing.sm, bottom: QhSpacing.xl })
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  dialogOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showDialog = false;
        })
      QhDialog({
        dark: this.dark,
        onCancel: () => {
          this.showDialog = false;
        },
        onConfirm: () => {
          this.showDialog = false;
          this.revealSnackbar();
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  datePickerOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showDatePicker = false;
        })
      QhDatePickerDialog({
        dark: this.dark,
        onDismiss: () => {
          this.showDatePicker = false;
        },
        onSelect: (date: string) => {
          this.showDatePicker = false;
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  timePickerOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showTimePicker = false;
        })
      QhTimePickerDialog({
        dark: this.dark,
        onDismiss: () => {
          this.showTimePicker = false;
        },
        onSelect: (time: string) => {
          this.showTimePicker = false;
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  sheetOverlay() {
    Column() {
      Column()
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showSheet = false;
        })
      QhBottomSheet({
        dark: this.dark,
        onClose: () => {
          this.showSheet = false;
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        this.utilityHeader()
        if (this.iconMode) {
          this.iconOverview()
        } else {
          this.componentDirectory()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.showSnackbar) {
        Column() {
          Blank()
          Column() {
            QhSnackbar({
              message: GallerySnackbar.message,
              action: GallerySnackbar.action,
              dark: this.dark,
              onAction: () => {
                this.showSnackbar = false;
              }
            })
          }
          .width('92%')
          .margin({ bottom: QhSpacing.xl })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.showDialog) {
        this.dialogOverlay()
      }
      if (this.showSheet) {
        this.sheetOverlay()
      }
      if (this.showDatePicker) {
        this.datePickerOverlay()
      }
      if (this.showTimePicker) {
        this.timePickerOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}
