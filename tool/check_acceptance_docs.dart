import 'dart:convert';
import 'dart:io';

const _root = '.';
const _documentByPlatform = <String, String>{
  'android': 'docs/acceptance/ANDROID.md',
  'ios': 'docs/acceptance/IOS.md',
  'harmonyos': 'docs/acceptance/HARMONYOS.md',
};

const _implementationStates = <String>{'待判定', '已实现', '差异', '未实现', '暂缓', '不适用'};

const _executionStates = <String>{'未执行', '通过', '失败', '阻塞', '暂缓', '不适用'};

const _stateMatrix = <String>[
  '空',
  '加载',
  '错误',
  '取消',
  '返回',
  '浅色',
  '深色',
  '100%',
  '200%',
  '键盘',
  '长文本',
  '多条',
];

const _gestureLabels = <String, String>{
  'drawer-edge-drag': '侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交',
  'drawer-cancel': '侧栏反向拖回取消与松手落点',
  'task-manual-sort': '任务手动拖动排序、边缘滚动、取消与非手势替代入口',
  'task-long-press': '长按任务打开快捷操作，松手后焦点与滚动保持',
  'pull-to-refresh': '下拉刷新：指示器、阻尼、取消与回落',
  'month-swipe': '月历横向滑动：停住、反向、取消、松手最多翻一月',
  'month-expanded-hold': '展开日期面板时按住、回拖与关闭后的锚点',
  'timeline-scroll': '时间轴横向/纵向滚动、停住与边界',
  'detail-sheet-drag': '任务详情面板上拖、停住、回拖与全屏切换',
  'nested-sheet-back': '任务详情内的子面板逐层返回，保留父草稿',
  'sheet-drag': '底部面板拖动、遮罩点击与取消落点',
  'assistant-scroll': '助手消息滚动、惯性、自动跟随与历史阅读位置',
  'assistant-long-press': '助手消息长按只打开一个菜单并可复制',
  'assistant-subpage-back': '助手整屏子页返回恢复会话、滚动和输入草稿',
  'keyboard-inset': '键盘弹起/收起时输入行可见、面板贴合与返回行为',
  'system-back': '系统返回、顶栏返回与预测性返回的层级和落点',
  'widget-resize': '桌面卡片缩放到最小/常用/最大尺寸后的布局',
};

const _flutterHints = <String, String>{
  'about': 'lib/features/settings/settings_home_page.dart → showAboutDialog',
  'account': 'lib/features/settings/sync_page.dart（账号与服务器需和旧端逐项核对）',
  'agenda': 'lib/features/calendar/calendar_page.dart → 日程列表模式',
  'appearance':
      'lib/features/settings/settings_options_pages.dart → AppearancePage（/appearance）',
  'archive':
      'lib/features/tasks/completed_archive_page.dart → CompletedArchivePage（/completed）',
  'assistant':
      'lib/features/assistant/assistant_page.dart + assistant_settings_pages.dart',
  'backup': 'lib/features/settings/backup_page.dart（本地备份）；S3 页面未实现',
  'board': 'lib/features/tasks/project_board.dart → ProjectBoard',
  'caldisplay':
      'lib/features/calendar/calendar_page.dart → _CalendarOverflowMenu',
  'calendar': 'lib/features/calendar/calendar_page.dart → CalendarPage 月视图',
  'calmenu': 'lib/features/calendar/calendar_page.dart → _CalendarOverflowMenu',
  'confirm': '任务编辑/回收站等页面内的 AlertDialog',
  'conflict': 'lib/features/settings/sync_page.dart → 冲突列表与处理弹窗',
  'controls': '无 Gallery 路由（未见 lib/app/router.dart 对应入口）',
  'date': '任务编辑/计划页使用 showDatePicker',
  'drawer': 'lib/app/app_shell.dart → _QinghuiDrawer',
  'editor': 'lib/features/tasks/task_editor_sheet.dart → showTaskEditor',
  'external': 'lib/features/calendar/external_calendars_page.dart',
  'externalEvent': 'lib/features/calendar/calendar_page.dart → 外部日程只读详情',
  'filter': 'lib/features/calendar/calendar_page.dart 筛选 sheet；任务筛选 sheet 待核对',
  'inbox': 'lib/features/tasks/task_page.dart → TaskPage（收集箱范围）',
  'manage':
      'lib/features/settings/management_page.dart → ProjectsPage（/projects）',
  'matrix': 'lib/features/matrix/matrix_page.dart → MatrixPage',
  'menu': 'lib/features/tasks/task_page.dart → PopupMenuButton',
  'plan': 'lib/features/planning/day_plan_page.dart → DayPlanPage（/day-plan）',
  'quick': 'lib/features/tasks/quick_add_sheet.dart → showQuickAddSheet',
  'repeat': 'lib/features/tasks/task_editor_sheet.dart 与排期面板',
  'review':
      'lib/features/review/weekly_review_page.dart → WeeklyReviewPage（/weekly-review）',
  'search': 'lib/features/tasks/task_page.dart → 内联搜索；全局搜索单独核对',
  'settings':
      'lib/features/settings/settings_home_page.dart → SettingsHomePage',
  'settingsOptions':
      'lib/features/settings/settings_options_pages.dart → MainTabsSettingsPage / CalendarDisplaySettingsPage / CompletedOptionsPage / TrashOptionsPage',
  'shell': 'lib/app/app_shell.dart → AppShell',
  'subscriptionCreate':
      'lib/features/calendar/external_calendars_page.dart → 表单区',
  'sync': 'lib/features/settings/sync_page.dart → SyncPage（/sync）',
  'tags': 'lib/features/tasks/task_editor_sheet.dart → 标签 chips/输入',
  'templates': 'lib/features/templates/list_templates_page.dart（/templates）',
  'time': '任务编辑/排期补丁调用 showTimePicker',
  'timeline': 'lib/features/calendar/calendar_page.dart → 日/三日/周时间轴',
  'today': 'lib/features/tasks/task_page.dart → TaskPage（今天范围）',
  'todaymenu': 'lib/features/tasks/task_page.dart → 今天页头更多操作',
  'trash': 'lib/features/settings/trash_page.dart → TrashPage（/trash）',
  'upcoming': 'lib/features/tasks/task_page.dart → TaskPage（未来 7 天）',
  'weekWidget':
      'android/app/src/main/kotlin/com/qinghui/tasks/flutter/WeekCalendarWidget.kt',
  'widget':
      'android/app/src/main/kotlin/com/qinghui/tasks/flutter/QinghuiWidget.kt、QuickAddWidget.kt',
  'work': 'lib/features/tasks/task_page.dart → TaskPage（清单/所有任务）',
  'workspaceResults': 'lib/features/tasks/task_page.dart 内联搜索结果；跨清单结果待核对',
  'year': 'lib/features/calendar/calendar_page.dart → 年视图',
};

