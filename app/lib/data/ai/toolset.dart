/// AI 工具集：Function Calling 的 schema 定义与本地执行。
///
/// 工具直接读写本地 SQLite，不依赖网络；模型只负责把自然语言转成结构化参数。
/// 覆盖 App 全部功能：收支/转账、账户、分类、预算、体重/围度/运动、学习、身高。
library;

import 'dart:convert';

import '../../core/period.dart';
import '../../core/theme.dart';
import '../../core/utils.dart';
import '../db/database.dart';
import '../finance_assets.dart';
import '../finance_history.dart';
import '../finance_repository.dart';
import '../finance_stats.dart';
import '../health_repository.dart';
import '../health_stats.dart';
import '../recycle_bin_repository.dart';
import '../settings_repository.dart';
import '../study/builtin_wordbooks.dart';
import '../study_repository.dart';
import '../study_stats.dart';
import 'ai_client.dart';

/// OpenAI 兼容的工具定义。
const aiToolSpecs = <Map<String, dynamic>>[
  // ============================================================ 财务
  {
    'type': 'function',
    'function': {
      'name': 'create_transaction',
      'description': '记录一笔收入或支出。用户说“午饭花了 30”“工资到账 8000，存进储蓄卡”时调用。',
      'parameters': {
        'type': 'object',
        'properties': {
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '收入还是支出',
          },
          'amount': {'type': 'number', 'description': '金额，单位：元'},
          'category': {
            'type': 'string',
            'description': '分类名，例如 餐饮 / 交通 / 购物 / 工资；不存在会自动创建',
          },
          'account': {
            'type': 'string',
            'description': '账户名或银行卡后四位，例如 微信 / 支付宝 / 尾号四位；省略用默认账户',
          },
          'payee': {'type': 'string', 'description': '商户或对方'},
          'note': {'type': 'string', 'description': '备注，可选'},
          'occurred_at': {
            'type': 'string',
            'description': '发生时间 ISO8601；不确定则省略，默认当前时间',
          },
        },
        'required': ['kind', 'amount'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_transfer',
      'description': '账户间转账/划转，例如“从微信转 500 到储蓄卡”。不产生收支。',
      'parameters': {
        'type': 'object',
        'properties': {
          'amount': {'type': 'number', 'description': '转账金额，单位：元'},
          'from_account': {'type': 'string', 'description': '转出账户名或卡号后四位'},
          'to_account': {'type': 'string', 'description': '转入账户名或卡号后四位'},
          'occurred_at': {
            'type': 'string',
            'description': '发生时间 ISO8601；省略默认当前时间',
          },
        },
        'required': ['amount', 'from_account', 'to_account'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_expense',
      'description': '查询某段时间的收支合计与分类占比，用于回答“我这个月花了多少”“这周收支”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year'],
            'description': '统计周期，默认 month',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD；省略表示今天'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'list_accounts',
      'description': '列出全部账户及实时余额、总资产。回答“我有哪些账户”“总资产多少”“储蓄卡余额”时调用。',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_account',
      'description': '新建一个账户（钱包/银行卡/投资账户），例如“帮我建一张储蓄卡”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '账户名称，例如 银行名称 / 现金钱包'},
          'type': {
            'type': 'string',
            'enum': [
              'cash',
              'debit_card',
              'virtual',
              'receivable',
              'stock',
              'fund',
              'wealth',
              'credit_card',
              'short_loan',
              'long_loan',
            ],
            'description': '账户类型：现金/储蓄卡/虚拟账户/债权/股票/基金/理财/信用卡/短期信贷/长期借贷',
          },
          'initial_balance_yuan': {
            'type': 'number',
            'description': '初始余额（元），默认 0',
          },
          'card_last4': {'type': 'string', 'description': '银行卡后四位，可选'},
          'card_first4': {'type': 'string', 'description': '银行卡前四位，可选'},
        },
        'required': ['name', 'type'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_account',
      'description':
          '删除一个账户（移入回收站，可在回收站恢复）。用户说“把某个银行账户删掉”“不要花呗这个账户了”时调用；'
          '删除前先用 list_accounts 确认账户名，账户名不明确时不要猜。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '要删除的账户名称或银行卡后四位'},
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'list_categories',
      'description': '列出收支分类；不确定用户说的分类是否存在时先查一下。',
      'parameters': {
        'type': 'object',
        'properties': {
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '只看收入或支出分类；省略返回全部',
          },
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'set_budget',
      'description':
          '设置某月预算：不传分类是总预算，传分类名是分类预算；同月同分类重复设置会覆盖。例如“这个月预算3000”“餐饮预算800”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'amount_yuan': {'type': 'number', 'description': '预算金额（元）'},
          'month': {'type': 'string', 'description': '月份 YYYY-MM，省略表示当前月'},
          'category': {'type': 'string', 'description': '支出分类名；省略表示总预算'},
        },
        'required': ['amount_yuan'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_budget',
      'description': '查询某月预算与已花金额、剩余额度。回答“预算还剩多少”“这个月有没有超支”时调用。',
      'parameters': {
        'type': 'object',
        'properties': {
          'month': {'type': 'string', 'description': '月份 YYYY-MM，省略表示当前月'},
        },
        'required': <String>[],
      },
    },
  },
  // ------------------------------------------------------ 财务 · 明细与编辑
  {
    'type': 'function',
    'function': {
      'name': 'query_transactions',
      'description':
          '查询流水明细：返回每笔的时间、类型、金额、分类、账户、商户、备注和 id。'
          '用于「昨天买了什么」「这个月餐饮有哪些」「最近几笔」，'
          '也是修改或删除流水之前拿 id 的方式；只要合计金额时用 query_expense。',
      'parameters': {
        'type': 'object',
        'properties': {
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year'],
            'description': '时间范围，默认 month',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD；省略表示今天'},
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense', 'transfer', 'all'],
            'description': '只看某类流水，默认全部',
          },
          'category': {'type': 'string', 'description': '分类名，可选'},
          'account': {'type': 'string', 'description': '账户名或银行卡后四位，可选'},
          'keyword': {'type': 'string', 'description': '商户或备注关键词，可选'},
          'limit': {'type': 'integer', 'description': '最多返回几条，默认 20'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_transaction',
      'description':
          '修改一笔已有流水（金额、分类、账户、商户、备注、时间、收支方向）。'
          'id 可省略，省略时改符合条件的最近一笔；转账流水只支持改金额、备注和时间。',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': '流水 id，来自 query_transactions',
          },
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '把收入改成支出或反过来',
          },
          'amount': {'type': 'number', 'description': '新金额（元）'},
          'category': {'type': 'string', 'description': '新分类名，不存在会自动创建'},
          'account': {'type': 'string', 'description': '新账户名或卡号后四位'},
          'payee': {'type': 'string', 'description': '新商户；传空字符串表示清空'},
          'note': {'type': 'string', 'description': '新备注；传空字符串表示清空'},
          'occurred_at': {'type': 'string', 'description': '新的发生时间 ISO8601'},
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year', 'all'],
            'description': '不带 id 时用于定位最近一笔的时间范围，默认 all',
          },
          'keyword': {'type': 'string', 'description': '不带 id 时按商户/备注定位'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_transaction',
      'description':
          '删除一笔流水（移入回收站，可恢复）。'
          'id 可省略，省略时删符合条件的最近一笔；用户说法模糊时先 query_transactions 确认，不要批量乱删。',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': '流水 id，来自 query_transactions',
          },
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense', 'transfer'],
            'description': '不带 id 时只删这个类型的最近一笔',
          },
          'keyword': {'type': 'string', 'description': '不带 id 时按商户/备注定位'},
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year', 'all'],
            'description': '不带 id 时的时间范围，默认 all',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_account',
      'description':
          '修改账户：改名、改类型、改初始余额/欠款、改卡号。用当前账户名或卡号后四位定位；'
          '改完余额口径会跟着变，回复里说明改了什么。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '要修改的账户名或卡号后四位'},
          'new_name': {'type': 'string', 'description': '新的账户名称，可选'},
          'type': {
            'type': 'string',
            'enum': [
              'cash',
              'debit_card',
              'virtual',
              'receivable',
              'stock',
              'fund',
              'wealth',
              'credit_card',
              'short_loan',
              'long_loan',
            ],
            'description': '新的账户类型，可选',
          },
          'initial_balance_yuan': {
            'type': 'number',
            'description': '新的初始余额/初始欠款/初始本金（元）',
          },
          'card_first4': {'type': 'string', 'description': '银行卡前四位'},
          'card_last4': {'type': 'string', 'description': '银行卡后四位'},
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'set_investment_value',
      'description':
          '更新投资类账户（股票/基金/理财）的当前市值，自动重算盈亏。'
          '用户说「我的基金现在值 12000」「股票跌到 8000 了」时调用，不要用记账的方式改市值。',
      'parameters': {
        'type': 'object',
        'properties': {
          'account': {'type': 'string', 'description': '投资账户名'},
          'value_yuan': {'type': 'number', 'description': '当前市值（元）'},
        },
        'required': ['account', 'value_yuan'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_category',
      'description': '新建收支分类，例如「加一个宠物分类」。记账时也会自动建分类，需要提前建好时用它。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '分类名称'},
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '收入分类还是支出分类，默认 expense',
          },
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_category',
      'description':
          '删除收支分类（移入回收站）。分类下的历史流水会保留，但显示为未分类；'
          '同名分类在两个方向都存在时用 kind 指定。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '分类名称'},
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '限定收入或支出分类，可选',
          },
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_category',
      'description': '给分类改名，例如「把餐饮改名成吃饭」。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '当前分类名称'},
          'new_name': {'type': 'string', 'description': '新的分类名称'},
          'kind': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': '同名分类在两个方向都存在时用 kind 指定',
          },
        },
        'required': ['name', 'new_name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_budget',
      'description': '删除某月预算：不传分类删总预算，传分类名删该分类预算。',
      'parameters': {
        'type': 'object',
        'properties': {
          'month': {'type': 'string', 'description': '月份 YYYY-MM，省略表示当前月'},
          'category': {'type': 'string', 'description': '支出分类名；省略表示总预算'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_asset_history',
      'description':
          '查询净资产历史：按周/月/年回溯每个周期末的净资产与环比变动，'
          '用于「我今年资产怎么变的」「净资产比上月多了多少」。',
      'parameters': {
        'type': 'object',
        'properties': {
          'period': {
            'type': 'string',
            'enum': ['week', 'month', 'year'],
            'description': '统计周期，默认 month',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD；省略表示今天'},
        },
        'required': <String>[],
      },
    },
  },
  // ============================================================ 健康
  {
    'type': 'function',
    'function': {
      'name': 'create_weight_record',
      'description': '记录体重（可带体脂率），例如“体重 60，体脂 18%”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'weight_kg': {'type': 'number', 'description': '体重，单位公斤'},
          'body_fat_pct': {'type': 'number', 'description': '体脂率百分比，可选'},
          'measured_at': {
            'type': 'string',
            'description': '测量时间 ISO8601；省略默认当前时间',
          },
        },
        'required': ['weight_kg'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_measure_record',
      'description': '记录身体围度，例如“腰围 80”“胸围 95”。单位厘米。',
      'parameters': {
        'type': 'object',
        'properties': {
          'part': {
            'type': 'string',
            'description': '部位：胸围 / 腰围 / 臀围 / 臂围 / 大腿 / 小腿 / 颈围，也支持自定义部位',
          },
          'value_cm': {'type': 'number', 'description': '围度数值，单位厘米'},
          'measured_at': {
            'type': 'string',
            'description': '测量时间 ISO8601；省略默认当前时间',
          },
        },
        'required': ['part', 'value_cm'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_workout_record',
      'description': '记录一次运动，例如“跑步 30 分钟 5 公里”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'description': '运动类型：跑步 / 快走 / 骑行 / 游泳 / 力量 / 其他',
          },
          'minutes': {'type': 'integer', 'description': '时长，单位分钟'},
          'distance_km': {'type': 'number', 'description': '距离，单位公里，可选'},
          'calories': {'type': 'integer', 'description': '消耗，单位千卡，可选'},
          'started_at': {
            'type': 'string',
            'description': '开始时间 ISO8601；省略默认当前时间。用户说“昨天”时按昨天填写',
          },
        },
        'required': ['type', 'minutes'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_health',
      'description': '查询一段时间的健康汇总：体重（最新/最高/最低/变化、体脂、BMI）、各部位最新围度、运动次数与总时长。',
      'parameters': {
        'type': 'object',
        'properties': {
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year'],
            'description': '统计周期，默认 month',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD；省略表示今天'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'set_height',
      'description': '设置用户身高（厘米），用于计算 BMI。用户说“我身高 175”时调用。',
      'parameters': {
        'type': 'object',
        'properties': {
          'height_cm': {'type': 'integer', 'description': '身高，单位厘米'},
        },
        'required': ['height_cm'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_health_records',
      'description':
          '查询体重 / 围度 / 运动的明细记录（含 id、时间与数值），'
          '用于「最近的体重记录」「上周运动了哪些」；修改或删除某条记录前先用它拿 id。',
      'parameters': {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['weight', 'measure', 'workout'],
            'description': '记录类型',
          },
          'period': {
            'type': 'string',
            'enum': ['day', 'week', 'month', 'year'],
            'description': '时间范围，默认 month',
          },
          'anchor': {'type': 'string', 'description': '基准日期 YYYY-MM-DD；省略表示今天'},
          'part': {'type': 'string', 'description': '围度只看某个部位时填写，例如 腰围'},
          'limit': {'type': 'integer', 'description': '最多返回几条，默认 20'},
        },
        'required': ['type'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_health_record',
      'description':
          '修改一条健康记录：体重（体重/体脂/时间）、围度（部位/数值/时间）、'
          '运动（类型/时长/距离/消耗/时间）。id 省略时改该类型最近一条。',
      'parameters': {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['weight', 'measure', 'workout'],
            'description': '要改的记录类型',
          },
          'id': {
            'type': 'string',
            'description': '记录 id，来自 query_health_records；省略表示最近一条',
          },
          'weight_kg': {'type': 'number', 'description': '体重（公斤）'},
          'body_fat_pct': {'type': 'number', 'description': '体脂率（%）'},
          'part': {'type': 'string', 'description': '围度部位'},
          'value_cm': {'type': 'number', 'description': '围度数值（厘米）'},
          'workout_type': {
            'type': 'string',
            'description': '运动类型，例如 跑步 / 骑行 / 力量',
          },
          'minutes': {'type': 'integer', 'description': '运动时长（分钟）'},
          'distance_km': {'type': 'number', 'description': '运动距离（公里）'},
          'calories': {'type': 'integer', 'description': '消耗（千卡）'},
          'occurred_at': {'type': 'string', 'description': '新的记录时间 ISO8601'},
        },
        'required': ['type'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_health_record',
      'description':
          '删除一条健康记录（移入回收站）。id 省略时删除该类型最近一条；'
          '用户指代不清时先 query_health_records 确认。',
      'parameters': {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['weight', 'measure', 'workout'],
            'description': '记录类型',
          },
          'id': {
            'type': 'string',
            'description': '记录 id，来自 query_health_records；省略表示最近一条',
          },
          'part': {'type': 'string', 'description': '删围度记录时限定部位，例如 腰围'},
        },
        'required': ['type'],
      },
    },
  },
  // ============================================================ 学习
  {
    'type': 'function',
    'function': {
      'name': 'query_study',
      'description': '查询学习情况：今日待复习数、待学新词数、今日已学、最近 30 天学习量与正确率、词库列表。',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'add_study_word',
      'description': '往词库里添加一个单词（可带释义和例句），例如“把 apple 加到我的词库，释义是苹果”。',
      'parameters': {
        'type': 'object',
        'properties': {
          'spelling': {'type': 'string', 'description': '单词拼写'},
          'meanings': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': '中文释义列表，可选',
          },
          'examples': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': '例句列表，可选',
          },
          'wordbook': {
            'type': 'string',
            'description': '词库名；省略用内置四级词库，词库不存在会新建',
          },
        },
        'required': ['spelling'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'query_study_words',
      'description':
          '查询词库里的单词（含 id、拼写、释义），可按词库过滤或按拼写搜索；'
          '修改或删除单词前先用它拿 id。',
      'parameters': {
        'type': 'object',
        'properties': {
          'wordbook': {'type': 'string', 'description': '只看某个词库，可选'},
          'keyword': {'type': 'string', 'description': '按拼写或释义搜索，可选'},
          'limit': {'type': 'integer', 'description': '最多返回几条，默认 20'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_study_word',
      'description': '修改单词的释义或例句（按 id 定位，也可以用「词库 + 拼写」定位）。',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'string', 'description': '单词 id，来自 query_study_words'},
          'spelling': {'type': 'string', 'description': '单词拼写（没有 id 时用）'},
          'wordbook': {'type': 'string', 'description': '词库名（没有 id 时用）'},
          'meanings': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': '新的中文释义列表',
          },
          'examples': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': '新的例句列表',
          },
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_study_word',
      'description': '从词库删除一个单词（移入回收站）。',
      'parameters': {
        'type': 'object',
        'properties': {
          'spelling': {'type': 'string', 'description': '单词拼写'},
          'wordbook': {'type': 'string', 'description': '词库名；省略时在全部词库中查找'},
        },
        'required': ['spelling'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'create_wordbook',
      'description': '新建一个自建词库，例如「帮我建一个考研核心词词库」。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '词库名称'},
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_wordbook',
      'description': '删除一个词库（连带其中的单词一起移入回收站）。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '词库名称'},
        },
        'required': ['name'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'start_study_timer',
      'description': '开始学习计时（与学习页的计时按钮等价）；已经在计时时不会重复开始。',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'stop_study_timer',
      'description': '结束学习计时并落库本次时长；没有进行中的计时时返回提示。',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    },
  },
  // ============================================================ 综合
  {
    'type': 'function',
    'function': {
      'name': 'get_overview',
      'description': '获取最近 30 天的财务、预算、账户资产、健康、学习综合概览，用于做总结或给建议。',
      'parameters': {'type': 'object', 'properties': <String, dynamic>{}},
    },
  },
  // ============================================================ 回收站与设置
  {
    'type': 'function',
    'function': {
      'name': 'list_recycle_bin',
      'description':
          '列出回收站里最近删除的内容（流水、账户、分类、预算、健康记录、单词、词库），'
          '用于「我刚才删了什么」「把删掉的午饭恢复回来」；恢复前先用它拿 id。',
      'parameters': {
        'type': 'object',
        'properties': {
          'kind': {
            'type': 'string',
            'enum': [
              'transaction',
              'account',
              'category',
              'budget',
              'weight',
              'measure',
              'workout',
              'word',
              'wordbook',
              'all',
            ],
            'description': '只看某一类，默认全部',
          },
          'limit': {'type': 'integer', 'description': '最多返回几条，默认 20'},
        },
        'required': <String>[],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'restore_recycle_item',
      'description': '把回收站里的一条内容恢复回来（kind + id 来自 list_recycle_bin）。',
      'parameters': {
        'type': 'object',
        'properties': {
          'kind': {
            'type': 'string',
            'enum': [
              'transaction',
              'account',
              'category',
              'budget',
              'weight',
              'measure',
              'workout',
              'word',
              'wordbook',
            ],
            'description': '内容类型',
          },
          'id': {'type': 'string', 'description': '回收站条目的 id'},
        },
        'required': ['kind', 'id'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'set_theme_accent',
      'description': '切换主题色：晨绿 / 海蓝 / 靛紫 / 暖橙 / 玫红 / 青碧。用户说「换成海蓝主题」时调用。',
      'parameters': {
        'type': 'object',
        'properties': {
          'accent': {
            'type': 'string',
            'enum': ['green', 'blue', 'purple', 'orange', 'rose', 'teal'],
            'description': '主题色：green 晨绿 / blue 海蓝 / purple 靛紫 / orange 暖橙 / rose 玫红 / teal 青碧',
          },
        },
        'required': ['accent'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'rename_assistant',
      'description': '给助手自己改名，例如「以后你就叫小夕」。',
      'parameters': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string', 'description': '新名字，最多 12 个字'},
        },
        'required': ['name'],
      },
    },
  },
];

/// 工具执行所需的上下文。
class ToolContext {
  const ToolContext({
    required this.finance,
    required this.health,
    required this.study,
    required this.settings,
    required this.recycleBin,
    this.defaultAccountId,
  });

  final FinanceRepository finance;
  final HealthRepository health;
  final StudyRepository study;
  final SettingsRepository settings;
  final RecycleBinRepository recycleBin;
  final String? defaultAccountId;
}

/// 执行一次工具调用，返回给模型阅读的 JSON 字符串。
Future<String> runTool(ToolCall call, ToolContext context) async {
  try {
    return switch (call.name) {
      'create_transaction' => await _createTransaction(call.arguments, context),
      'create_transfer' => await _createTransfer(call.arguments, context),
      'query_expense' => await _queryExpense(call.arguments, context),
      'list_accounts' => await _listAccounts(context),
      'create_account' => await _createAccount(call.arguments, context),
      'delete_account' => await _deleteAccount(call.arguments, context),
      'update_account' => await _updateAccount(call.arguments, context),
      'set_investment_value' => await _setInvestmentValue(
        call.arguments,
        context,
      ),
      'list_categories' => await _listCategories(call.arguments, context),
      'create_category' => await _createCategory(call.arguments, context),
      'update_category' => await _updateCategory(call.arguments, context),
      'delete_category' => await _deleteCategory(call.arguments, context),
      'set_budget' => await _setBudget(call.arguments, context),
      'query_budget' => await _queryBudget(call.arguments, context),
      'delete_budget' => await _deleteBudget(call.arguments, context),
      'query_transactions' => await _queryTransactions(call.arguments, context),
      'update_transaction' => await _updateTransaction(call.arguments, context),
      'delete_transaction' => await _deleteTransaction(call.arguments, context),
      'query_asset_history' => await _queryAssetHistory(
        call.arguments,
        context,
      ),
      'create_weight_record' => await _createWeight(call.arguments, context),
      'create_measure_record' => await _createMeasure(call.arguments, context),
      'create_workout_record' => await _createWorkout(call.arguments, context),
      'query_health' => await _queryHealth(call.arguments, context),
      'query_health_records' => await _queryHealthRecords(
        call.arguments,
        context,
      ),
      'update_health_record' => await _updateHealthRecord(
        call.arguments,
        context,
      ),
      'delete_health_record' => await _deleteHealthRecord(
        call.arguments,
        context,
      ),
      'set_height' => await _setHeight(call.arguments, context),
      'query_study' => await _queryStudy(context),
      'add_study_word' => await _addStudyWord(call.arguments, context),
      'query_study_words' => await _queryStudyWords(call.arguments, context),
      'update_study_word' => await _updateStudyWord(call.arguments, context),
      'delete_study_word' => await _deleteStudyWord(call.arguments, context),
      'create_wordbook' => await _createWordbook(call.arguments, context),
      'delete_wordbook' => await _deleteWordbook(call.arguments, context),
      'start_study_timer' => await _startStudyTimer(context),
      'stop_study_timer' => await _stopStudyTimer(context),
      'list_recycle_bin' => await _listRecycleBin(call.arguments, context),
      'restore_recycle_item' => await _restoreRecycleItem(
        call.arguments,
        context,
      ),
      'set_theme_accent' => await _setThemeAccent(call.arguments, context),
      'rename_assistant' => await _renameAssistant(call.arguments, context),
      'get_overview' => await _overview(context),
      _ => _fail('未知工具：${call.name}'),
    };
  } catch (error) {
    return _fail('工具执行失败：$error');
  }
}

String _fail(String message) => jsonEncode({'ok': false, 'error': message});

String _ok(Map<String, dynamic> payload) =>
    jsonEncode({'ok': true, ...payload});

// ================================================================ 财务

Future<String> _createTransaction(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final kind = args['kind'] == 'income' ? TxnKind.income : TxnKind.expense;
  final yuan = _asDouble(args['amount']) ?? 0;
  if (yuan <= 0) return _fail('金额必须大于 0');

  final amount = (yuan * 100).round();
  final categoryName = (args['category'] as String?)?.trim();
  final payee = (args['payee'] as String?)?.trim();
  final note = (args['note'] as String?)?.trim();
  final accountRef = (args['account'] as String?)?.trim();

  final accounts = await context.finance.accountsOnce();
  final account =
      await _resolveAccount(accountRef, accounts) ??
      accounts
          .where((item) => item.id == context.defaultAccountId)
          .cast<Account?>()
          .firstWhere((_) => true, orElse: () => null);

  if ((accountRef?.isNotEmpty ?? false) && account == null) {
    return _fail('没有找到账户「$accountRef」，可以先调用 list_accounts 确认账户名');
  }

  await context.finance.saveTransaction(
    kind: kind,
    amount: amount,
    occurredAt: _parseMoment(args['occurred_at']),
    categoryId: await _resolveCategory(context, categoryName, kind),
    accountId: account?.id,
    payee: (payee == null || payee.isEmpty) ? null : payee,
    note: (note == null || note.isEmpty) ? null : note,
    source: TxnSource.ai,
  );

  return _ok({
    'summary':
        '已记账：${kind.label} ¥${formatCents(amount)}'
        '${categoryName == null || categoryName.isEmpty ? '' : ' · $categoryName'}'
        '${account == null ? '' : ' · ${account.name}'}',
  });
}

Future<String> _createTransfer(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final yuan = _asDouble(args['amount']) ?? 0;
  if (yuan <= 0) return _fail('转账金额必须大于 0');

  final accounts = await context.finance.accountsOnce();
  final from = await _resolveAccount(args['from_account'] as String?, accounts);
  final to = await _resolveAccount(args['to_account'] as String?, accounts);
  if (from == null) {
    return _fail('没有找到转出账户，可以先调用 list_accounts 确认');
  }
  if (to == null) {
    return _fail('没有找到转入账户，可以先调用 list_accounts 确认');
  }
  if (from.id == to.id) return _fail('转出和转入账户不能相同');

  final amount = (yuan * 100).round();
  await context.finance.saveTransaction(
    kind: TxnKind.transfer,
    amount: amount,
    occurredAt: _parseMoment(args['occurred_at']),
    accountId: from.id,
    toAccountId: to.id,
    note: '转入：${to.name}',
    source: TxnSource.ai,
  );

  return _ok({
    'summary': '已转账：¥${formatCents(amount)}，${from.name} → ${to.name}',
  });
}

Future<String> _queryExpense(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, period) = _periodRange(args);

  final entries = await context.finance.entriesInRange(start, end);
  final summary = summarize(entries);
  final items = breakdownByCategory(entries, TxnKind.expense);
  final names = await context.finance.categoryNameMap();

  return _ok({
    'period': period,
    'start': formatDate(start),
    'end': formatDate(end),
    'income_yuan': summary.income / 100,
    'expense_yuan': summary.expense / 100,
    'net_yuan': summary.net / 100,
    'count': summary.count,
    'top_expense_categories': [
      for (final item in items.take(5))
        {
          'name': names[item.categoryId] ?? '未分类',
          'amount_yuan': item.amount / 100,
          'ratio': double.parse(item.ratio.toStringAsFixed(4)),
        },
    ],
  });
}

Future<String> _listAccounts(ToolContext context) async {
  final accounts = await context.finance.accountsOnce();
  final summary = await context.finance.assetSummaryOnce();

  final items = <Map<String, dynamic>>[];
  for (final account in accounts) {
    final balance = summary.accounts[account.id];
    items.add({
      'name': account.name,
      'type': account.type.label,
      'card_last4': account.cardLast4,
      'class': account.type.accountClass.label,
      'initial_balance_yuan': account.balanceInit / 100,
      'balance_yuan': (balance?.value ?? 0) / 100,
      if (account.type.accountClass == AccountClass.investment) ...{
        'principal_yuan': (balance?.principal ?? 0) / 100,
        'profit_yuan': (balance?.profit ?? 0) / 100,
      },
    });
  }

  return _ok({
    'total_assets_yuan': summary.totalAssets / 100,
    'total_liabilities_yuan': summary.liabilityTotal / 100,
    'net_worth_yuan': summary.netWorth / 100,
    'investment_profit_yuan': summary.investmentProfit / 100,
    'accounts': items,
  });
}

Future<String> _createAccount(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少账户名称');

  final type = _accountTypeOf(args['type']);
  if (type == null) return _fail('账户类型不合法');

  final existing = await context.finance.accountsOnce();
  final duplicated = existing.any(
    (item) => item.name.toLowerCase() == name.toLowerCase(),
  );
  if (duplicated) return _fail('已存在同名账户「$name」');

  final initYuan = _asDouble(args['initial_balance_yuan']) ?? 0;
  var initCents = (initYuan * 100).round();
  if (type.accountClass == AccountClass.liability) initCents = initCents.abs();
  final last4 = _digits(args['card_last4'] as String?, length: 4);
  final first4 = _digits(args['card_first4'] as String?, length: 4);
  final sort = existing.isEmpty
      ? 0
      : existing.map((item) => item.sort).reduce((a, b) => a > b ? a : b) + 1;

  final id = await context.finance.saveAccount(
    name: name,
    type: type,
    balanceInit: initCents,
    cardFirst4: first4,
    cardLast4: last4,
    sort: sort,
  );

  final amountLabel = type.accountClass == AccountClass.liability
      ? '当前欠款'
      : type.accountClass == AccountClass.investment
      ? '初始本金'
      : '初始余额';
  return _ok({
    'summary':
        '已创建${type.label}账户「$name」'
        '${initCents == 0 ? '' : '，$amountLabel ¥${formatCents(initCents)}'}',
    'account_id': id,
  });
}

Future<String> _deleteAccount(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少要删除的账户名称');

  final accounts = await context.finance.accountsOnce();
  final account = await _resolveAccount(name, accounts);
  if (account == null) {
    return _fail('没有找到账户「$name」，可以先调用 list_accounts 确认账户名');
  }

  await context.finance.deleteAccount(account.id);
  return _ok({
    'summary': '已删除账户「${account.name}」，可在回收站恢复',
    'account_id': account.id,
  });
}

Future<String> _listCategories(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final kind = switch (args['kind']) {
    'income' => TxnKind.income,
    'expense' => TxnKind.expense,
    _ => null,
  };
  final categories = await context.finance.categoriesOnce(kind: kind);
  return _ok({
    'categories': [
      for (final category in categories)
        {'name': category.name, 'kind': category.kind.label},
    ],
  });
}

Future<String> _setBudget(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final yuan = _asDouble(args['amount_yuan']) ?? 0;
  if (yuan <= 0) return _fail('预算金额必须大于 0');

  final month = (args['month'] as String?)?.trim() ?? _currentMonth();
  if (!_isMonth(month)) return _fail('月份格式应为 YYYY-MM');

  final categoryName = (args['category'] as String?)?.trim();
  String? categoryId;
  if (categoryName != null && categoryName.isNotEmpty) {
    categoryId = await _resolveCategory(context, categoryName, TxnKind.expense);
  }

  final budgets = await context.finance.budgetsForPeriod(month);
  final existing = budgets
      .where((item) => item.categoryId == categoryId)
      .cast<Budget?>()
      .firstWhere((_) => true, orElse: () => null);

  final amount = (yuan * 100).round();
  await context.finance.saveBudget(
    id: existing?.id,
    period: month,
    categoryId: categoryId,
    amount: amount,
  );

  final target = categoryId == null ? '总预算' : '「$categoryName」预算';
  final suffix = existing == null ? '' : '（覆盖旧值）';
  return _ok({'summary': '$month$target已设为 ¥${formatCents(amount)}$suffix'});
}

Future<String> _queryBudget(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final month = (args['month'] as String?)?.trim() ?? _currentMonth();
  if (!_isMonth(month)) return _fail('月份格式应为 YYYY-MM');

  final start = DateTime.tryParse('$month-01');
  if (start == null) return _fail('月份无法解析：$month');
  final end = DateTime(
    start.year,
    start.month + 1,
    1,
  ).subtract(const Duration(days: 1));

  final entries = await context.finance.entriesInRange(start, end);
  final spent = summarize(entries).expense;
  final budgets = await context.finance.budgetsForPeriod(month);
  final names = await context.finance.categoryNameMap();

  Budget? totalBudget;
  final categoryBudgets = <Map<String, dynamic>>[];
  final spentByCategory = <String?, int>{};
  for (final entry in entries) {
    if (entry.kind != TxnKind.expense) continue;
    spentByCategory[entry.categoryId] =
        (spentByCategory[entry.categoryId] ?? 0) + entry.amount;
  }
  for (final budget in budgets) {
    final item = {
      'category': budget.categoryId == null
          ? null
          : names[budget.categoryId] ?? '未分类',
      'budget_yuan': budget.amount / 100,
      'spent_yuan': (spentByCategory[budget.categoryId] ?? 0) / 100,
      'remaining_yuan':
          (budget.amount - (spentByCategory[budget.categoryId] ?? 0)) / 100,
    };
    if (budget.categoryId == null) {
      totalBudget = budget;
    } else {
      categoryBudgets.add(item);
    }
  }

  return _ok({
    'month': month,
    'spent_yuan': spent / 100,
    'total_budget_yuan': totalBudget == null ? null : totalBudget.amount / 100,
    'total_remaining_yuan': totalBudget == null
        ? null
        : (totalBudget.amount - spent) / 100,
    'category_budgets': categoryBudgets,
  });
}

// ================================================================ 财务 · 明细与编辑

Future<String> _queryTransactions(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, period) = _periodRange(args);
  final kind = _kindOf(args['kind']);
  final names = await context.finance.categoryNameMap();
  final accountNames = await context.finance.accountNameMap();

  final categoryId = await _findCategoryId(
    context,
    args['category'] as String?,
    kind,
  );
  if ((args['category'] as String?)?.trim().isNotEmpty == true &&
      categoryId == null) {
    return _fail('没有找到分类「${args['category']}」');
  }

  String? accountId;
  final accountRef = (args['account'] as String?)?.trim();
  if (accountRef != null && accountRef.isNotEmpty) {
    final accounts = await context.finance.accountsOnce();
    final account = await _resolveAccount(accountRef, accounts);
    if (account == null) return _fail('没有找到账户「$accountRef」');
    accountId = account.id;
  }

  final limit = (_asInt(args['limit']) ?? 20).clamp(1, 100);
  final rows = await context.finance.transactionsInRange(
    from: start,
    to: end,
    kind: kind,
    categoryId: categoryId,
    accountId: accountId,
    keyword: args['keyword'] as String?,
    limit: limit,
  );

  return _ok({
    'period': period,
    'start': formatDate(start),
    'end': formatDate(end),
    'count': rows.length,
    'items': [
      for (final row in rows) _transactionPayload(row, names, accountNames),
    ],
  });
}

Future<String> _updateTransaction(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final existing = await _findTransaction(args, context);
  if (existing == null) {
    return _fail('没有找到要修改的流水，可以先用 query_transactions 查一下');
  }

  final kindArg = args['kind'];
  var kind = existing.kind;
  if (kindArg == 'income') kind = TxnKind.income;
  if (kindArg == 'expense') kind = TxnKind.expense;
  if (existing.kind == TxnKind.transfer && kind != TxnKind.transfer) {
    return _fail('转账流水不能直接改成收支，请先删除再重新记一笔');
  }
  if (existing.kind != TxnKind.transfer && kind == TxnKind.transfer) {
    return _fail('普通流水不能改成转账，请用 create_transfer 重新记');
  }

  var amount = existing.amount;
  if (args.containsKey('amount')) {
    final yuan = _asDouble(args['amount']) ?? 0;
    if (yuan <= 0) return _fail('金额必须大于 0');
    amount = (yuan * 100).round();
  }

  var categoryId = existing.categoryId;
  if (args.containsKey('category')) {
    if (kind == TxnKind.transfer) return _fail('转账流水没有分类，请先改成收支再设置分类');
    final name = (args['category'] as String?)?.trim();
    categoryId = (name == null || name.isEmpty)
        ? null
        : await _resolveCategory(context, name, kind);
  }

  var accountId = existing.accountId;
  var toAccountId = existing.toAccountId;
  final accountRef = (args['account'] as String?)?.trim();
  if (accountRef != null && accountRef.isNotEmpty) {
    final accounts = await context.finance.accountsOnce();
    final account = await _resolveAccount(accountRef, accounts);
    if (account == null) return _fail('没有找到账户「$accountRef」');
    accountId = account.id;
  }
  // 改成收支后不再有转入账户
  if (kind != TxnKind.transfer) toAccountId = null;

  final payee = args.containsKey('payee')
      ? _optionalText(args['payee'])
      : existing.payee;
  final note = args.containsKey('note')
      ? _optionalText(args['note'])
      : existing.note;
  final occurredAt = args.containsKey('occurred_at')
      ? _parseMoment(args['occurred_at'])
      : existing.occurredAt;

  await context.finance.saveTransaction(
    id: existing.id,
    kind: kind,
    amount: amount,
    occurredAt: occurredAt,
    accountId: accountId,
    toAccountId: toAccountId,
    categoryId: categoryId,
    payee: payee,
    note: note,
    source: existing.source,
  );

  return _ok({
    'summary':
        '已修改：${kind.label} ¥${formatCents(amount)}'
        '${payee == null ? '' : ' · $payee'}',
    'id': existing.id,
  });
}

Future<String> _deleteTransaction(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final existing = await _findTransaction(args, context);
  if (existing == null) {
    return _fail('没有找到要删除的流水，可以先用 query_transactions 查一下');
  }

  await context.finance.deleteTransaction(existing.id);
  final detail = [
    if (existing.payee?.isNotEmpty == true) existing.payee!,
    if (existing.note?.isNotEmpty == true) existing.note!,
  ].join(' · ');
  return _ok({
    'summary':
        '已删除${existing.kind.label} ¥${formatCents(existing.amount)}'
        '${detail.isEmpty ? '' : '（$detail）'}，可在回收站恢复',
    'id': existing.id,
  });
}

Future<String> _updateAccount(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final ref = (args['name'] as String?)?.trim();
  if (ref == null || ref.isEmpty) return _fail('缺少要修改的账户名称');

  final accounts = await context.finance.accountsOnce();
  final account = await _resolveAccount(ref, accounts);
  if (account == null) {
    return _fail('没有找到账户「$ref」，可以先调用 list_accounts 确认账户名');
  }

  var type = account.type;
  if (args['type'] != null) {
    final parsed = _accountTypeOf(args['type']);
    if (parsed == null) return _fail('账户类型不合法');
    type = parsed;
  }

  var name = account.name;
  final newName = (args['new_name'] as String?)?.trim();
  if (newName != null && newName.isNotEmpty) {
    final duplicated = accounts.any(
      (item) =>
          item.id != account.id &&
          item.name.toLowerCase() == newName.toLowerCase(),
    );
    if (duplicated) return _fail('已存在同名账户「$newName」');
    name = newName;
  }

  var initCents = account.balanceInit;
  if (args.containsKey('initial_balance_yuan')) {
    initCents = ((_asDouble(args['initial_balance_yuan']) ?? 0) * 100).round();
  }
  // 负债类存的是「欠款」正数，切换类型时归一下符号
  if (type.accountClass == AccountClass.liability) initCents = initCents.abs();

  final first4 = args.containsKey('card_first4')
      ? _digits(args['card_first4'] as String?, length: 4)
      : account.cardFirst4;
  final last4 = args.containsKey('card_last4')
      ? _digits(args['card_last4'] as String?, length: 4)
      : account.cardLast4;

  await context.finance.saveAccount(
    id: account.id,
    name: name,
    type: type,
    balanceInit: initCents,
    customType: account.customLabel,
    marketAdjustment: account.marketAdjustment,
    cardFirst4: first4,
    cardLast4: last4,
    sort: account.sort,
  );

  return _ok({'summary': '已更新账户「$name」', 'account_id': account.id});
}

Future<String> _setInvestmentValue(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final ref = (args['account'] as String?)?.trim();
  final yuan = _asDouble(args['value_yuan']);
  if (ref == null || ref.isEmpty) return _fail('缺少投资账户名称');
  if (yuan == null || yuan < 0) return _fail('市值不能为负数');

  final accounts = await context.finance.accountsOnce();
  final account = await _resolveAccount(ref, accounts);
  if (account == null) return _fail('没有找到账户「$ref」');
  if (account.type.accountClass != AccountClass.investment) {
    return _fail('「${account.name}」不是投资类账户（股票 / 基金 / 理财）');
  }

  final principal = await context.finance.investmentPrincipalOnce(account.id);
  final value = (yuan * 100).round();
  await context.finance.saveAccount(
    id: account.id,
    name: account.name,
    type: account.type,
    balanceInit: account.balanceInit,
    customType: account.customLabel,
    marketAdjustment: value - principal,
    cardFirst4: account.cardFirst4,
    cardLast4: account.cardLast4,
    sort: account.sort,
  );

  final profit = value - principal;
  return _ok({
    'summary':
        '已更新「${account.name}」市值 ¥${formatCents(value)}，'
        '盈亏 ${profit >= 0 ? '+' : ''}¥${formatCents(profit.abs())}',
    'principal_yuan': principal / 100,
    'value_yuan': value / 100,
    'profit_yuan': profit / 100,
  });
}

Future<String> _createCategory(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少分类名称');
  final kind = args['kind'] == 'income' ? TxnKind.income : TxnKind.expense;

  if (await context.finance.findCategoryByName(name, kind) != null) {
    return _fail('已经存在${kind.label}分类「$name」');
  }
  await context.finance.saveCategory(name: name, kind: kind);
  return _ok({'summary': '已新建${kind.label}分类「$name」'});
}

Future<String> _updateCategory(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  final newName = (args['new_name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少分类名称');
  if (newName == null || newName.isEmpty) return _fail('缺少新的分类名称');

  final found = await _matchCategories(context, name, args['kind']);
  if (found.error != null) return _fail(found.error!);

  final category = found.items.single;
  if (await context.finance.findCategoryByName(newName, category.kind) !=
      null) {
    return _fail('已经存在分类「$newName」');
  }

  await context.finance.saveCategory(
    id: category.id,
    name: newName,
    kind: category.kind,
    sort: category.sort,
  );
  return _ok({
    'summary': '已把${category.kind.label}分类「${category.name}」改名为「$newName」',
    'category_id': category.id,
  });
}

Future<String> _deleteCategory(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少分类名称');

  final found = await _matchCategories(context, name, args['kind']);
  if (found.error != null) return _fail(found.error!);

  final category = found.items.single;
  await context.finance.deleteCategory(category.id);
  return _ok({
    'summary':
        '已删除${category.kind.label}分类「${category.name}」，'
        '历史流水会显示为未分类，可在回收站恢复',
    'category_id': category.id,
  });
}

/// 按名称（可选方向）匹配分类；多个方向同名时要求指定 kind。
Future<({List<Category> items, String? error})> _matchCategories(
  ToolContext context,
  String name,
  Object? kindArg,
) async {
  final kinds = switch (kindArg) {
    'income' => [TxnKind.income],
    'expense' => [TxnKind.expense],
    _ => [TxnKind.income, TxnKind.expense],
  };
  final matches = <Category>[];
  for (final kind in kinds) {
    final item = await context.finance.findCategoryByName(name, kind);
    if (item != null) matches.add(item);
  }
  if (matches.isEmpty) {
    return (items: matches, error: '没有找到分类「$name」');
  }
  if (matches.length > 1) {
    return (items: matches, error: '收入和支出里都有「$name」分类，请说明是哪一个');
  }
  return (items: matches, error: null);
}

Future<String> _deleteBudget(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final month = (args['month'] as String?)?.trim() ?? _currentMonth();
  if (!_isMonth(month)) return _fail('月份格式应为 YYYY-MM');

  final categoryName = (args['category'] as String?)?.trim();
  String? categoryId;
  if (categoryName != null && categoryName.isNotEmpty) {
    categoryId = await _findCategoryId(context, categoryName, TxnKind.expense);
    if (categoryId == null) return _fail('没有找到分类「$categoryName」');
  }

  final budgets = await context.finance.budgetsForPeriod(month);
  final target = budgets
      .where((item) => item.categoryId == categoryId)
      .cast<Budget?>()
      .firstWhere((_) => true, orElse: () => null);
  if (target == null) {
    return _fail(
      categoryId == null ? '$month 还没有设置总预算' : '$month 还没有设置「$categoryName」预算',
    );
  }

  await context.finance.deleteBudget(target.id);
  return _ok({
    'summary':
        '已删除 $month ${categoryId == null ? '总预算' : '「$categoryName」预算'}'
        '（¥${formatCents(target.amount)}）',
  });
}

Future<String> _queryAssetHistory(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final period = switch (args['period']) {
    'week' => ViewPeriod.week,
    'year' => ViewPeriod.year,
    _ => ViewPeriod.month,
  };
  final anchor = _parseDay(args['anchor']) ?? DateTime.now();

  final accounts = await context.finance.accountsOnce();
  final flows = await context.finance.assetFlowsOnce();
  final summary = summarizeAssets([
    for (final account in accounts)
      AssetAccount(
        id: account.id,
        type: account.type,
        balanceInit: account.balanceInit,
        marketAdjustment: account.marketAdjustment,
      ),
  ], flows);

  final points = buildAssetHistory(
    period: period,
    now: anchor,
    currentNetWorth: summary.netWorth,
    flows: flows,
  );
  // 只回最近的几段，避免结果过长
  final keep = switch (period) {
    ViewPeriod.week => 8,
    ViewPeriod.month => 12,
    ViewPeriod.year => 5,
  };
  final recent = points.length > keep
      ? points.sublist(points.length - keep)
      : points;

  return _ok({
    'period': period.label,
    'current_net_worth_yuan': summary.netWorth / 100,
    'points': [
      for (final point in recent)
        {
          'label': point.option.label,
          'end_net_worth_yuan': point.endNetWorth / 100,
          'change_yuan': point.change / 100,
          'change_count': point.changeCount,
        },
    ],
  });
}

// ================================================================ 健康

Future<String> _createWeight(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final kg = _asDouble(args['weight_kg']) ?? 0;
  if (kg <= 0 || kg > 500) return _fail('体重数值不合理（0~500 公斤）');

  final bodyFat = _asDouble(args['body_fat_pct']);
  if (bodyFat != null && (bodyFat <= 0 || bodyFat > 100)) {
    return _fail('体脂率应在 0~100% 之间');
  }

  await context.health.saveWeight(
    recordedAt: _parseMoment(args['measured_at']),
    grams: (kg * 1000).round(),
    bodyFatPct: bodyFat,
  );
  return _ok({'summary': '已记录体重 ${kg.toStringAsFixed(2)} kg'});
}

Future<String> _createMeasure(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final part = (args['part'] as String?)?.trim();
  final cm = _asDouble(args['value_cm']) ?? 0;
  if (part == null || part.isEmpty) return _fail('缺少围度部位');
  if (cm <= 0 || cm > 300) return _fail('围度数值不合理（0~300 厘米）');

  await context.health.saveMeasure(
    measuredAt: _parseMoment(args['measured_at']),
    part: part,
    mm: (cm * 10).round(),
  );
  return _ok({'summary': '已记录$part ${cm.toStringAsFixed(1)} cm'});
}

Future<String> _createWorkout(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final type = (args['type'] as String?)?.trim();
  final minutes = _asInt(args['minutes']) ?? 0;
  if (type == null || type.isEmpty) return _fail('缺少运动类型');
  if (minutes <= 0 || minutes > 1440) return _fail('时长不合理（1~1440 分钟）');

  final km = _asDouble(args['distance_km']);

  await context.health.saveWorkout(
    startedAt: _parseMoment(args['started_at']),
    minutes: minutes,
    type: type,
    meters: km == null ? null : (km * 1000).round(),
    calories: _asInt(args['calories']),
  );
  return _ok({'summary': '已记录运动：$type ${formatDuration(minutes)}'});
}

Future<String> _queryHealth(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, period) = _periodRange(args);

  final weights = await context.health.weightEntriesInRange(start, end);
  final measures = await context.health.measureEntriesInRange(start, end);
  final workouts = await context.health.workoutEntriesInRange(start, end);
  final weightSummary = summarizeWeight(weights);
  final latestRow = await context.health.latestWeightRow();
  final heightCm = int.tryParse(
    (await context.settings.get(SettingKeys.heightCm)) ?? '',
  );

  final byType = <String, Map<String, int>>{};
  var totalMinutes = 0;
  var totalMeters = 0;
  var totalCalories = 0;
  for (final workout in workouts) {
    final stat = byType.putIfAbsent(
      workout.type,
      () => {'count': 0, 'minutes': 0},
    );
    stat['count'] = stat['count']! + 1;
    stat['minutes'] = stat['minutes']! + workout.minutes;
    totalMinutes += workout.minutes;
    totalMeters += workout.meters ?? 0;
    totalCalories += workout.calories ?? 0;
  }

  final latestMeasures = <String, Map<String, dynamic>>{};
  for (final measure in measures) {
    final old = latestMeasures[measure.part];
    if (old == null ||
        measure.at.isAfter(DateTime.parse(old['at'] as String))) {
      latestMeasures[measure.part] = {
        'value_cm': measure.mm / 10,
        'at': measure.at.toIso8601String(),
      };
    }
  }

  final bmi = bmiOf(latestRow?.weightGrams, heightCm);
  final latestInRange =
      latestRow != null &&
      !latestRow.recordedAt.isBefore(startOfDay(start)) &&
      !latestRow.recordedAt.isAfter(endOfDay(end));

  return _ok({
    'period': period,
    'start': formatDate(start),
    'end': formatDate(end),
    'weight': {
      'latest_kg': weightSummary.latestGrams == null
          ? null
          : weightSummary.latestGrams! / 1000,
      'first_kg': weightSummary.firstGrams == null
          ? null
          : weightSummary.firstGrams! / 1000,
      'min_kg': weightSummary.minGrams == null
          ? null
          : weightSummary.minGrams! / 1000,
      'max_kg': weightSummary.maxGrams == null
          ? null
          : weightSummary.maxGrams! / 1000,
      'delta_kg': weightSummary.deltaGrams == null
          ? null
          : weightSummary.deltaGrams! / 1000,
      'body_fat_pct': latestInRange ? latestRow.bodyFatPct : null,
      'bmi': bmi == null ? null : double.parse(bmi.toStringAsFixed(1)),
      'bmi_label': bmi == null ? null : bmiLabel(bmi),
      'count': weightSummary.count,
    },
    'measures_latest': [
      for (final entry in latestMeasures.entries)
        {'part': entry.key, 'value_cm': entry.value['value_cm']},
    ],
    'workouts': {
      'count': workouts.length,
      'total_minutes': totalMinutes,
      'total_distance_km': double.parse(
        (totalMeters / 1000).toStringAsFixed(2),
      ),
      'total_calories': totalCalories,
      'by_type': [
        for (final entry in byType.entries)
          {
            'type': entry.key,
            'count': entry.value['count'],
            'minutes': entry.value['minutes'],
          },
      ],
    },
  });
}

Future<String> _setHeight(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final cm = _asInt(args['height_cm']) ?? 0;
  if (cm < 50 || cm > 300) return _fail('身高数值不合理（50~300 厘米）');

  await context.settings.set(SettingKeys.heightCm, '$cm');

  final latest = await context.health.latestWeightRow();
  final bmi = bmiOf(latest?.weightGrams, cm);
  final bmiPart = bmi == null
      ? ''
      : '，当前 BMI ${bmi.toStringAsFixed(1)}（${bmiLabel(bmi)}）';
  return _ok({'summary': '已设置身高 $cm cm$bmiPart'});
}

// ================================================================ 健康 · 明细与编辑

Future<String> _queryHealthRecords(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, period) = _periodRange(args);
  final limit = (_asInt(args['limit']) ?? 20).clamp(1, 100);
  final part = (args['part'] as String?)?.trim();

  switch (args['type']) {
    case 'weight':
      final rows = await context.health.weightRecordsInRange(start, end);
      return _ok({
        'type': 'weight',
        'period': period,
        'start': formatDate(start),
        'end': formatDate(end),
        'count': rows.length,
        'items': [
          for (final row in rows.take(limit))
            {
              'id': row.id,
              'at': formatDateTime(row.recordedAt),
              'weight_kg': double.parse(
                (row.weightGrams / 1000).toStringAsFixed(2),
              ),
              if (row.bodyFatPct != null) 'body_fat_pct': row.bodyFatPct,
              if (row.note?.isNotEmpty == true) 'note': row.note,
            },
        ],
      });
    case 'measure':
      final rows = await context.health.measureRecordsInRange(start, end);
      final filtered = (part == null || part.isEmpty)
          ? rows
          : rows.where((row) => row.part == part).toList();
      return _ok({
        'type': 'measure',
        'period': period,
        'start': formatDate(start),
        'end': formatDate(end),
        'count': filtered.length,
        'items': [
          for (final row in filtered.take(limit))
            {
              'id': row.id,
              'at': formatDateTime(row.measuredAt),
              'part': row.part,
              'value_cm': double.parse((row.valueMm / 10).toStringAsFixed(1)),
              if (row.note?.isNotEmpty == true) 'note': row.note,
            },
        ],
      });
    case 'workout':
      final rows = await context.health.workoutRecordsInRange(start, end);
      return _ok({
        'type': 'workout',
        'period': period,
        'start': formatDate(start),
        'end': formatDate(end),
        'count': rows.length,
        'items': [
          for (final row in rows.take(limit))
            {
              'id': row.id,
              'at': formatDateTime(row.startedAt),
              'type': row.type,
              'minutes': row.durationMin,
              if (row.distanceM != null)
                'distance_km': double.parse(
                  (row.distanceM! / 1000).toStringAsFixed(2),
                ),
              if (row.calories != null) 'calories': row.calories,
            },
        ],
      });
    default:
      return _fail('记录类型应为 weight / measure / workout');
  }
}

Future<String> _updateHealthRecord(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final id = (args['id'] as String?)?.trim();
  final hasId = id != null && id.isNotEmpty;

  switch (args['type']) {
    case 'weight':
      final row = hasId
          ? await context.health.weightRecordById(id)
          : await context.health.latestWeightRow();
      if (row == null) return _fail('没有找到要修改的体重记录');

      var grams = row.weightGrams;
      if (args.containsKey('weight_kg')) {
        final kg = _asDouble(args['weight_kg']) ?? 0;
        if (kg <= 0 || kg > 500) return _fail('体重数值不合理（0~500 公斤）');
        grams = (kg * 1000).round();
      }
      var bodyFat = row.bodyFatPct;
      if (args.containsKey('body_fat_pct')) {
        bodyFat = _asDouble(args['body_fat_pct']);
        if (bodyFat != null && (bodyFat <= 0 || bodyFat > 100)) {
          return _fail('体脂率应在 0~100% 之间');
        }
      }
      final at = args.containsKey('occurred_at')
          ? _parseMoment(args['occurred_at'])
          : row.recordedAt;

      await context.health.saveWeight(
        id: row.id,
        recordedAt: at,
        grams: grams,
        bodyFatPct: bodyFat,
        note: row.note,
      );
      return _ok({
        'summary': '已修改体重记录为 ${(grams / 1000).toStringAsFixed(2)} kg',
        'id': row.id,
      });
    case 'measure':
      final row = hasId
          ? await context.health.measureRecordById(id)
          : await _latestMeasureRow(args, context);
      if (row == null) return _fail('没有找到要修改的围度记录');

      final part = (args['part'] as String?)?.trim();
      var mm = row.valueMm;
      if (args.containsKey('value_cm')) {
        final cm = _asDouble(args['value_cm']) ?? 0;
        if (cm <= 0 || cm > 300) return _fail('围度数值不合理（0~300 厘米）');
        mm = (cm * 10).round();
      }
      final at = args.containsKey('occurred_at')
          ? _parseMoment(args['occurred_at'])
          : row.measuredAt;

      await context.health.saveMeasure(
        id: row.id,
        measuredAt: at,
        part: (part == null || part.isEmpty) ? row.part : part,
        mm: mm,
        note: row.note,
      );
      return _ok({
        'summary':
            '已修改${(part == null || part.isEmpty) ? row.part : part}'
            '为 ${(mm / 10).toStringAsFixed(1)} cm',
        'id': row.id,
      });
    case 'workout':
      final row = hasId
          ? await context.health.workoutRecordById(id)
          : await _latestWorkoutRow(args, context);
      if (row == null) return _fail('没有找到要修改的运动记录');

      var minutes = row.durationMin;
      if (args.containsKey('minutes')) {
        minutes = _asInt(args['minutes']) ?? 0;
        if (minutes <= 0 || minutes > 1440) {
          return _fail('时长不合理（1~1440 分钟）');
        }
      }
      var meters = row.distanceM;
      if (args.containsKey('distance_km')) {
        final km = _asDouble(args['distance_km']);
        meters = km == null ? null : (km * 1000).round();
      }
      final calories = args.containsKey('calories')
          ? _asInt(args['calories'])
          : row.calories;
      final type = (args['workout_type'] as String?)?.trim();
      final at = args.containsKey('occurred_at')
          ? _parseMoment(args['occurred_at'])
          : row.startedAt;

      await context.health.saveWorkout(
        id: row.id,
        startedAt: at,
        minutes: minutes,
        type: (type == null || type.isEmpty) ? row.type : type,
        meters: meters,
        calories: calories,
        avgHr: row.avgHr,
        note: row.note,
      );
      return _ok({
        'summary':
            '已修改运动记录为 ${(type == null || type.isEmpty) ? row.type : type}'
            ' ${formatDuration(minutes)}',
        'id': row.id,
      });
    default:
      return _fail('记录类型应为 weight / measure / workout');
  }
}

Future<String> _deleteHealthRecord(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final id = (args['id'] as String?)?.trim();
  final hasId = id != null && id.isNotEmpty;

  switch (args['type']) {
    case 'weight':
      final row = hasId
          ? await context.health.weightRecordById(id)
          : await context.health.latestWeightRow();
      if (row == null) return _fail('没有找到要删除的体重记录');
      await context.health.deleteWeight(row.id);
      return _ok({
        'summary':
            '已删除体重记录 ${(row.weightGrams / 1000).toStringAsFixed(2)} kg'
            '（${formatDateTime(row.recordedAt)}），可在回收站恢复',
        'id': row.id,
      });
    case 'measure':
      final row = hasId
          ? await context.health.measureRecordById(id)
          : await _latestMeasureRow(args, context);
      if (row == null) return _fail('没有找到要删除的围度记录');
      await context.health.deleteMeasure(row.id);
      return _ok({
        'summary':
            '已删除${row.part} ${(row.valueMm / 10).toStringAsFixed(1)} cm 记录，'
            '可在回收站恢复',
        'id': row.id,
      });
    case 'workout':
      final row = hasId
          ? await context.health.workoutRecordById(id)
          : await _latestWorkoutRow(args, context);
      if (row == null) return _fail('没有找到要删除的运动记录');
      await context.health.deleteWorkout(row.id);
      return _ok({
        'summary':
            '已删除运动记录 ${row.type} ${formatDuration(row.durationMin)}，'
            '可在回收站恢复',
        'id': row.id,
      });
    default:
      return _fail('记录类型应为 weight / measure / workout');
  }
}

/// 最近一条围度原始记录；可按部位与时间范围筛选。
Future<BodyMeasure?> _latestMeasureRow(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, _) = _periodRange(args);
  final part = (args['part'] as String?)?.trim();
  final rows = await context.health.measureRecordsInRange(start, end);
  for (final row in rows) {
    if (part == null || part.isEmpty || row.part == part) return row;
  }
  return null;
}

/// 最近一条运动原始记录。
Future<Workout?> _latestWorkoutRow(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final (start, end, _) = _periodRange(args);
  final rows = await context.health.workoutRecordsInRange(start, end);
  return rows.isEmpty ? null : rows.first;
}

// ================================================================ 学习

Future<String> _queryStudy(ToolContext context) async {
  final now = DateTime.now();
  final words = await context.study.wordsOnce();
  final reviews = await context.study.reviewsOnce();
  final cards = buildCardStates(words, latestByWord(reviews));
  final dueCount = cards.where((card) => card.isDue(now)).length;
  final newCount = cards.where((card) => card.isNew).length;
  final queueSize = buildDailyQueue(cards: cards, now: now).length;

  final todayStart = startOfDay(now);
  final today = summarizeStudy(await context.study.statsOnce(todayStart, now));
  final month30 = summarizeStudy(
    await context.study.statsOnce(now.subtract(const Duration(days: 29)), now),
  );
  final books = await context.study.wordbooksOnce();

  return _ok({
    'today': {
      'due_count': dueCount,
      'new_available': newCount,
      'queue_size': queueSize,
      'learned_today': today.total,
      'new_today': today.newCount,
      'reviewed_today': today.reviewCount,
    },
    'last_30_days': {
      'total_learned': month30.total,
      'new_words': month30.newCount,
      'reviews': month30.reviewCount,
      'correct_rate': double.parse(month30.correctRate.toStringAsFixed(4)),
      'study_minutes': (month30.durationSec / 60).round(),
    },
    'wordbooks': [
      for (final book in books)
        {
          'name': book.name,
          'word_count': book.wordCount,
          'source': book.source,
        },
    ],
  });
}

Future<String> _addStudyWord(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final spelling = (args['spelling'] as String?)?.trim();
  if (spelling == null || spelling.isEmpty) return _fail('缺少单词拼写');

  final bookName = ((args['wordbook'] as String?)?.trim());
  final usesDefault = bookName == null || bookName.isEmpty;
  var targetName = usesDefault ? defaultBuiltinWordbookName : bookName;

  var book = await context.study.findWordbookByName(targetName);
  if (book == null && usesDefault) {
    // 默认词库可能已被用户删除：改放自建词库，避免把删掉的内置词库又建回来。
    targetName = '我的词库';
    book = await context.study.findWordbookByName(targetName);
  }
  book ??= await _getOrCreateBuiltin(context, targetName);
  if (book == null) return _fail('词库「$targetName」不存在');

  if (await context.study.hasWord(book.id, spelling)) {
    return _fail('词库「${book.name}」里已经有单词 $spelling');
  }

  await context.study.addWord(
    wordbookId: book.id,
    spelling: spelling,
    meanings: _stringList(args['meanings']),
    examples: _stringList(args['examples']),
  );

  return _ok({'summary': '已把 $spelling 加入词库「${book.name}」'});
}

/// 找内置词库；用户显式指定了不存在的词库名时新建自定义词库。
Future<Wordbook?> _getOrCreateBuiltin(ToolContext context, String name) async {
  final id = await context.study.createWordbook(
    name: name,
    source: name == defaultBuiltinWordbookName ? 'builtin' : 'custom',
  );
  final books = await context.study.wordbooksOnce();
  for (final book in books) {
    if (book.id == id) return book;
  }
  return null;
}

// ================================================================ 学习 · 词库与计时

Future<String> _queryStudyWords(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final limit = (_asInt(args['limit']) ?? 20).clamp(1, 100);
  final bookName = (args['wordbook'] as String?)?.trim();
  final keyword = (args['keyword'] as String?)?.trim().toLowerCase();

  Wordbook? book;
  if (bookName != null && bookName.isNotEmpty) {
    book = await context.study.findWordbookByName(bookName);
    if (book == null) return _fail('没有找到词库「$bookName」');
  }
  final books = await context.study.wordbooksOnce();
  final bookNames = {for (final item in books) item.id: item.name};

  var words = await context.study.wordsOnce(wordbookId: book?.id);
  if (keyword != null && keyword.isNotEmpty) {
    words = words
        .where(
          (word) =>
              word.spelling.toLowerCase().contains(keyword) ||
              word.meanings.any((item) => item.toLowerCase().contains(keyword)),
        )
        .toList();
  }

  return _ok({
    'count': words.length,
    'items': [
      for (final word in words.take(limit))
        {
          'id': word.id,
          'wordbook': bookNames[word.wordbookId],
          'spelling': word.spelling,
          'meanings': word.meanings,
          if (word.examples.isNotEmpty) 'examples': word.examples,
        },
    ],
  });
}

Future<String> _updateStudyWord(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final word = await _findWordEntry(
    context,
    id: args['id'] as String?,
    spelling: args['spelling'] as String?,
    wordbookName: args['wordbook'] as String?,
  );
  if (word == null) {
    return _fail('没有找到这个单词，可以先用 query_study_words 搜一下');
  }

  final meanings = args.containsKey('meanings')
      ? _stringList(args['meanings'])
      : word.meanings;
  final examples = args.containsKey('examples')
      ? _stringList(args['examples'])
      : word.examples;

  await context.study.addWord(
    id: word.id,
    wordbookId: word.wordbookId,
    spelling: word.spelling,
    meanings: meanings,
    examples: examples,
    phoneticUk: word.phoneticUk,
    phoneticUs: word.phoneticUs,
  );
  return _ok({
    'summary':
        '已更新单词 ${word.spelling}'
        '${meanings.isEmpty ? '' : '：${meanings.join('；')}'}',
    'id': word.id,
  });
}

Future<String> _deleteStudyWord(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final spelling = (args['spelling'] as String?)?.trim();
  if (spelling == null || spelling.isEmpty) return _fail('缺少单词拼写');

  final word = await _findWordEntry(
    context,
    spelling: spelling,
    wordbookName: args['wordbook'] as String?,
  );
  if (word == null) return _fail('没有找到单词 $spelling');

  await context.study.deleteWord(word.id);
  return _ok({'summary': '已删除单词 ${word.spelling}，可在回收站恢复', 'id': word.id});
}

Future<String> _createWordbook(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少词库名称');

  final existing = await context.study.findWordbookByName(name);
  if (existing != null) return _fail('已经存在词库「$name」');

  await context.study.createWordbook(name: name);
  return _ok({'summary': '已新建词库「$name」'});
}

Future<String> _deleteWordbook(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少词库名称');

  final book = await context.study.findWordbookByName(name);
  if (book == null) return _fail('没有找到词库「$name」');

  await context.study.deleteWordbook(book.id);
  return _ok({
    'summary': '已删除词库「${book.name}」（${book.wordCount} 词），可在回收站恢复',
    'wordbook_id': book.id,
  });
}

Future<String> _startStudyTimer(ToolContext context) async {
  final running = await context.study.runningStudySessionOnce();
  if (running != null) {
    return _ok({
      'summary': '学习计时已经在进行中（开始于 ${formatDateTime(running.startedAt)}）',
      'started_at': formatDateTime(running.startedAt),
    });
  }
  await context.study.startStudySession();
  return _ok({'summary': '已开始学习计时'});
}

Future<String> _stopStudyTimer(ToolContext context) async {
  final running = await context.study.runningStudySessionOnce();
  if (running == null) return _fail('现在没有正在进行的学习计时');

  await context.study.stopStudySession(id: running.id);
  final seconds = DateTime.now().difference(running.startedAt).inSeconds;
  final minutes = seconds <= 0 ? 0 : (seconds / 60).round();
  return _ok({
    'summary': '已结束学习计时，本次 ${formatDuration(minutes)}',
    'minutes': minutes,
  });
}

/// 按 id 或「词库 + 拼写」找单词。
Future<WordEntry?> _findWordEntry(
  ToolContext context, {
  String? id,
  String? spelling,
  String? wordbookName,
}) async {
  final words = await context.study.wordsOnce();
  final trimmedId = id?.trim();
  if (trimmedId != null && trimmedId.isNotEmpty) {
    for (final word in words) {
      if (word.id == trimmedId) return word;
    }
    return null;
  }

  final target = spelling?.trim().toLowerCase();
  if (target == null || target.isEmpty) return null;

  String? bookId;
  final name = wordbookName?.trim();
  if (name != null && name.isNotEmpty) {
    final book = await context.study.findWordbookByName(name);
    if (book == null) return null;
    bookId = book.id;
  }
  for (final word in words) {
    if (bookId != null && word.wordbookId != bookId) continue;
    if (word.spelling.toLowerCase() == target) return word;
  }
  return null;
}

// ================================================================ 综合

Future<String> _overview(ToolContext context) async {
  final now = DateTime.now();
  final from = now.subtract(const Duration(days: 29));

  final entries = await context.finance.entriesInRange(from, now);
  final summary = summarize(entries);
  final weights = await context.health.weightEntriesInRange(from, now);
  final workouts = await context.health.workoutEntriesInRange(from, now);
  final weightSummary = summarizeWeight(weights);
  final workoutSummary = summarizeWorkouts(workouts);
  final study30 = summarizeStudy(await context.study.statsOnce(from, now));

  final accounts = await context.finance.accountsOnce();
  final assetSummary = await context.finance.assetSummaryOnce();

  final month = _currentMonth();
  final monthStart = DateTime(now.year, now.month);
  final monthEntries = await context.finance.entriesInRange(monthStart, now);
  final monthSpent = summarize(monthEntries).expense;
  final budgets = await context.finance.budgetsForPeriod(month);
  final totalBudget = budgets
      .where((item) => item.categoryId == null)
      .cast<Budget?>()
      .firstWhere((_) => true, orElse: () => null);

  return _ok({
    'range_days': 30,
    'finance': {
      'income_yuan': summary.income / 100,
      'expense_yuan': summary.expense / 100,
      'net_yuan': summary.net / 100,
      'count': summary.count,
    },
    'assets': {
      'total_assets_yuan': assetSummary.totalAssets / 100,
      'total_liabilities_yuan': assetSummary.liabilityTotal / 100,
      'net_worth_yuan': assetSummary.netWorth / 100,
      'investment_profit_yuan': assetSummary.investmentProfit / 100,
      'account_count': accounts.length,
    },
    'budget_this_month': {
      'total_budget_yuan': totalBudget == null
          ? null
          : totalBudget.amount / 100,
      'spent_yuan': monthSpent / 100,
      'remaining_yuan': totalBudget == null
          ? null
          : (totalBudget.amount - monthSpent) / 100,
    },
    'health': {
      'latest_weight_kg': weightSummary.latestGrams == null
          ? null
          : weightSummary.latestGrams! / 1000,
      'weight_delta_kg': weightSummary.deltaGrams == null
          ? null
          : weightSummary.deltaGrams! / 1000,
      'workout_count': workoutSummary.count,
      'workout_minutes': workoutSummary.minutes,
    },
    'study_last_30_days': {
      'total_learned': study30.total,
      'correct_rate': double.parse(study30.correctRate.toStringAsFixed(4)),
      'study_minutes': (study30.durationSec / 60).round(),
    },
  });
}

// ================================================================ 回收站与设置

Future<String> _listRecycleBin(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final kind = _recycleKindOf(args['kind']);
  final limit = (_asInt(args['limit']) ?? 20).clamp(1, 100);

  final items = await context.recycleBin.list();
  final filtered = kind == null
      ? items
      : items.where((item) => item.kind == kind).toList();

  return _ok({
    'count': filtered.length,
    'items': [
      for (final item in filtered.take(limit))
        {
          'kind': item.kind.name,
          'kind_label': item.kind.label,
          'id': item.id,
          'title': item.title,
          'subtitle': item.subtitle,
          'deleted_at': formatDateTime(item.deletedAt),
        },
    ],
  });
}

Future<String> _restoreRecycleItem(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final kind = _recycleKindOf(args['kind']);
  if (kind == null) return _fail('内容类型不合法');
  final id = (args['id'] as String?)?.trim();
  if (id == null || id.isEmpty) return _fail('缺少回收站条目 id');

  final items = await context.recycleBin.list();
  for (final item in items) {
    if (item.kind != kind || item.id != id) continue;
    await context.recycleBin.restore(item);
    return _ok({'summary': '已恢复${item.kind.label}「${item.title}」'});
  }
  return _fail('回收站里没有这条内容，可能已经恢复或彻底删除');
}

Future<String> _setThemeAccent(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final raw = (args['accent'] as String?)?.trim().toLowerCase();
  ThemeAccent? accent;
  for (final item in ThemeAccent.values) {
    if (item.name == raw || item.label == raw) accent = item;
  }
  if (accent == null) {
    return _fail('主题色应为 晨绿 / 海蓝 / 靛紫 / 暖橙 / 玫红 / 青碧');
  }

  await context.settings.set(SettingKeys.themeAccent, accent.name);
  return _ok({'summary': '已把主题色换成「${accent.label}」'});
}

Future<String> _renameAssistant(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final name = (args['name'] as String?)?.trim();
  if (name == null || name.isEmpty) return _fail('缺少新名字');
  if (name.runes.length > 12) return _fail('名字最多 12 个字');

  await context.settings.set(SettingKeys.assistantName, name);
  return _ok({'summary': '好，以后我就叫「$name」'});
}

// ================================================================ 辅助

/// 按 id 或「时间范围 + 类型 + 关键词」定位最近一笔流水。
Future<Transaction?> _findTransaction(
  Map<String, dynamic> args,
  ToolContext context,
) async {
  final id = (args['id'] as String?)?.trim();
  if (id != null && id.isNotEmpty) {
    return context.finance.transactionById(id);
  }

  final (start, end) = _rangeOrNull(args);
  final rows = await context.finance.transactionsInRange(
    from: start,
    to: end,
    kind: _kindOf(args['kind']),
    keyword: args['keyword'] as String?,
    limit: 1,
  );
  return rows.isEmpty ? null : rows.first;
}

/// 时间范围；period 为 null 或 all 时不限制。
(DateTime?, DateTime?) _rangeOrNull(Map<String, dynamic> args) {
  final period = args['period'];
  if (period == null || period == 'all') return (null, null);
  final (start, end, _) = _periodRange(args);
  return (start, end);
}

Map<String, dynamic> _transactionPayload(
  Transaction row,
  Map<String, String> categoryNames,
  Map<String, String> accountNames,
) {
  return {
    'id': row.id,
    'kind': row.kind.label,
    'amount_yuan': row.amount / 100,
    'occurred_at': formatDateTime(row.occurredAt),
    if (row.categoryId != null && categoryNames[row.categoryId] != null)
      'category': categoryNames[row.categoryId],
    if (row.accountId != null && accountNames[row.accountId] != null)
      'account': accountNames[row.accountId],
    if (row.toAccountId != null && accountNames[row.toAccountId] != null)
      'to_account': accountNames[row.toAccountId],
    if (row.payee?.isNotEmpty == true) 'payee': row.payee,
    if (row.note?.isNotEmpty == true) 'note': row.note,
  };
}

TxnKind? _kindOf(Object? value) => switch (value) {
  'income' => TxnKind.income,
  'expense' => TxnKind.expense,
  'transfer' => TxnKind.transfer,
  _ => null,
};

AccountType? _accountTypeOf(Object? value) => switch (value) {
  'cash' => AccountType.cash,
  'debit_card' => AccountType.debitCard,
  'virtual' => AccountType.virtual,
  'receivable' => AccountType.receivable,
  'stock' => AccountType.stock,
  'fund' => AccountType.fund,
  'wealth' => AccountType.wealth,
  'credit_card' => AccountType.creditCard,
  'short_loan' => AccountType.shortLoan,
  'long_loan' => AccountType.longLoan,
  'wechat' => AccountType.wechat,
  'alipay' => AccountType.alipay,
  'investment' => AccountType.investment,
  _ => null,
};

RecycleKind? _recycleKindOf(Object? value) {
  for (final kind in RecycleKind.values) {
    if (kind.name == value) return kind;
  }
  return null;
}

/// 查分类 id（不创建）；kind 为空时两个方向都找。
Future<String?> _findCategoryId(
  ToolContext context,
  String? name,
  TxnKind? kind,
) async {
  final trimmed = name?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final kinds = kind == null ? const [TxnKind.income, TxnKind.expense] : [kind];
  for (final item in kinds) {
    final found = await context.finance.findCategoryByName(trimmed, item);
    if (found != null) return found.id;
  }
  return null;
}

/// 空字符串按「清空」处理。
String? _optionalText(Object? value) {
  final text = (value as String?)?.trim();
  return (text == null || text.isEmpty) ? null : text;
}

/// 分类不存在时自动创建，让记账一次到位。
Future<String?> _resolveCategory(
  ToolContext context,
  String? name,
  TxnKind kind,
) async {
  final trimmed = name?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;

  final existing = await context.finance.findCategoryByName(trimmed, kind);
  if (existing != null) return existing.id;

  await context.finance.saveCategory(name: trimmed, kind: kind);
  final created = await context.finance.findCategoryByName(trimmed, kind);
  return created?.id;
}

/// 按账户名或银行卡后四位解析账户：先精确，再名称包含/尾号后缀。
Future<Account?> _resolveAccount(String? ref, List<Account> accounts) async {
  final query = ref?.trim();
  if (query == null || query.isEmpty) return null;
  final lower = query.toLowerCase();
  final digits = query.replaceAll(RegExp(r'[^0-9]'), '');

  for (final account in accounts) {
    if (account.name.toLowerCase() == lower) return account;
    final last4 = account.cardLast4;
    if (last4 != null && last4.isNotEmpty) {
      if (last4 == digits) return account;
      if ('${account.name.toLowerCase()}($last4)' == lower) return account;
    }
  }
  for (final account in accounts) {
    if (account.name.toLowerCase().contains(lower) && lower.isNotEmpty) {
      return account;
    }
    if (digits.length >= 4 &&
        account.cardLast4 != null &&
        digits.endsWith(account.cardLast4!)) {
      return account;
    }
  }
  return null;
}

/// 日 / 周 / 月 / 年的统一区间解析，返回 (开始, 结束, 周期名)。
(DateTime, DateTime, String) _periodRange(Map<String, dynamic> args) {
  final anchor = _parseDay(args['anchor']) ?? DateTime.now();
  return switch (args['period']) {
    'day' => () {
      final (s, e) = StatsPeriod.day.rangeOf(anchor);
      return (s, e, 'day');
    }(),
    'week' => () {
      final (s, e) = ViewPeriod.week.rangeOf(anchor);
      return (s, e, 'week');
    }(),
    'year' => () {
      final (s, e) = ViewPeriod.year.rangeOf(anchor);
      return (s, e, 'year');
    }(),
    _ => () {
      final (s, e) = ViewPeriod.month.rangeOf(anchor);
      return (s, e, 'month');
    }(),
  };
}

/// 解析数值参数：兼容模型偶尔把数字写成字符串（如 "70"、"70kg"、"1,200"）。
double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final match = RegExp(r'-?\d+(?:\.\d+)?')
        .firstMatch(value.replaceAll(',', '').trim());
    if (match != null) return double.tryParse(match.group(0)!);
  }
  return null;
}

int? _asInt(Object? value) => _asDouble(value)?.round();

List<String> _stringList(Object? value) => [
  if (value is List)
    for (final item in value)
      if (item is String && item.trim().isNotEmpty) item.trim(),
];

String? _digits(String? value, {required int length}) {
  final digits = value?.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits == null || digits.isEmpty) return null;
  return digits.length <= length
      ? digits
      : digits.substring(digits.length - length);
}

String _currentMonth() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}';
}

bool _isMonth(String value) => RegExp(r'^\d{4}-\d{2}$').hasMatch(value);

DateTime _parseMoment(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toLocal();
  }
  return DateTime.now();
}

DateTime? _parseDay(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed;
  }
  return null;
}
