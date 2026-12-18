import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/qh_components.dart';

class AssistantPage extends StatelessWidget {
  const AssistantPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        QhPageHeader(title: '清辉助手'),
        Expanded(
          child: QhEmptyState(
            icon: Symbols.auto_awesome_rounded,
            title: '助手正在接入',
            message: '宿主、Pi 运行时会话、工具审批和模型密钥会在助手阶段接入。任务数据仍先经过同一个本地命令层。',
          ),
        ),
      ],
    );
  }
}