void main(List<String> arguments) {
  final modes = arguments.toSet();
  final unknown = modes.difference(const {
    '--check',
    '--init',
    '--update-summary',
  });
  if (unknown.isNotEmpty) {
    stderr.writeln('未知参数：${unknown.join(', ')}');
    exitCode = 64;
    return;
  }
  final registry = _Registry.load();
  final errors = <String>[];

  if (modes.contains('--init')) {
    _initializeDocuments(registry);
  }

  final readme = File('docs/acceptance/README.md');
  if (!readme.existsSync()) {
    errors.add('缺少 docs/acceptance/README.md');
  } else {
    _validateReadme(readme.readAsStringSync(), registry, errors);
  }

  for (final entry in _documentByPlatform.entries) {
    final file = File(entry.value);
    if (!file.existsSync()) {
      errors.add('缺少 ${entry.value}；可先运行 --init 生成骨架');
      continue;
    }
    var content = file.readAsStringSync();
    final analysis = _analyzeDocument(content);
    _validatePlatformDocument(
      platform: entry.key,
      path: entry.value,
      analysis: analysis,
      registry: registry,
      errors: errors,
    );
    if (modes.contains('--update-summary')) {
      final updated = _replaceSummary(
        content,
        _summaryBlock(entry.key, analysis, registry),
      );
      if (updated != content) {
        file.writeAsStringSync(updated);
        content = updated;
      }
      final updatedAnalysis = _analyzeDocument(content);
      _validateSummary(entry.key, content, updatedAnalysis, errors);
    } else {
      _validateSummary(entry.key, content, analysis, errors);
    }
  }

  if (errors.isEmpty) {
    stdout.writeln(
      '验收文档校验通过：${registry.sceneIds.length} 个场景、'
      '${registry.actions.length} 个注册动作、'
      '${registry.supplementalCount} 个补充交互、'
      '${registry.journeyObservationCount} 条跨场景观察。',
    );
    return;
  }
  stderr.writeln('验收文档校验失败（${errors.length} 项）：');
  for (final error in errors) {
    stderr.writeln('- $error');
  }
  exitCode = 1;
}

void _initializeDocuments(_Registry registry) {
  Directory('docs/acceptance').createSync(recursive: true);
  final readme = File('docs/acceptance/README.md');
  if (!readme.existsSync()) {
    readme.writeAsStringSync(_readmeTemplate(registry));
  }
  for (final entry in _documentByPlatform.entries) {
    final file = File(entry.value);
    if (!file.existsSync()) {
      file.writeAsStringSync(_platformTemplate(entry.key, registry));
    }
  }
}

