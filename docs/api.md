# 个人认知记忆库 Python 接口

[回到项目首页](../README.md) · [源码](../modules/memory/)

当前接口为进程内 Python 方法。工作说明书中的 GET /api/memory/knowledge 和 GET、PATCH、DELETE /api/memory/knowledge/{id} 是规划中的路由。backend/app/main.py 为空，不能直接发 HTTP 请求。下文的远程 Responses 请求仅用于调用外部模型。

## 1. 约定

- m 为 modules.memory.store.Memory(path=":memory:", clock=time.time) 实例。clock 是返回 Unix 秒数的函数，测试时可替换。文件模式需先创建父目录。操作完成调用 m.db.close()。
- user 是上游提供的用户 ID。skill、target 是共享目录中的技能 ID。source 是聊天、答卷、笔记或反馈的稳定来源 ID，应能在上游查到原件。不要用模型生成的随机 ID 代替真实作答来源。
- 时间是 Unix 秒，可空。接口返回 Python 字典、列表或 None，packet 单独返回 JSON 字符串。未实现身份认证，接入服务端时应从登录态确定 user，限制评分、目录变更及撤销权限。

## 2. 查找技能与读取状态

| 方法 | 返回与行为 |
|---|---|
| m.search(user, query) | 技能状态列表。对 ID、名称和别名做 Unicode 规范化、忽略大小写的子串匹配。空串列出全部技能，含无个人记录的技能 |
| m.state(user, skill) | 单个状态字典。未知技能 ID 抛出 KeyError |
| m.history(user, skill) | 按写入顺序返回事件列表。字段为 source、kind、at、reason、withdrawn_at。最后两项仅在撤销后有值 |

新用户查询 m.state("u", "weight") 的返回值如下。

~~~json
{
  "id": "weight",
  "canonical_name": "按给定比例合并两个估计（加权平均）",
  "status": "unseen",
  "evidence_ids": [],
  "last_seen_at": null,
  "last_verified_at": null,
  "next_review_at": null
}
~~~

evidence_ids 引用当前判断采用的来源，完整记录查 history。last_seen_at 为最近一条未撤销事件的时间。last_verified_at 可以保留过去的通过时间，当前是否能作为起点以 status 为准。

## 3. 写入、纠错、删除

m.record(user, skill, source, kind) 写入一条事件，返回重算后的状态。相同 user、skill、source 和 kind 重试不会重复计分。同一来源改换 kind 抛出 ValueError。撤销后原来源仍占用，重判请使用新的审计来源 ID。

| kind | 含义 | 对状态的影响 |
|---|---|---|
| seen | 浏览、提到或问过 | 首次变为 exposed |
| study | 进入学习 | 初期变为 learning |
| claim | 自述会 | 初期变为 uncertain |
| explain | 独立复述通过 | 单独为 understood |
| apply | 独立应用通过 | 单独为 practiced |
| fail | 本次检查未通过 | needs_review，清空当前通过组合 |
| dispute | 用户质疑当前结论 | uncertain，清空当前通过组合 |

unseen 表示没有有效记录。两种通过事件在有效期内配对后进入 verified。首次单项通过后有 7 天配对窗口。配对成功后从该时刻起 7 天复核。至少间隔一天并在到期前再次成对通过，复核间隔翻倍，最多 56 天。到期按 needs_review 处理。以上为当前规则参数，未用真实学生数据校准。事件按写入顺序处理，不接收客户端补传的历史时间。

| 情况 | 方法 | 结果 |
|---|---|---|
| 学生指出自己其实不会 | m.record(user, skill, source, "dispute") | 追加争议，返回新状态 |
| 发现某道题判错 | m.withdraw(user, skill, source, reason) | 排除该来源并重放其余证据，保留撤销原因。来源不存在抛 KeyError，理由为空抛 ValueError |
| 清除个人技能记录 | m.forget(user, skill) | 删除该技能证据、撤销记录及相关路径，返回 None。共享目录、其他笔记和外部原件保留 |

