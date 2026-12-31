# MetaTutor

MetaTutor 是面向大学生的个人学习助手。Windows 主控现已通过本地进程连接 Python 认知记忆库，支持编辑个人知识图谱和预览导师检索结果。运行 `.\build-windows.ps1` 可测试并打包桌面应用，详见[主控与图谱使用说明](frontend/README.md)。以下内容介绍独立的 Python 记忆模块。

记忆库回答三个问题。学生这次可以从哪一步开始？哪些前提还缺证据？系统根据哪次作答得到这个判断？导师负责决定怎么讲、怎么考，记忆库不生成讲解，也不判卷。

例如，学生问“卡尔曼滤波是什么”。如果他通过了加权平均的复述和应用检查，记忆库会把加权平均作为可用起点。后来他在一道变式题中出错，这个起点就会退出推荐。之前的成功记录仍可追溯。若发现是题目判错了，撤销那条错误记录即可重新计算。

[多轮实验与性能](docs/记忆库多轮实验.md) · [Python 接口与数据格式](docs/api.md) · [设计取舍](docs/记忆库设计与联调.md) · [实验与限制](docs/记忆库实验与接口.md) · [团队分工](docs/工作说明书.md)

## 1. 本地运行

在 Windows PowerShell 中进入项目根目录。已用 Python 3.12 验证，离线部分只用标准库，无需安装依赖、配置密钥或启动数据库。下面使用这台电脑的 Python 路径，其他机器可将第一行的路径换为本机 Python。

~~~powershell
$python = "$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe"
Set-Location D:\github_download\MetaTutor
& $python -m modules.memory.demo
& $python -m modules.memory.benchmark
& $python -m unittest discover -s tests -p "test_memory*.py"
~~~

- demo 展示四个学生查询同一目标，随后让其中一人答错，打印新的起点和历史依据。
- benchmark 比较“提到过就选”、单跳验证、多跳验证。输出依次是正确起点数、误选数、漏选数、整组匹配场景数。
- unittest 运行离线测试。三条命令均不使用正式学生数据。

## 2. 从一次作答到下一次检索

以下代码可在项目根目录的 Python 环境直接执行。示例中的两条通过事件模拟上游测评结果。用户自己说“我会了”只能记为 claim。

~~~python
from modules.memory.store import Memory
from modules.memory.packet import packet

m = Memory()
try:
    user = "student-01"
    m.observe(user, "chat-1", "我想学卡尔曼滤波")
    print(m.boundary(user, "kf")["anchors"])  # []

    m.record(user, "weight", "quiz-1", "explain")
    m.record(user, "weight", "quiz-2", "apply")
    result = m.boundary(user, "kf", explain=True)
    print(result["bridge"])  # weight
    print([(x["id"], x["status"]) for x in result["anchors"]])
    # [('weight', 'verified')]
    print(packet(m, user, "kf", query="小车位置", budget=500))

    m.record(user, "weight", "quiz-3", "fail")
    print(m.boundary(user, "kf")["anchors"])  # []
    m.withdraw(user, "weight", "quiz-3", "标准答案录入错误")
    print(m.state(user, "weight")["status"])  # verified
finally:
    m.db.close()
~~~

**保存到下一次启动**需要指定数据库文件。默认 Memory() 只在当前连接中保留数据。以下写法从项目根目录建立本地库，用完执行 m.db.close()。

~~~python
from pathlib import Path
from modules.memory.store import Memory

folder = Path("data/database")
folder.mkdir(parents=True, exist_ok=True)
m = Memory(folder / "memory.sqlite")
m.db.close()
~~~

## 3. 模块间怎么对接

| 调用方 | 传入 | 调用 | 得到 |
|---|---|---|---|
| 主控或记忆查看页 | 当前用户、查询词 | search、state、history | 匹配的技能、状态和证据来源 |
| 导师 | 用户、目标技能 ID | boundary | 已验证起点、前置缺口、个人有效路径 |
| 导师拼接提示词 | 用户、目标、问题、字符预算 | packet | 限长 JSON 字符串 |
| 测评模块 | 用户、技能、作答来源、结果 | record | 更新后的技能状态 |
| 用户纠错入口 | 技能、争议或错判原因 | record(..., "dispute") 或 withdraw | 标记存疑或撤销单条证据后重算 |
| 资料、学习日志、陪伴模块 | 用户、类别、记录 ID、正文、来源 | save、notes、remove | 保存、查询或删除个人记录 |