String _readmeTemplate(_Registry registry) {
  final buffer = StringBuffer();
  buffer.writeln('# 分平台逐页验收');
  buffer.writeln();
  buffer.writeln(
    '本目录是清辉清单 Flutter 版相对原 Android 行为的逐页设备验收协议。'
    '本轮只实际执行 Android；iOS 与鸿蒙保留相同场景、动作和状态骨架，全部保持未执行。',
  );
  buffer.writeln();
  buffer.writeln('## 基线');
  buffer.writeln();
  buffer.writeln('- Flutter 目标：当前仓库提交 `3a6810c`（实施前复核 HEAD 与工作区）。');
  buffer.writeln(
    '- Android 参照：旧仓库当前源码快照 `b8104e03`，包内声明 `1.11.0 (59)`；'
    '该提交不是 `v1.11.0` 发布 tag，历史视觉基线也不作为本批证据。',
  );
  buffer.writeln(
    '- `design/parity/interaction-journeys.json` 记录的 `726abec0 / 1.10.0 (58)` '
    '是历史登记；本批以当前源码与注册表为准，并在落表时保存两端 APK SHA-256。',
  );
  buffer.writeln(
    '- 设备：独立 API 36 模拟器，逻辑视口 390×844（1170×2532 / 480 dpi），'
    '不使用 `emulator-5554`，不修改用户已有 AVD 数据。',
  );
  buffer.writeln(
    '- 数据：仅用 `design/parity/fixtures.json` 与同源版本化合成验收数据包；'
    '真实任务、API Key、个人备份和截图均不进入仓库。',
  );
  buffer.writeln();
  buffer.writeln('## 注册表覆盖');
  buffer.writeln();
  buffer.writeln('| 项目 | 数量 | 说明 |');
  buffer.writeln('| --- | ---: | --- |');
  buffer.writeln(
    '| 页面/场景 | ${registry.sceneIds.length} | '
    '${registry.scenes.length - registry.additional.length} 个 scenes + '
    '${registry.additional.length} 个 additional |',
  );
  buffer.writeln(
    '| 注册动作 | ${registry.actions.length} | '
    '分组动作在 `design/parity/acceptance-inventory.json` 中继续展开 |',
  );
  buffer.writeln(
    '| 补充交互 | ${registry.supplementalCount} | '
    '来自旧端源码、可见控件和系统入口，三端同列 |',
  );
  buffer.writeln(
    '| presentation 定义 | ${registry.presentations.length} | '
    '${registry.referencedPresentations.length} 个当前引用、'
    '${registry.unreferencedPresentations.length} 个历史未引用 |',
  );
  buffer.writeln(
    '| 原生目的地映射 | ${registry.nativeDestinations.length} | '
    '归并到 ${registry.nativeDestinations.values.toSet().length} 个场景 |',
  );
  buffer.writeln(
    '| 跨场景交互观察 | ${registry.journeyObservationCount} | '
    '来自 `interaction-journeys.json` 的全部 examples |',
  );
  buffer.writeln();
  buffer.writeln('## 状态口径');
  buffer.writeln();
  buffer.writeln(
    '每个关键项使用 `实现：`、`执行：`、`证据：` 三个字段。'
    '实现状态：待判定 / 已实现 / 差异 / 未实现 / 暂缓 / 不适用。'
    '执行结果：未执行 / 通过 / 失败 / 阻塞 / 暂缓 / 不适用。',
  );
  buffer.writeln();
  buffer.writeln('- `通过` 只能与“已实现”组合，且必须有非空证据编号。');
  buffer.writeln('- 实际观察到偏差：实现=`差异`、执行=`失败`。');
  buffer.writeln('- 无法通过正常入口触发：执行=`阻塞`，写明缺什么前置条件。');
  buffer.writeln('- ADR 范围外：实现=`暂缓`、执行=`暂缓`，引用 ADR 0005。');
  buffer.writeln('- 页面或状态不存在或不适用：填写理由，不能不留说明。');
  buffer.writeln('- 任何勾选 `[x]` 的行都必须包含证据编号；无证据不得勾选。');
  buffer.writeln();
  buffer.writeln('## Android 证据规则');
  buffer.writeln();
  buffer.writeln(
    '截图、录屏、控件树和临时服务文件只保存在本机被 Git 忽略的 '
    '`build/acceptance/android/` 目录，仓库只写相对证据编号（如 `A-work-01`）。',
  );
  buffer.writeln();
  buffer.writeln(
    '手势使用 `DOWN → MOVE → sleep 停住 → 反向 MOVE → UP/CANCEL` 的独立序列，'
    '至少记录首帧、按住/峰值、取消、稳定、返回五类状态；预测性返回使用真实边缘拖动，'
    '不以 `keyevent 4` 代替。每个破坏性动作先重置到声明的种子。',
  );
  buffer.writeln();
  buffer.writeln(
    '能正常构造的页面才执行；需要写库、隐藏入口或修改冻结 APK 才能构造的状态保持阻塞。'
    '先验证隔离本地服务的 HTTPS/CA 连通性和 Flutter 语义可见性，不以 UIAutomator 节点代替真实 TalkBack。',
  );
  buffer.writeln();
  buffer.writeln('## Presentation 与检查点');
  buffer.writeln();
  for (final entry in registry.presentations.entries) {
    final id = entry.key;
    final value = entry.value as Map<String, dynamic>;
    final used = registry.referencedPresentations.contains(id);
    buffer.writeln('<!-- presentation:$id -->');
    buffer.writeln(
      '- `$id` — ${value['name']}：${value['behavior']}'
      '${used ? '' : '（历史定义，当前 47 场景未引用，不映射为独立页面）'}',
    );
    final checkpoint = registry.checkpoints[id];
    if (checkpoint is Map<String, dynamic>) {
      final parts = checkpoint.entries
          .map((item) => '`${item.key}`=${item.value}')
          .join('；');
      buffer.writeln('  - 检查点：$parts');
    }
  }
  buffer.writeln();
  buffer.writeln('## 原生目的地映射');
  buffer.writeln();
  for (final entry in registry.nativeDestinations.entries) {
    buffer.writeln('<!-- destination:${entry.key}:${entry.value} -->');
    buffer.writeln('- `${entry.key}` → 场景 `${entry.value}`');
  }
  buffer.writeln();
  buffer.writeln('## 平台文件');
  buffer.writeln();
  buffer.writeln('- [Android](ANDROID.md)');
  buffer.writeln('- [iOS](IOS.md)');
  buffer.writeln('- [鸿蒙](HARMONYOS.md)');
  buffer.writeln();
  buffer.writeln('## 校验');
  buffer.writeln();
  buffer.writeln('```sh');
  buffer.writeln('dart run tool/check_acceptance_docs.dart --check');
  buffer.writeln('dart run tool/check_acceptance_docs.dart --update-summary');
  buffer.writeln('```');
  buffer.writeln();
  buffer.writeln(
    '校验器检查精确集合、动作归属、补充交互、手势、presentation、目的地映射、'
    '跨场景观察、状态组合、证据要求和自动统计；只校验结构，不因存在未执行项失败。',
  );
  return buffer.toString();
}