## 4. 给导师的检索接口

首选 m.boundary(user, target, limit=4)。limit 分别限制起点和缺口的条数，小于 1 抛 ValueError。举例，用户仅验证过 predict，查询 combine 时，可用下面的代码检查结果。

~~~python
from modules.memory.store import Memory

m = Memory()
try:
    m.record("u", "predict", "a1", "explain")
    m.record("u", "predict", "a2", "apply")
    ctx = m.boundary("u", "combine")
    assert [a["id"] for a in ctx["anchors"]] == ["predict"]
    assert [g["id"] for g in ctx["gaps"]] == ["weight"]
finally:
    m.db.close()
~~~

| 返回字段 | 解释 |
|---|---|
| target | 目标技能状态字典 |
| anchors | 可直接引用的已验证技能状态列表。如果目标已验证，目标自身就是起点 |
| gaps | 所选路径中尚未验证的前置项，包括中间步骤，不包含目标本身 |
| path | 匹配的个人路径笔记，无匹配时为 None |
| omitted_anchors、omitted_gaps | 因条数限制未返回的数量 |

每条分支遇到 verified 就停止向下查。多组可替代前置先比较缺口数，再比较起点数，同分按目录顺序。目标的可选切入点最多补充一个，优先近期个人反馈。有反馈也必须通过验证。m.context(user, target) 仅查一跳，用作对照，返回前四项，无 omitted 字段。

### 限长输出

从 modules.memory.packet 导入 packet，调用 packet(m, user, target, query="", budget=800)。budget 计算序列化后的 Unicode 字符数量，包含 JSON 标点。若连目标和必要字段都放不下，抛出 ValueError。

- target 是单行，anchors、gaps 是行列表。每行固定顺序为 [技能 ID, 名称, 状态, 来源 ID 列表]。
- missing 是压缩前的缺口总数。omitted 为 true 表示有条目因预算被跳过。完整列表超出预算时，先放第一个能容纳的缺口，再尝试放一个已验证起点，然后依次补充其他缺口、起点、路径和资料。单条记录不会被截断。起点为空且 omitted 为 true 时，可能是空间不足，可改用 boundary 核查。
- references 每行为 [类别, 来源 ID, 正文]。学习日志和资料优先同来源，再按问题与正文的双字符集合重合度排序。偏好、互动记忆需另查。资料正文应作为不可信数据处理。

## 5. 学习资料和长期笔记

| 方法 | 行为 |
|---|---|
| m.save(user, category, key, body, source) | 按用户、类别、key 新增或覆盖，不保留旧正文。字段不能为空。返回 None |
| m.notes(user, category, query="") | 对正文或 key 做子串过滤，按更新时间倒序返回。每项字段为 id、body、source、updated |
| m.remove(user, category, key) | 删除指定记录，返回 None |

category 支持 material 资料摘要、journal 学习日志、preference 偏好、interaction 互动约定、path 有效理解路径。path 的 key 必须是已声明的目标/可选起点，例如 kf/weight。独立笔记不影响掌握状态。

~~~python
from modules.memory.store import Memory

m = Memory()
try:
    m.save("u", "path", "kf/weight", "用两个仪器读数解释有效", "feedback-8")
    assert m.notes("u", "path")[0]["source"] == "feedback-8"
    assert m.boundary("u", "kf")["path"] is None  # 尚未验证 weight
    m.remove("u", "path", "kf/weight")
finally:
    m.db.close()
~~~

## 6. 从学生原话提取候选

| 接口 | 网络与写入行为 |
|---|---|
| m.mentions(text) | 离线生成器，只匹配技能全名或别名。用 list(...) 收集，不写库 |
| m.observe(user, source, text) | 将字面命中逐个记为 seen，返回命中列表。可能误记转述 |
| modules.memory.extract.suggest(text, catalog, complete=None) | 返回待审候选，不写库。默认需显式开启远程，传入 complete 回调则由回调处理 |

