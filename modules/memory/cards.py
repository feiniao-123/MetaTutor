"""Shared catalog. Alternatives are OR, members of one tuple are AND."""
CARDS = {
    "mul": ("用连加解释正整数乘法", ()),
    "pow": ("把正整数次幂展开成连乘", (("mul",),)),
    "weight": ("按给定比例合并两个估计（加权平均）", ()),
    "bayes": ("用新证据更新原有判断（贝叶斯更新）", ()),
    "predict": ("根据位置和速度预测下一刻位置", ()),
    "kf": ("解释一维卡尔曼滤波为何反复预测和修正", ()),
    "combine": ("用给定权重计算一次位置修正", (("predict", "weight"),)),
}
# Optional entry points, never mandatory prerequisites.
BRIDGES = {"kf": ("weight", "bayes", "predict")}

ALIASES = {
    "mul": ["乘法", "连加"], "pow": ["幂次方", "乘方", "次幂"],
    "kf": ["卡尔曼滤波", "Kalman filter"], "weight": ["加权平均"],
    "bayes": ["贝叶斯更新", "贝叶斯推断"], "predict": ["位置预测"],
    "combine": ["位置修正"],
}