String _platformTemplate(String platform, _Registry registry) {
  final title = switch (platform) {
    'android' => 'Android',
    'ios' => 'iOS',
    'harmonyos' => '鸿蒙',
    _ => platform,
  };
  final buffer = StringBuffer();
  buffer.writeln('# $title 逐页验收表');
  buffer.writeln();
  buffer.writeln('> 本轮仅 Android 执行；iOS 与鸿蒙所有条目保持未执行。');
  buffer.writeln('>');
  buffer.writeln(
    '> 自动统计块由 `dart run tool/check_acceptance_docs.dart --update-summary` 生成，'
    '不要手改块内数字。',
  );
  buffer.writeln();
  buffer.writeln('<!-- acceptance-summary:start -->');
  buffer.writeln('<!-- acceptance-summary:end -->');
  buffer.writeln();
  buffer.writeln('## 勾选说明');
  buffer.writeln();
  buffer.writeln('- 每项都可用 `[ ]` → `[x]` 逐项勾选；任何 `[x]` 必须写证据编号。');
  buffer.writeln('- 状态矩阵中的“不适用”必须在行后写明原因，不把未覆盖项留空当作通过。');
  buffer.writeln('- `settings.s3` 与后台无头同步按 ADR 0005 暂缓；本地 JSON 备份仍须验收。');
  buffer.writeln('- 场景对应的完整代码入口见 `docs/reference/legacy/PAGE_CATALOG.md`。');
  buffer.writeln();
  for (final sceneId in registry.sceneIds) {
    final scene = registry.scenes[sceneId] as Map<String, dynamic>;
    final presentationId = scene['presentation'] as String;
    final presentation =
        registry.presentations[presentationId] as Map<String, dynamic>;
    final androidOwner = _ownerLabel(scene['android']);
    final harmonyOwner = _ownerLabel(scene['harmony']);
    final checkpoint = registry.checkpoints[presentationId];
    final Map<String, dynamic> sceneActions =
        registry.actionsByScene[sceneId] ?? const <String, dynamic>{};
    final supplemental =
        (registry.inventory['supplemental'] as Map<String, dynamic>)[sceneId]
            as List<dynamic>? ??
        const [];
    final gestures = registry.gesturesFor(sceneId, presentationId);

    buffer.writeln('<!-- scene:$sceneId -->');
    buffer.writeln('## `$sceneId` · ${presentation['name']}');
    buffer.writeln();
    buffer.writeln('- 呈现模型：`$presentationId` — ${presentation['behavior']}');
    if (checkpoint is Map<String, dynamic>) {
      final checkpointText = checkpoint.entries
          .map((entry) => '`${entry.key}`=${entry.value}')
          .join('；');
      buffer.writeln('- 呈现检查点：$checkpointText');
    }
    buffer.writeln('- 旧 Android 所有者：$androidOwner');
    buffer.writeln('- 旧鸿蒙所有者：$harmonyOwner');
    buffer.writeln('- Flutter 对应：${_flutterHints[sceneId] ?? '待核对源码入口'}');
    buffer.writeln(
      '- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，'
      '按本场景切换预设状态。',
    );
    buffer.writeln();
    buffer.writeln('### 页面整体');
    buffer.writeln();
    buffer.writeln('- [ ] 页面整体｜实现：待判定｜执行：未执行｜证据：—');
    buffer.writeln('- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈');
    buffer.writeln('- [ ] 状态矩阵：');
    for (final state in _stateMatrix) {
      buffer.writeln('  - [ ] $state（不适用须写原因）');
    }
    buffer.writeln('- [ ] 附加专项：');
    buffer.writeln('  - [ ] 离线 / 慢响应 / 重试');
    buffer.writeln('  - [ ] 杀进程冷重启 / 状态恢复');
    buffer.writeln('  - [ ] 时区 / DST / 跨午夜');
    buffer.writeln('  - [ ] 减少动效 / 动画过程中返回');
    buffer.writeln('  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）');
    buffer.writeln();

    buffer.writeln('### 注册动作');
    buffer.writeln();
    if (sceneActions.isEmpty) {
      buffer.writeln('- 注册表未登记该场景的可操作动作；仍须检查补充交互和可见控件。');
      buffer.writeln();
    } else {
      for (final action in sceneActions.entries) {
        final actionId = action.key;
        final actionValue = action.value as Map<String, dynamic>;
        final label = actionValue['label'] ?? actionValue['name'] ?? '';
        final actionPresentation = actionValue['presentation'] ?? '';
        final status = actionId == 'settings.s3'
            ? '实现：暂缓｜执行：暂缓｜证据：ADR 0005'
            : '实现：待判定｜执行：未执行｜证据：—';
        buffer.writeln('<!-- action:$actionId -->');
        buffer.writeln(
          '- [ ] `$actionId` — $label；呈现：`$actionPresentation`；$status',
        );
      }
      buffer.writeln();
    }

    if (supplemental.isNotEmpty) {
      buffer.writeln('### 补充交互');
      buffer.writeln();
      for (final raw in supplemental) {
        final item = raw as Map<String, dynamic>;
        buffer.writeln('<!-- check:${item['id']} -->');
        buffer.writeln(
          '- [ ] `${item['id']}` — ${item['label']}；'
          '实现：待判定｜执行：未执行｜证据：—',
        );
      }
      buffer.writeln();
    }

    buffer.writeln('### 手势与返回');
    buffer.writeln();
    if (gestures.isEmpty) {
      buffer.writeln('- 本场景无独立页面内手势；仍核对系统入口和返回约定。');
    } else {
      for (final gesture in gestures) {
        buffer.writeln('<!-- gesture:$sceneId:$gesture -->');
        buffer.writeln(
          '- [ ] `${_gestureLabels[gesture] ?? gesture}`；'
          '实现：待判定｜执行：未执行｜证据：—',
        );
      }
    }
    buffer.writeln();
  }

  buffer.writeln('## 跨场景交互观察');
  buffer.writeln();
  for (final example in registry.journeyExamples.entries) {
    final exampleKey = example.key;
    final exampleValue = example.value as Map<String, dynamic>;
    final observations =
        exampleValue['observations'] as List<dynamic>? ?? const [];
    buffer.writeln('### `$exampleKey`');
    buffer.writeln();
    for (var index = 0; index < observations.length; index++) {
      buffer.writeln('<!-- journey:$exampleKey:$index -->');
      buffer.writeln('- [ ] ${observations[index]}；实现：待判定｜执行：未执行｜证据：—');
    }
    buffer.writeln();
  }

  buffer.writeln('## 系统表面与原生能力');
  buffer.writeln();
  final surfaceKey = platform == 'harmonyos' ? 'harmonyos' : platform;
  final surfaceItems =
      (registry.inventory['platformSurfaces']
              as Map<String, dynamic>)[surfaceKey]
          as List<dynamic>? ??
      const [];
  for (final raw in surfaceItems) {
    final item = raw as Map<String, dynamic>;
    buffer.writeln('<!-- surface:${item['id']} -->');
    buffer.writeln(
      '- [ ] `${item['id']}` — ${item['label']}；'
      '实现：待判定｜执行：未执行｜证据：—',
    );
  }
  buffer.writeln();
  return buffer.toString();
}

