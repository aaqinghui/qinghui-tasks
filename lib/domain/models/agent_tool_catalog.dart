// Shared tool catalog mirrored by the embedded runtime.

class AgentToolDefinition {
  const AgentToolDefinition({
    required this.name,
    required this.label,
    required this.description,
    required this.write,
  });

  final String name;
  final String label;
  final String description;
  final bool write;
}

/// Frozen catalog of the 30 agent tools and their read/write contract.
abstract final class AgentToolCatalog {
  static const version = 2;

  static const tools = <AgentToolDefinition>[
    AgentToolDefinition(
      name: 'current_time',
      label: '获取当前时间',
      description: '读取调用时刻的日期、时间、星期和时区。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'metadata_list',
      label: '读取清单与分类',
      description: '读取当前工作区的清单、分类、标签与筛选器。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_list',
      label: '查询任务与日程',
      description: '按日期、清单、分类、状态或关键词查询任务，并合并只读外部日程。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_get',
      label: '读取任务',
      description: '按完整 ID 读取任务或只读外部日程。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_create',
      label: '创建任务',
      description: '创建本地任务并按默认策略保存提醒。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_update',
      label: '修改任务',
      description: '按 expectedVersion 更新任务字段。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_complete',
      label: '完成或恢复任务',
      description: '按 expectedVersion 完成或恢复任务。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_move',
      label: '移动任务',
      description: '按 expectedVersion 移动到另一清单。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_delete',
      label: '删除任务',
      description: '将任务移到最近删除。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_restore',
      label: '恢复任务',
      description: '从最近删除恢复任务。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_purge',
      label: '彻底删除任务',
      description: '彻底删除最近删除中的任务，不可恢复。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_batch_reschedule',
      label: '批量改期',
      description: '一次审批多个任务的日期改期，允许部分成功。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_batch_move',
      label: '批量移动',
      description: '一次审批把多个任务移到同一清单，允许部分成功。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'project_create',
      label: '创建清单',
      description: '创建一个本地清单。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'project_update',
      label: '修改清单',
      description: '按 expectedVersion 修改清单名称、颜色或归档状态。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_create',
      label: '创建分类',
      description: '创建一个任务分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_update',
      label: '修改分类',
      description: '按 expectedVersion 修改分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_delete',
      label: '删除分类',
      description: '删除未被任务引用的分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_create',
      label: '创建标签',
      description: '在清单下创建标签。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_update',
      label: '修改标签',
      description: '按 expectedVersion 修改标签。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_delete',
      label: '删除标签',
      description: '删除标签并移除任务上的引用。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_create',
      label: '创建筛选器',
      description: '保存命名筛选条件。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_update',
      label: '修改筛选器',
      description: '按 expectedVersion 修改筛选器。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_delete',
      label: '删除筛选器',
      description: '删除保存的筛选器。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'matrix_rules_get',
      label: '读取矩阵规则',
      description: '读取当前方案、修订及可编辑条件，保留其他条件。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'matrix_analyze',
      label: '分析矩阵分布',
      description: '只读分析四个象限、例外重叠与失效条件，不发送任务正文。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'matrix_explain',
      label: '解释矩阵归类',
      description: '按所选任务和原始实例日期解释归属。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'matrix_rules_preview',
      label: '试算矩阵变化',
      description: '创建可调整的本机草稿，返回变化与临时引用。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'matrix_rules_update',
      label: '应用矩阵方案',
      description: '按已确认的试算保存矩阵方案，不修改任务。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'matrix_rules_restore',
      label: '恢复矩阵方案',
      description: '经确认切回默认或恢复上一份方案。',
      write: true,
    ),
  ];

  static const names = <String>{
    'current_time',
    'matrix_rules_get',
    'matrix_analyze',
    'matrix_explain',
    'matrix_rules_preview',
    'metadata_list',
    'task_list',
    'task_get',
    'task_create',
    'task_update',
    'task_complete',
    'task_move',
    'task_delete',
    'task_restore',
    'task_purge',
    'task_batch_reschedule',
    'task_batch_move',
    'project_create',
    'project_update',
    'category_create',
    'category_update',
    'category_delete',
    'tag_create',
    'tag_update',
    'tag_delete',
    'filter_create',
    'filter_update',
    'filter_delete',
    'matrix_rules_update',
    'matrix_rules_restore',
  };
  static const writeNames = <String>{
    'task_create',
    'task_update',
    'task_complete',
    'task_move',
    'task_delete',
    'task_restore',
    'task_purge',
    'task_batch_reschedule',
    'task_batch_move',
    'project_create',
    'project_update',
    'category_create',
    'category_update',
    'category_delete',
    'tag_create',
    'tag_update',
    'tag_delete',
    'filter_create',
    'filter_update',
    'filter_delete',
    'matrix_rules_update',
    'matrix_rules_restore',
  };

  static AgentToolDefinition? find(String name) {
    for (final tool in tools) {
      if (tool.name == name) return tool;
    }
    return null;
  }

  static String labelOf(String name) => find(name)?.label ?? name;

  static bool permitted(String name, Set<String> enabled) {
    if (!enabled.contains(name)) return false;
    return switch (name) {
      'matrix_explain' => enabled.contains('task_get'),
      'matrix_analyze' ||
      'matrix_rules_preview' => enabled.contains('task_list'),
      'matrix_rules_update' || 'matrix_rules_restore' => enabled.containsAll({
        'matrix_rules_preview',
        'task_list',
      }),
      _ => true,
    };
  }

  static bool isWrite(String name) => writeNames.contains(name);
}
