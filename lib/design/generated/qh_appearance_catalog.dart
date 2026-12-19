// GENERATED CODE - DO NOT MODIFY BY HAND.
// Sources: design/layout-v2.json, design/tokens.json

const String qhAppearanceLayoutV2Json = r'''
{
  "version": 2,
  "defaultPreset": "calm",
  "presets": {
    "calm": {
      "title": "leading",
      "nav": "stack",
      "actions": "bottom",
      "menupos": "anchor",
      "options": "chips",
      "month": "centre",
      "matrix": "grid",
      "board": "lanes",
      "search": "tabs",
      "timeline": "regular",
      "divider": "none",
      "dialog": "inline",
      "quick": "wide"
    },
    "compact": {
      "title": "centre",
      "nav": "inline",
      "actions": "top",
      "menupos": "bottom",
      "options": "rows",
      "month": "left",
      "matrix": "sections",
      "board": "sections",
      "search": "inline",
      "timeline": "dense",
      "divider": "inset",
      "dialog": "stack",
      "quick": "inline"
    }
  },
  "roles": {
    "button": "操作按钮",
    "icon": "图标按钮",
    "fab": "悬浮按钮",
    "top": "顶栏",
    "nav": "底栏",
    "heading": "组标题",
    "input": "输入框",
    "segment": "分段选项",
    "chip": "标签与筛选项",
    "check": "复选框",
    "radio": "单选框",
    "toggle": "开关",
    "card": "卡片与分组",
    "row": "任务行与设置行",
    "menu": "下拉菜单",
    "sheet": "底部面板",
    "dialog": "确认弹窗",
    "feedback": "撤销提示",
    "progress": "进度条",
    "empty": "空状态",
    "date": "日期格",
    "time": "时间选择与刻度",
    "event": "日程条",
    "quadrant": "象限面板",
    "column": "看板列",
    "drawer": "侧边栏",
    "widget": "桌面小组件正文",
    "line": "组间分隔"
  },
  "layouts": {
    "title": {
      "label": "页头标题",
      "choices": {
        "leading": "左对齐",
        "centre": "居中"
      }
    },
    "nav": {
      "label": "底栏图文",
      "choices": {
        "stack": "图标在上",
        "inline": "图文并排"
      }
    },
    "actions": {
      "label": "表单主操作",
      "choices": {
        "bottom": "底部",
        "top": "顶部"
      }
    },
    "menupos": {
      "label": "更多操作",
      "choices": {
        "anchor": "跟随三点按钮",
        "bottom": "底部操作表"
      }
    },
    "options": {
      "label": "筛选选项",
      "choices": {
        "chips": "横向标签",
        "rows": "纵向选项"
      }
    },
    "month": {
      "label": "日期对齐与年历列数",
      "choices": {
        "centre": "居中 · 年历三列",
        "left": "左对齐 · 年历两列"
      }
    },
    "matrix": {
      "label": "象限布局",
      "choices": {
        "grid": "两行两列",
        "sections": "纵向四组"
      }
    },
    "board": {
      "label": "看板列",
      "choices": {
        "lanes": "横向并列",
        "sections": "纵向分组"
      }
    },
    "search": {
      "label": "搜索范围",
      "choices": {
        "tabs": "独立一行",
        "inline": "放入搜索栏"
      }
    },
    "timeline": {
      "label": "时间轴刻度",
      "choices": {
        "regular": "标准间隔",
        "dense": "紧凑间隔"
      }
    },
    "divider": {
      "label": "普通行分隔",
      "choices": {
        "none": "用间距分组",
        "inset": "缩进浅细线"
      }
    },
    "dialog": {
      "label": "确认弹窗操作",
      "choices": {
        "inline": "并排",
        "stack": "上下排列"
      }
    },
    "quick": {
      "label": "录入与添加",
      "choices": {
        "wide": "独立一行",
        "inline": "与工具并排"
      }
    }
  },
  "pages": {
    "editor": "任务编辑",
    "work": "普通清单",
    "calendar": "日历",
    "today": "今天",
    "matrix": "矩阵",
    "search": "全局搜索",
    "manage": "清单管理",
    "appearance": "外观设置",
    "inbox": "收集箱",
    "upcoming": "未来七天",
    "plan": "安排今天",
    "review": "每周回顾",
    "templates": "清单模板",
    "archive": "已完成",
    "trash": "最近删除",
    "settings": "设置",
    "sync": "同步与备份",
    "account": "账号与服务器",
    "backup": "S3 与备份",
    "conflict": "同步冲突",
    "external": "订阅与只读日程",
    "drawer": "侧边栏",
    "controls": "控件状态",
    "widget": "桌面小组件",
    "assistant": "助手"
  },
  "scenes": {
    "editor": {
      "label": "任务编辑",
      "page": "editor",
      "slots": {
        "checklist": "待办",
        "schedule": "安排与提醒",
        "tags": "标签及更多属性"
      }
    },
    "today": {
      "label": "今天",
      "page": "today",
      "slots": {
        "group1": "今天",
        "group2": "已完成"
      }
    },
    "work": {
      "label": "普通清单",
      "page": "work",
      "slots": {
        "group1": "今天",
        "group2": "稍后"
      }
    },
    "quick": {
      "label": "快速录入",
      "page": "today",
      "slots": {}
    },
    "search": {
      "label": "全局搜索",
      "page": "search",
      "slots": {
        "group1": "任务",
        "group2": "标签"
      }
    },
    "manage": {
      "label": "清单管理",
      "page": "manage",
      "slots": {
        "group1": "我的清单",
        "group2": "归档"
      }
    },
    "board": {
      "label": "清单看板",
      "page": "work",
      "slots": {}
    },
    "matrix": {
      "label": "四象限",
      "page": "matrix",
      "slots": {}
    },
    "calendar": {
      "label": "日程月历",
      "page": "calendar",
      "slots": {
        "summary": "月历摘要",
        "grid": "日期网格"
      }
    },
    "timeline": {
      "label": "三日时间轴",
      "page": "calendar",
      "slots": {}
    },
    "menu": {
      "label": "清单三点菜单",
      "page": "work",
      "slots": {}
    },
    "todaymenu": {
      "label": "今天的更多操作",
      "page": "today",
      "slots": {}
    },
    "calmenu": {
      "label": "日历三点菜单",
      "page": "calendar",
      "slots": {}
    },
    "caldisplay": {
      "label": "日历二级菜单",
      "page": "calendar",
      "slots": {}
    },
    "filter": {
      "label": "矩阵筛选面板",
      "page": "matrix",
      "slots": {
        "project": "清单",
        "tag": "标签",
        "priority": "优先级"
      }
    },
    "appearance": {
      "label": "外观设置",
      "page": "appearance",
      "slots": {
        "group1": "界面样式",
        "group2": "显示",
        "group3": "高级"
      }
    },
    "inbox": {
      "label": "收集箱",
      "page": "inbox",
      "slots": {
        "open": "待整理",
        "done": "已完成"
      }
    },
    "upcoming": {
      "label": "未来七天",
      "page": "upcoming",
      "slots": {
        "tomorrow": "明天",
        "weekend": "周末"
      }
    },
    "plan": {
      "label": "安排今天",
      "page": "plan",
      "slots": {
        "planned": "已安排",
        "candidates": "候选任务"
      }
    },
    "review": {
      "label": "每周回顾",
      "page": "review",
      "slots": {
        "follow": "本周待跟进",
        "done": "本周已完成"
      }
    },
    "templates": {
      "label": "清单模板",
      "page": "templates",
      "slots": {
        "mine": "我的模板",
        "target": "套用到"
      }
    },
    "archive": {
      "label": "已完成",
      "page": "archive",
      "slots": {
        "current": "本周",
        "previous": "上周"
      }
    },
    "trash": {
      "label": "最近删除",
      "page": "trash",
      "slots": {
        "items": "可还原的任务",
        "dest": "还原位置"
      }
    },
    "settings": {
      "label": "设置",
      "page": "settings",
      "slots": {
        "display": "外观与导航",
        "account": "账号与数据"
      }
    },
    "sync": {
      "label": "同步与备份",
      "page": "sync",
      "slots": {
        "status": "同步状态",
        "providers": "数据来源",
        "recover": "恢复"
      }
    },
    "account": {
      "label": "账号与服务器",
      "page": "account",
      "slots": {
        "account": "当前账号",
        "server": "服务器",
        "sessions": "设备"
      }
    },
    "backup": {
      "label": "S3 与备份",
      "page": "backup",
      "slots": {
        "remote": "备份位置",
        "history": "最近备份"
      }
    },
    "conflict": {
      "label": "同步冲突",
      "page": "conflict",
      "slots": {
        "device": "本机版本",
        "cloud": "云端版本"
      }
    },
    "external": {
      "label": "订阅与只读日程",
      "page": "external",
      "slots": {
        "detail": "日程",
        "subscriptions": "外部订阅"
      }
    },
    "agenda": {
      "label": "日程列表",
      "page": "calendar",
      "slots": {
        "thursday": "所选日期",
        "friday": "后续日程"
      }
    },
    "year": {
      "label": "年历",
      "page": "calendar",
      "slots": {}
    },
    "drawer": {
      "label": "侧边栏",
      "page": "drawer",
      "slots": {
        "views": "任务视图",
        "lists": "我的清单",
        "prefs": "偏好"
      }
    },
    "date": {
      "label": "选择日期",
      "page": "editor",
      "slots": {}
    },
    "time": {
      "label": "选择时间",
      "page": "editor",
      "slots": {}
    },
    "repeat": {
      "label": "重复设置",
      "page": "editor",
      "slots": {}
    },
    "confirm": {
      "label": "删除任务",
      "page": "editor",
      "slots": {}
    },
    "controls": {
      "label": "控件状态",
      "page": "controls",
      "slots": {
        "choices": "选择",
        "feedback": "反馈",
        "input": "输入与状态"
      }
    },
    "widget": {
      "label": "桌面小组件",
      "page": "widget",
      "slots": {
        "tasks": "今天",
        "quick": "快速入口"
      }
    },
    "assistant": {
      "label": "助手",
      "page": "assistant",
      "slots": {
        "top": "顶栏模型菜单与更多菜单",
        "messages": "消息、思考与工具过程",
        "composer": "输入区与思考程度",
        "history": "会话历史整屏页",
        "settings": "助手设置整屏页",
        "providers": "用户已添加的提供商整屏页",
        "providerAdd": "添加提供商底部面板",
        "prompts": "自定义提示词整屏页",
        "systemPrompt": "自定义系统提示词整屏页",
        "tools": "工具管理整屏页",
        "approval": "写工具审批面板"
      }
    }
  },
  "presetOrders": {
    "compact": {
      "editor": [
        "schedule",
        "checklist",
        "tags"
      ]
    }
  },
  "example": {
    "version": 2,
    "preset": "calm",
    "style": {
      "rhythm": "regular"
    },
    "components": {
      "button": {
        "radius": 8
      }
    },
    "pages": {
      "editor": {
        "layout": {
          "actions": "top"
        },
        "components": {
          "button": {
            "radius": 20
          }
        },
        "orders": {
          "editor": [
            "schedule",
            "checklist",
            "tags"
          ]
        }
      }
    }
  }
}
''';

const int qhAppearanceCompactRadiusReduction = 4;

const Map<String, int> qhAppearanceRoleRadius = {
  'button': 12,
  'icon': 12,
  'fab': 18,
  'top': 0,
  'nav': 12,
  'heading': 0,
  'input': 12,
  'segment': 12,
  'chip': 10,
  'check': 7,
  'radio': 10,
  'toggle': 16,
  'card': 14,
  'row': 8,
  'menu': 16,
  'sheet': 22,
  'dialog': 20,
  'feedback': 10,
  'progress': 4,
  'empty': 10,
  'date': 8,
  'time': 10,
  'event': 5,
  'quadrant': 14,
  'column': 14,
  'drawer': 12,
  'widget': 16,
  'line': 2,
};

const Map<String, int> qhAppearanceRhythmGap = {
  'compact': 6,
  'regular': 10,
  'roomy': 14,
};