void _validateReadme(String content, _Registry registry, List<String> errors) {
  for (final id in registry.presentations.keys) {
    _requireExactlyOnce(
      content,
      '<!-- presentation:$id -->',
      'docs/acceptance/README.md',
      errors,
    );
  }
  for (final entry in registry.nativeDestinations.entries) {
    _requireExactlyOnce(
      content,
      '<!-- destination:${entry.key}:${entry.value} -->',
      'docs/acceptance/README.md',
      errors,
    );
  }
  for (final required in const [
    'b8104e03',
    '1.11.0 (59)',
    '726abec0',
    '1.10.0 (58)',
    'emulator-5554',
    'ADR 0005',
  ]) {
    if (!content.contains(required)) {
      errors.add('docs/acceptance/README.md 缺少基线/约束说明：$required');
    }
  }
}

void _validatePlatformDocument({
  required String platform,
  required String path,
  required _DocumentAnalysis analysis,
  required _Registry registry,
  required List<String> errors,
}) {
  _validateExactMarkers(
    seen: analysis.scenes,
    expected: registry.sceneIds.toSet(),
    markerName: 'scene',
    path: path,
    errors: errors,
  );
  _validateExactMarkers(
    seen: analysis.actions,
    expected: registry.actions.keys.toSet(),
    markerName: 'action',
    path: path,
    errors: errors,
  );
  for (final entry in analysis.actionScene.entries) {
    final expectedScene = registry.actions[entry.key]?['scene'];
    if (expectedScene != entry.value) {
      errors.add(
        '$path 动作 `${entry.key}` 位于场景 `${entry.value}`，注册表要求 `$expectedScene`',
      );
    }
  }

  final expectedChecks = registry.supplementalByScene.entries
      .expand(
        (entry) => (entry.value as List<dynamic>).map(
          (raw) => (raw as Map<String, dynamic>)['id'] as String,
        ),
      )
      .toSet();
  _validateExactMarkers(
    seen: analysis.checks,
    expected: expectedChecks,
    markerName: 'check',
    path: path,
    errors: errors,
  );
  for (final entry in analysis.checkScene.entries) {
    final expectedScene = registry.supplementalSceneById[entry.key];
    if (expectedScene != entry.value) {
      errors.add(
        '$path 补充交互 `${entry.key}` 位于场景 `${entry.value}`，清单要求 `$expectedScene`',
      );
    }
  }

  final expectedGestures = <String>{};
  for (final sceneId in registry.sceneIds) {
    final scene = registry.scenes[sceneId] as Map<String, dynamic>;
    for (final gesture in registry.gesturesFor(
      sceneId,
      scene['presentation'] as String,
    )) {
      expectedGestures.add('$sceneId:$gesture');
    }
  }
  _validateExactMarkers(
    seen: analysis.gestures,
    expected: expectedGestures,
    markerName: 'gesture',
    path: path,
    errors: errors,
  );

  final expectedJourneys = registry.journeyKeys;
  _validateExactMarkers(
    seen: analysis.journeys,
    expected: expectedJourneys,
    markerName: 'journey',
    path: path,
    errors: errors,
  );

  final surfaceKey = platform == 'harmonyos' ? 'harmonyos' : platform;
  final expectedSurfaces =
      ((registry.inventory['platformSurfaces']
                      as Map<String, dynamic>)[surfaceKey]
                  as List<dynamic>? ??
              const [])
          .map((raw) => (raw as Map<String, dynamic>)['id'] as String)
          .toSet();
  _validateExactMarkers(
    seen: analysis.surfaces,
    expected: expectedSurfaces,
    markerName: 'surface',
    path: path,
    errors: errors,
  );

  for (final entry in analysis.gestureScene.entries) {
    final expectedScene = entry.key.split(':').first;
    if (entry.value != expectedScene) {
      errors.add(
        '$path 手势 `${entry.key}` 位于场景 `${entry.value}`，应为 `$expectedScene`',
      );
    }
  }

  for (final status in analysis.statuses) {
    if (!_implementationStates.contains(status.implementation)) {
      errors.add('$path:${status.line} 非法实现状态 `${status.implementation}`');
    }
    if (!_executionStates.contains(status.execution)) {
      errors.add('$path:${status.line} 非法执行结果 `${status.execution}`');
    }
    if (status.execution == '通过' && status.implementation != '已实现') {
      errors.add(
        '$path:${status.line} `通过` 只能与 `已实现` 组合，'
        '实际为 `${status.implementation}`',
      );
    }
    if (status.execution == '通过' && !status.checked) {
      errors.add('$path:${status.line} 执行通过但复选框未勾选');
    }
    if (status.checked && status.execution != '通过') {
      errors.add(
        '$path:${status.line} 已勾选但执行结果为 `${status.execution}`，'
        '只有通过项可以勾选',
      );
    }
    if (status.execution == '通过' && !_hasEvidence(status.evidence)) {
      errors.add('$path:${status.line} 执行通过但缺少证据编号');
    }
    if (status.implementation == '暂缓' &&
        !status.evidence.contains('ADR 0005')) {
      errors.add('$path:${status.line} 暂缓项必须引用 ADR 0005');
    }
    if (status.execution == '不适用' &&
        (status.evidence.isEmpty || status.evidence == '—')) {
      errors.add('$path:${status.line} 不适用项必须写原因');
    }
    if (_hasEvidence(status.evidence) &&
        !status.evidence.contains('ADR 0005')) {
      final evidenceIds = _evidenceIds(status.evidence);
      if (evidenceIds.isEmpty) {
        errors.add('$path:${status.line} 证据必须引用已登记的编号');
      }
      for (final id in evidenceIds) {
        if (!analysis.definedEvidenceIds.contains(id)) {
          errors.add('$path:${status.line} 引用了未登记的证据编号 `$id`');
        }
      }
    }
  }

  for (var index = 0; index < analysis.checkedWithoutEvidence.length; index++) {
    final line = analysis.checkedWithoutEvidence[index];
    errors.add('$path 已勾选行缺少证据编号：$line');
  }
}