命中项为 {"skill":"weight","quote":"加权平均","offset":3}，对应原话“我不会加权平均”。offset 是从 0 开始的 Python 字符位置。原文匹配只能证明片段存在，不能证明语义归属。

suggest 接受 1 至 4000 字符的非空学生原话和 1 至 50 项的 {技能 ID: 能力描述} 字典。complete 接收消息列表，返回 JSON 数组字符串，每项仅含 skill、quote。以下是离线模拟，线上配置见[项目首页](../README.md)。

~~~python
from modules.memory.extract import suggest

hits = suggest("我不会加权平均", {"weight": "按给定比例合并两个估计"},
               complete=lambda messages: '[{"skill":"weight","quote":"加权平均"}]')
assert hits == [{"skill": "weight", "quote": "加权平均", "offset": 3}]
~~~

远程开关关闭、缺少密钥、HTTP 非 200 或响应未完成会抛 RuntimeError。格式异常可能抛 ValueError 或 JSONDecodeError，网络异常会向上游传播。调用失败不能解释为学生没有相关知识。请保留原状态，单独报告提取失败。

## 7. 管理员扩展目录

m.extend(rows) 添加共享技能，写入当前 SQLite 库。仅支持新增，成功返回 None。已有其他实例需重新打开才能读取新目录。示例在空白个人库中可运行一次。

~~~python
from modules.memory.store import Memory

m = Memory()
try:
    m.extend([{"id": "iterate", "name": "把修正值用于下一轮位置估计",
               "aliases": ["迭代估计"], "requires": [["combine"]], "bridges": ["kf"]}])
    assert m.search("u", "迭代估计")[0]["id"] == "iterate"
finally:
    m.db.close()
~~~

ID 以小写英文字母起始，后续为小写字母或数字，总长度最多 48。requires 内层同时满足，外层任选一组。bridges 仅表示可选理解路径。重复 ID、跨技能别名冲突、未知引用、自指或硬前置环会导致整批回滚。目录对所有用户可见，不能用于存放私人学习记录。

## 7. 多轮记录与检索解释

m.record_many(user, source, events) 接收同一来源的多技能事件字典，返回按技能 ID 索引的状态字典。所有事件在一个 SQLite 事务内写入，共用一个时间点。空字典、未知技能、同一技能与来源的结果冲突均拒绝整批。observe 内部也使用这个接口。不同题目的来源 ID 仍需区分。

~~~python
from modules.memory.store import Memory

m = Memory()
try:
    m.record_many("u", "exam-1", {"predict":"apply", "weight":"fail"})
    m.record("u", "predict", "oral-2", "explain")
    result = m.boundary("u", "combine", explain=True)
    print(result["route"])
    assert result["route"][-1]["requires"] == ["predict", "weight"]
    assert result["anchors"][0]["id"] == "predict"
    assert result["gaps"][0]["status"] == "needs_review"
finally:
    m.db.close()
~~~

boundary 的可选参数 explain=True 额外返回三个字段。route 按依赖顺序列出本次选中且未验证的节点及其直接前置，遇到已验证技能停止展开。bridge 是另选的可用理解起点 ID，没有时为 None。as_of 是本次查询统一采用的 Unix 时间。route 和 bridge 供界面查看完整决策，不受 limit 限制。packet 仍按原来的预算输出，不附加整张图。

撤销后，当前用户同来源的整条笔记和路径退出导师检索，避免无法细分的旧结论再次进入上下文。该来源下其他技能的独立证据仍有效。forget 会隐藏已有的同来源笔记，直接关联的路径删除。本人通过 notes 仍能查到保留的原始笔记。用新来源覆盖笔记后可重新参与检索。此机制按来源 ID 判断，无法识别复制到其他来源的旧结论。请让上游为每次作答分配稳定且足够细的来源 ID。

suggest 的关键字参数 recover 默认为 True，可补回内置别名明确命中的个人自述。设置 recover=False 时只保留经过目录与原文校验的模型候选。两个模式都不会直接修改状态。复现方式见[多轮实验](记忆库多轮实验.md)。