统一使用稳定的技能 ID。内置目录有 **7 个示例技能**，可由管理员使用 extend 扩展。自然语言问题需先匹配目标，search 可能返回多个结果，调用方需确认目标后再查 boundary。

| ID | 能力 | 关系 |
|---|---|---|
| mul | 用连加解释正整数乘法 | 基础节点 |
| pow | 把正整数次幂展开成连乘 | 需要 mul |
| weight | 按比例合并两个估计 | 基础节点 |
| bayes | 用新证据更新判断 | 基础节点 |
| predict | 根据位置和速度预测下一刻位置 | 基础节点 |
| combine | 用给定权重计算一次位置修正 | 同时需要 predict 和 weight |
| kf | 解释一维卡尔曼滤波为何反复预测和修正 | weight、bayes、predict 是可选切入点 |

**读取结果时注意**，kf 的起点和缺口同时为空，表示系统没有可引用的已验证起点，目录也没为这个目标规定硬性前提。导师不能由此推断学生基础齐全。熟练掌握上层技能也不会自动把下层技能标成已掌握。

## 4. 可选的模型提取

离线 observe 直接按名称和别名写入接触事件，可能命中转述。需要理解对话语境时，可改用 extract.suggest 获取候选，经审核后写入。两者是独立入口。

远程客户端向 **https://superapi.buzz/v1/responses** 发送学生片段和候选技能目录，配置模型为 gpt-6.2-sol。它优先读取 SUPERAPI_API_KEY，缺失时回退到 OPENAI_API_KEY。请确保密钥属于该站点。项目不自动读取 .env，密钥由运行环境提供。

以下命令会产生 12 次模型请求，可能计费。只发送合成样例。运行前确保当前进程已有该站点专用密钥。

~~~powershell
if (-not $env:SUPERAPI_API_KEY) { throw "请先配置 SUPERAPI_API_KEY" }
$old = $env:METATUTOR_ALLOW_REMOTE
try {
    $env:METATUTOR_ALLOW_REMOTE = "1"
    & $python -u -m modules.memory.live_check
} finally {
    $env:METATUTOR_ALLOW_REMOTE = $old
}
~~~

## 5. 目录与维护入口

~~~text
MetaTutor/
├─ modules/memory/
│  ├─ store.py         SQLite、证据读写、笔记、单跳查询
│  ├─ cards.py         内置技能、别名和可选理解起点
│  ├─ graph.py         目录校验、扩展、字面匹配和多跳检索
│  ├─ evidence.py      重放事件，计算掌握状态和复核时间
│  ├─ extract.py       可选模型提取、原文检查和否定自述补查
│  ├─ packet.py        筛选资料并生成限长 JSON
│  ├─ demo.py          四人同题演示
│  ├─ benchmark.py     15 个离线对照场景
│  ├─ budget_benchmark.py  短上下文的起点与缺口保留对照
│  ├─ replay_benchmark.py  重复提及的状态读取耗时
│  ├─ holdout.py        独立提取样例
│  ├─ paired_eval.py    复用同一份模型回复比较补查效果
│  └─ live_check.py    12 个联网提取场景
├─ tests/              test_memory*.py，含 180 天连续学习回放
├─ docs/               团队分工、接口、设计与实验
├─ backend/app/main.py 后端入口占位
├─ modules/            agent、teaching、multimodal 为预留目录
├─ shared/             interfaces、schemas、prompts 为预留目录
└─ data/               本地数据目录，文件库需要调用方指定路径
~~~

## 6. 验证范围与未完成项

离线回归的 15 个手工场景中，三种策略分别完全匹配 5、12、15 个场景。联网提取首次扩展测试完全匹配 10/12，补充明确否定自述的规则后同组复测为 12/12。后者包含模型和规则共同作用，不能推算真实学生的学习效果或线上准确率。

当前数据来自调用方，记忆库不验证作答是否独立，也不保存来源原件。用户 ID 用来筛选记录，尚无登录和角色权限。资料按来源和相邻双字符重合度筛选，未接入向量数据库。复核时间由事件计算，尚无定时通知。FastAPI、Flutter、工具执行、导师讲解与判卷均未在这个仓库接通。