void _validateExactMarkers({
  required Map<String, int> seen,
  required Set<String> expected,
  required String markerName,
  required String path,
  required List<String> errors,
}) {
  for (final id in expected) {
    final count = seen[id] ?? 0;
    if (count != 1) {
      errors.add('$path `$markerName` 标记 `$id` 出现 $count 次，应为 1 次');
    }
  }
  for (final entry in seen.entries) {
    if (!expected.contains(entry.key)) {
      errors.add('$path 存在未知 `$markerName` 标记 `${entry.key}`');
    } else if (entry.value > 1) {
      errors.add('$path `$markerName` 标记 `${entry.key}` 重复 ${entry.value} 次');
    }
  }
}

void _requireExactlyOnce(
  String content,
  String marker,
  String path,
  List<String> errors,
) {
  final count = marker.allMatches(content).length;
  if (count != 1) {
    errors.add('$path `$marker` 出现 $count 次，应为 1 次');
  }
}

String _summaryBlock(
  String platform,
  _DocumentAnalysis analysis,
  _Registry registry,
) {
  final implementation = <String, int>{
    for (final state in _implementationStates) state: 0,
  };
  final execution = <String, int>{
    for (final state in _executionStates) state: 0,
  };
  for (final status in analysis.statuses) {
    if (implementation.containsKey(status.implementation)) {
      implementation[status.implementation] =
          implementation[status.implementation]! + 1;
    }
    if (execution.containsKey(status.execution)) {
      execution[status.execution] = execution[status.execution]! + 1;
    }
  }
  final surfaceKey = platform == 'harmonyos' ? 'harmonyos' : platform;
  final surfaceCount =
      ((registry.inventory['platformSurfaces']
                      as Map<String, dynamic>)[surfaceKey]
                  as List<dynamic>? ??
              const [])
          .length;
  final buffer = StringBuffer();
  buffer.writeln(
    '> 自动统计：场景 ${analysis.scenes.length}｜注册动作 ${analysis.actions.length}｜'
    '补充交互 ${analysis.checks.length}｜手势 ${analysis.gestures.length}｜'
    '系统表面 $surfaceCount｜跨场景观察 ${analysis.journeys.length}',
  );
  buffer.writeln(
    '> 实现状态：${implementation.entries.map((e) => '${e.key} ${e.value}').join('｜')}',
  );
  buffer.writeln(
    '> 执行结果：${execution.entries.map((e) => '${e.key} ${e.value}').join('｜')}',
  );
  return buffer.toString().trimRight();
}

