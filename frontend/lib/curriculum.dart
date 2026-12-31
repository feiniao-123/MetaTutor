part of 'main.dart';

// 年级按插入顺序累计。各列沿数学、科学、信息与实践三个方向延伸。
const years = {
  '一年级': ['20以内加减法 100以内数的认识', '物体的形状', '分类与整理'],
  '二年级': ['表内乘法 表内除法', '长度单位', '数据收集'],
  '三年级': ['多位数乘法 分数初步', '周长与面积', '简单统计表'],
  '四年级': ['四则运算 小数加减法', '角的度量 三角形', '条形统计图'],
  '五年级': ['小数乘除法 简易方程 分数加减法', '长方体与正方体', '折线统计图'],
  '六年级': ['分数乘除法 百分数 比与比例', '圆的面积 圆柱与圆锥', '扇形统计图'],
  '七年级': ['有理数 一元一次方程 二元一次方程组', '相交线与平行线 平面直角坐标系', '抽样调查'],
  '八年级': ['整式乘法 分式 二次根式 一次函数', '全等三角形 勾股定理 力与运动', '数据的集中趋势'],
  '九年级': ['一元二次方程 二次函数 反比例函数', '相似三角形 简单电路', '随机事件与概率'],
  '高一': ['集合 函数性质 指数与对数 三角函数', '匀变速直线运动 牛顿运动定律', '古典概型 算法基础'],
  '高二': ['数列 解析几何 导数', '电场 磁场 电磁感应', '条件概率 正态分布'],
  '高三': ['函数综合 应用导数求最值', '力学综合 电磁学综合', '统计建模'],
  '大一': ['极限 微积分 线性代数', '大学物理 工程制图', '程序设计'],
  '大二': ['概率论 数理统计', '电路分析 模拟电子技术 数字电子技术', '数据结构 单片机'],
  '大三': ['信号与系统 自动控制原理', '传感器原理 机器人运动学', '嵌入式系统 机器视觉'],
  '大四': ['系统建模 最优控制', '机器人系统集成', '工程实践 毕业设计'],
  '研一': ['矩阵分析 随机过程', '现代控制理论', '文献检索 研究选题'],
  '研二': ['状态估计 多传感器融合', '系统辨识', '实验设计 中期检查'],
  '研三': ['估计误差分析', '系统性能验证', '论文写作 学位答辩'],
};
Data seeds(String grade) => {
  for (final y in years.keys.take(years.keys.toList().indexOf(grade) + 1))
    y: {
      for (final (i, v) in years[y]!.indexed)
        ['数学与建模', '科学与工程', '信息与实践'][i]: v.split(' '),
    },
};

class GradePage extends StatefulWidget {
  final ValueChanged<String> submit;
  const GradePage(this.submit, {super.key});
  @override
  State<GradePage> createState() => _GradePageState();
}

class _GradePageState extends State<GradePage> {
  String? choice;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: 660,
          child: panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('你现在读几年级？'),
                const SizedBox(height: 8),
                sub('选择年级，建立初始知识图谱。往年内容仅作背景，掌握情况仍需验证。'),
                for (final group in [
                  ('小学', 0, 6),
                  ('初中', 6, 3),
                  ('高中', 9, 3),
                  ('本科', 12, 4),
                  ('硕士', 16, 3),
                ])
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        SizedBox(width: 52, child: sub(group.$1)),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final y
                                  in years.keys.skip(group.$2).take(group.$3))
                                ChoiceChip(
                                  label: Text(y),
                                  selected: y == choice,
                                  onSelected: (_) => setState(() => choice = y),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 28),
                sub(
                  choice == null
                      ? '以数理为主，高校采用机器人与自动化方向的示例课程。'
                      : '本年级 · ${years[choice]!.join(" ").replaceAll(" ", "、")}',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: choice == null
                      ? null
                      : () => widget.submit(choice!),
                  child: const Text('建立图谱并进入'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
