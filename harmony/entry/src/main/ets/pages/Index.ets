import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import {
  GalleryButtons,
  GalleryChips,
  GalleryFields,
  GallerySnackbar,
  GalleryTask,
  GALLERY_TASKS
} from '../data/GalleryData';
import { QhBottomBar, QhSegmented, QhTopBar } from '../components/QhNavigation';
import { QhBottomSheet, QhDialog, QhSnackbar } from '../components/QhFeedback';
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
import { QhEmptyState, QhSectionHeader, QhTaskRow } from '../components/QhBusiness';
import { QhGalleryHero, QhGallerySectionHeading } from '../components/GalleryChrome';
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
struct Index {
  private scroller: Scroller = new Scroller();
  @Local dark: boolean = false;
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
  @Local sectionExpanded: boolean = true;
  @Local sectionCollapsedExpanded: boolean = false;

  aboutToAppear(): void {
    this.applySystemBars(false);
  }

  private applySystemBars(dark: boolean): void {
    const colors: QhColors = qhColors(dark);
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return;
    }
    const context = hostContext as common.UIAbilityContext;
    window.getLastWindow(context).then((windowClass: window.Window) => {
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
    }).catch((error: BusinessError) => {
      console.error(`Qh Gallery window lookup failed: ${error.message}`);
    });
  }

  private setDark(dark: boolean): void {
    if (this.dark === dark) {
      return;
    }
    this.dark = dark;
    this.applySystemBars(dark);
  }

  private revealSnackbar(): void {
    this.showSnackbar = true;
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
            icon: 'plus',
            dark: this.dark,
            onTap: () => {
              this.showSheet = true;
            }
          })
          QhIconButton({
            icon: 'search',
            dark: this.dark,
            isEnabled: false,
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
  selectionAndInputSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '02',
        title: '选择与输入',
        note: 'QhChip · 完成框 · QhTextField',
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
  navigationSection() {
    Column({ space: QhSpacing.sm }) {
      QhGallerySectionHeading({
        number: '03',
        title: '导航',
        note: 'QhTopBar · QhSegmented · QhBottomBar',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
        Column() {
          QhTopBar({
            title: '任务',
            subtitle: '今天',
            dark: this.dark,
            showBack: true,
            showSearch: true,
            showMore: true,
            onBack: () => {},
            onSearch: () => {
              this.revealSnackbar();
            },
            onMore: () => {
              this.showSheet = true;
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
            selected: this.bottomSelected,
            dark: this.dark,
            onSelect: (index: number) => {
              this.bottomSelected = index;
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
        number: '04',
        title: '反馈',
        note: 'QhDialog · QhSheet · QhSnackbar · QhProgress',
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
        number: '05',
        title: '业务组件',
        note: 'QhTaskRow · QhSectionHeader · QhEmptyState',
        dark: this.dark
      })
      Column({ space: QhSpacing.md }) {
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
        Column() {
          ForEach(GALLERY_TASKS, (task: GalleryTask, index: number) => {
            QhTaskRow({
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
        .backgroundColor(qhColors(this.dark).surface)
        .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
        .borderRadius(QhRadius.lg)
        Column() {
          QhEmptyState({ dark: this.dark })
        }
        .width('100%')
        .backgroundColor(qhColors(this.dark).surface)
        .borderRadius(QhRadius.lg)
      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).canvas)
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
        number: '06',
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
        QhTopBar({
          title: 'Qh Gallery',
          subtitle: '组件验收 · 固定文案',
          dark: this.dark,
          showSearch: true,
          showMore: true,
          onSearch: () => {
            this.revealSnackbar();
          },
          onMore: () => {
            this.showSheet = true;
          }
        })
        Scroll(this.scroller) {
          Column({ space: QhSpacing.xl }) {
            QhGalleryHero({
              dark: this.dark,
              onThemeChange: (dark: boolean) => {
                this.setDark(dark);
              }
            })
            this.buttonsSection()
            this.selectionAndInputSection()
            this.navigationSection()
            this.feedbackSection()
            this.businessSection()
            this.pickerSection()
            Row().height(QhSpacing.xl)
          }
          .width('100%')
          .padding({
            left: QhSpacing.md,
            right: QhSpacing.md,
            top: QhSpacing.md,
            bottom: QhSpacing.sm
          })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        QhBottomBar({
          selected: this.bottomSelected,
          dark: this.dark,
          onSelect: (index: number) => {
            this.bottomSelected = index;
          }
        })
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
          .margin({ bottom: QhControl.bottomBarHeight + QhSpacing.sm })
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