void _validateSummary(
  String platform,
  String content,
  _DocumentAnalysis analysis,
  List<String> errors,
) {
  final start = content.indexOf('<!-- acceptance-summary:start -->');
  final end = content.indexOf('<!-- acceptance-summary:end -->');
  if (start < 0 || end < 0 || end <= start) {
    errors.add('$platform 文档缺少 acceptance-summary 标记块');
    return;
  }
  final actual = content
      .substring(start + '<!-- acceptance-summary:start -->'.length, end)
      .trim();
  final expected = _summaryBlock(platform, analysis, _Registry.load());
  if (actual != expected) {
    errors.add(
      '$platform 自动统计块与正文不一致；运行 '
      '`dart run tool/check_acceptance_docs.dart --update-summary`',
    );
  }
}

String _replaceSummary(String content, String summary) {
  const startMarker = '<!-- acceptance-summary:start -->';
  const endMarker = '<!-- acceptance-summary:end -->';
  final start = content.indexOf(startMarker);
  final end = content.indexOf(endMarker);
  if (start < 0 || end < 0 || end <= start) return content;
  return '${content.substring(0, start + startMarker.length)}\n'
      '$summary\n'
      '${content.substring(end)}';
}

_DocumentAnalysis _analyzeDocument(String content) {
  final result = _DocumentAnalysis();
  final lines = content.split('\n');
  String? currentScene;
  var inJourneySection = false;
  final markerPattern = RegExp(r'<!--\s*([a-z]+):([^>]+?)\s*-->');
  final statusPattern = RegExp(r'实现：([^｜|\n]+).*?执行：([^｜|\n]+).*?证据：([^\n]+)');
  final evidenceTokenPattern = RegExp(
    r'\bA2?-[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\b',
  );

  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final trimmedLine = line.trimLeft();
    if (trimmedLine.startsWith('|') && !trimmedLine.startsWith('| ---')) {
      final firstCell = trimmedLine.split('|').skip(1).first;
      for (final match in evidenceTokenPattern.allMatches(firstCell)) {
        result.definedEvidenceIds.add(match.group(0)!);
      }
    }
    if (line.trim() == '## 跨场景交互观察') {
      inJourneySection = true;
      currentScene = null;
    } else if (line.startsWith('## ') && inJourneySection) {
      inJourneySection = false;
    }
    for (final match in markerPattern.allMatches(line)) {
      final kind = match.group(1)!;
      final rawValue = match.group(2)!;
      switch (kind) {
        case 'scene':
          result.scenes[rawValue] = (result.scenes[rawValue] ?? 0) + 1;
          currentScene = rawValue;
          inJourneySection = false;
        case 'action':
          result.actions[rawValue] = (result.actions[rawValue] ?? 0) + 1;
          if (currentScene != null) {
            result.actionScene[rawValue] = currentScene;
          }
        case 'check':
          result.checks[rawValue] = (result.checks[rawValue] ?? 0) + 1;
          if (currentScene != null) {
            result.checkScene[rawValue] = currentScene;
          }
        case 'gesture':
          result.gestures[rawValue] = (result.gestures[rawValue] ?? 0) + 1;
          final parts = rawValue.split(':');
          if (parts.length == 2) {
            result.gestureScene[rawValue] = currentScene ?? '';
          }
        case 'journey':
          result.journeys[rawValue] = (result.journeys[rawValue] ?? 0) + 1;
        case 'surface':
          result.surfaces[rawValue] = (result.surfaces[rawValue] ?? 0) + 1;
      }
    }
    final trimmed = line.trimLeft();
    final checked = trimmed.startsWith('- [x]') || trimmed.startsWith('* [x]');
    final statusMatch = statusPattern.firstMatch(line);
    if (statusMatch != null) {
      final status = _StatusRecord(
        line: index + 1,
        checked: checked,
        implementation: statusMatch.group(1)!.trim(),
        execution: statusMatch.group(2)!.trim(),
        evidence: statusMatch.group(3)!.trim(),
      );
      result.statuses.add(status);
    } else if (checked && !line.contains('证据：')) {
      result.checkedWithoutEvidence.add('第 ${index + 1} 行：${line.trim()}');
    }
  }
  return result;
}

Iterable<String> _evidenceIds(String evidence) {
  return RegExp(
    r'\bA2?-[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\b',
  ).allMatches(evidence).map((match) => match.group(0)!);
}

bool _hasEvidence(String evidence) {
  final normalized = evidence.trim();
  return normalized.isNotEmpty &&
      normalized != '—' &&
      normalized != '-' &&
      normalized != '无' &&
      normalized != '待补';
}

String _ownerLabel(dynamic raw) {
  if (raw is! List || raw.isEmpty) return '无';
  return raw.map((item) => item.toString()).join('；');
}

class _StatusRecord {
  const _StatusRecord({
    required this.line,
    required this.checked,
    required this.implementation,
    required this.execution,
    required this.evidence,
  });

  final int line;
  final bool checked;
  final String implementation;
  final String execution;
  final String evidence;
}

class _DocumentAnalysis {
  final scenes = <String, int>{};
  final actions = <String, int>{};
  final actionScene = <String, String>{};
  final checks = <String, int>{};
  final checkScene = <String, String>{};
  final gestures = <String, int>{};
  final gestureScene = <String, String>{};
  final journeys = <String, int>{};
  final surfaces = <String, int>{};
  final statuses = <_StatusRecord>[];
  final checkedWithoutEvidence = <String>[];
  final definedEvidenceIds = <String>{};
}

class _Registry {
  _Registry({
    required this.presentations,
    required this.scenes,
    required this.sceneIds,
    required this.additional,
    required this.actions,
    required this.actionsByScene,
    required this.checkpoints,
    required this.journeyExamples,
    required this.journeyKeys,
    required this.inventory,
    required this.nativeDestinations,
    required this.referencedPresentations,
    required this.unreferencedPresentations,
    required this.supplementalByScene,
    required this.supplementalSceneById,
    required this.supplementalCount,
  });

  factory _Registry.load() {
    final presentationsJson = _loadJson('design/parity/presentations.json');
    final actionsJson = _loadJson('design/parity/actions.json');
    final journeysJson = _loadJson('design/parity/interaction-journeys.json');
    final inventoryJson = _loadJson('design/parity/acceptance-inventory.json');

    final presentations =
        presentationsJson['presentations'] as Map<String, dynamic>;
    final scenes = <String, dynamic>{
      ...(presentationsJson['scenes'] as Map<String, dynamic>),
      ...(presentationsJson['additional'] as Map<String, dynamic>),
    };
    final actions = actionsJson['actions'] as Map<String, dynamic>;
    final actionsByScene = <String, Map<String, dynamic>>{};
    for (final entry in actions.entries) {
      final value = entry.value as Map<String, dynamic>;
      final scene = value['scene'] as String;
      (actionsByScene[scene] ??= {})[entry.key] = value;
    }

    final checkpointMap = journeysJson['checkpoints'] as Map<String, dynamic>;
    final examples = journeysJson['examples'] as Map<String, dynamic>;
    final journeyKeys = <String>{};
    for (final entry in examples.entries) {
      final value = entry.value as Map<String, dynamic>;
      final observations = value['observations'] as List<dynamic>? ?? const [];
      for (var index = 0; index < observations.length; index++) {
        journeyKeys.add('${entry.key}:$index');
      }
    }

    final supplementalByScene =
        (inventoryJson['supplemental'] as Map<String, dynamic>);
    final supplementalSceneById = <String, String>{};
    var supplementalCount = 0;
    for (final entry in supplementalByScene.entries) {
      for (final raw in entry.value as List<dynamic>) {
        final id = (raw as Map<String, dynamic>)['id'] as String;
        if (supplementalSceneById.containsKey(id)) {
          throw StateError('补充交互 ID 重复：$id');
        }
        supplementalSceneById[id] = entry.key;
        supplementalCount++;
      }
    }

    final referenced = <String>{
      for (final scene in scenes.values)
        (scene as Map<String, dynamic>)['presentation'] as String,
      for (final action in actions.values)
        (action as Map<String, dynamic>)['presentation'] as String,
    };
    final unreferenced =
        presentations.keys.toSet().difference(referenced).toList()..sort();

    return _Registry(
      presentations: presentations,
      scenes: scenes,
      sceneIds: scenes.keys.toList(growable: false),
      additional: presentationsJson['additional'] as Map<String, dynamic>,
      actions: actions,
      actionsByScene: actionsByScene,
      checkpoints: checkpointMap,
      journeyExamples: examples,
      journeyKeys: journeyKeys,
      inventory: inventoryJson,
      nativeDestinations:
          presentationsJson['nativeDestinations'] as Map<String, dynamic>,
      referencedPresentations: referenced,
      unreferencedPresentations: unreferenced,
      supplementalByScene: supplementalByScene,
      supplementalSceneById: supplementalSceneById,
      supplementalCount: supplementalCount,
    );
  }

  final Map<String, dynamic> presentations;
  final Map<String, dynamic> scenes;
  final List<String> sceneIds;
  final Map<String, dynamic> additional;
  final Map<String, dynamic> actions;
  final Map<String, Map<String, dynamic>> actionsByScene;
  final Map<String, dynamic> checkpoints;
  final Map<String, dynamic> journeyExamples;
  final Set<String> journeyKeys;
  final Map<String, dynamic> inventory;
  final Map<String, dynamic> nativeDestinations;
  final Set<String> referencedPresentations;
  final List<String> unreferencedPresentations;
  final Map<String, dynamic> supplementalByScene;
  final Map<String, String> supplementalSceneById;
  final int supplementalCount;

  int get journeyObservationCount => journeyKeys.length;

  List<String> gesturesFor(String sceneId, String presentationId) {
    final configured = (inventory['gestures'] as Map<String, dynamic>)[sceneId];
    if (configured is List) {
      return configured.map((item) => item.toString()).toList(growable: false);
    }
    if (presentationId == 'systemWidget' || sceneId == 'controls') {
      return const [];
    }
    return const ['system-back'];
  }
}

Map<String, dynamic> _loadJson(String path) {
  final file = File('$_root/$path');
  if (!file.existsSync()) {
    throw StateError('缺少输入文件：$path');
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    throw StateError('输入不是 JSON 对象：$path');
  }
  return decoded;
}
