# 接口汇总（M0，tag `m0`）

> 由 lead 在 M0 生成。签名来自 [AI多Agent协作开发说明.md](AI多Agent协作开发说明.md) §4，字段来自 [M01 §2](modules/01_核心状态与周结算.md)。修改任何签名、字段、配置键名都必须先提交「变更请求」给 lead。

## 1. 目录与 Autoload

工程根目录：`game/`（运行：`godot --headless --path game -s res://tests/headless_520.gd`）。

`project.godot` 中的 Autoload 顺序（不得调换，Config、Rng 必须最先）：

| 顺序 | 单例 | 文件 | 说明 |
|---|---|---|---|
| 1 | `Config` | core/config.gd | 加载并校验 data/*.json |
| 2 | `Rng` | core/rng.gd | 唯一随机源 |
| 3 | `WeekLog` | core/week_log.gd | 结算日志 |
| 4 | `GameState` | core/game_state.gd | 唯一单局状态 |
| 5 | `Systems` | core/systems.gd | System 注册表 |
| 6 | `Commands` | core/commands.gd | 玩家命令入口 |
| 7 | `TimeController` | core/time_controller.gd | 唯一推进时间入口 |
| 8 | `SaveSystem` | save/save_system.gd | 存档 |

## 2. Config

```gdscript
Config.get_value(path:String, default:Variant=null) -> Variant   # "<文件>.<键路径>"，数组下标可写成数字
Config.has_value(path:String) -> bool
Config.reload() -> void
Config.errors: Array            # 校验失败信息，非空即为配置错误
```
- 文档中的 `Config.get()` 与 Node 内置方法冲突，统一使用 `get_value()`。
- 必填字段在 `config.gd` 的 `REQUIRED` 中登记；缺失时 `push_error` 并写入默认值。
- 新增配置键：在对应 json 中添加；若为必填，同时提交变更请求加入 `REQUIRED`。

### 配置文件归属
| 文件 | 内容 | 负责 |
|---|---|---|
| initial.json | 初始属性、办公室、初始员工 | lead |
| balance.json | 产出、状态、压力、招聘、外包、专家、解雇、市场、尾部曲线等 | lead（修改需批准） |
| rarity.json | 稀有度能力/薪资/概率/品质偏移 | employee |
| father.json | 审核周、审核参数、奖励 | father |
| genres.json | 类型列表与名称 | event |
| traits.json / candidates.json | 特质、候选人模板 | employee（待建） |
| project_sizes.json / channels.json / pricing.json | 体量、渠道、定价 | project（待建） |
| events.json | 18 个事件 | event（已建） |
| text/<类型>/*.json | 纯展示文本（events/news/father/comments/employees/projects/tips），由 TextDB 加载 | lead（M8） |
| tutorial.json | 教程卡 | ui（已建） |

## 3. Rng

```gdscript
Rng.set_seed(s:int) -> void
Rng.get_state_dict() -> Dictionary      # {seed:String, state:String}（字符串保存 64 位精度）
Rng.set_state_dict(d:Dictionary) -> void
Rng.randf(tag:="") -> float
Rng.randf_range(a, b, tag:="") -> float
Rng.randi_range(a, b, tag:="") -> int
Rng.chance(p:float, tag:="") -> bool
Rng.weighted_pick(items, weight_key:="weight", tag:="") -> Variant
    # items 为 Array[Dictionary]：按 weight_key 取权重，返回元素
    # items 为 Dictionary（键 -> 权重）：返回键
    # 总权重 <= 0 返回 null
Rng.draw_log: Array                     # "[rng] tag=value"，最多保留 2000 条
```
**每次调用都必须带 tag。** 禁止使用全局 `randi()` / `randf()`。

## 4. GameState

字段与 M01 §2 完全一致：`version, seed, rng, week_index, phase, lose_reason, company, employees, candidates, projects, ledger, weekly_summary, market, events, awards, audits, pending_choice, tutorial_seen, recruit, week_actions, log, next_id`。

M4 新增字段：
- `market.mods`：`Array[{genre, delta, until}]`，事件临时热度修改，到期由 `market.tick()` 恢复。
- `events.timed`：`Array[{target:"rent", delta, until}]`，租金类定时效果，到期由 `effect_resolver.expire()` 恢复。
- `employee.event_flags`：`{week, zero?, boost?}`，E04 下周产出 0 / E05 下周产出 ×1.5。
- `pending_choice`：`{type:"event", event_id, emp_id, options}`，事件选择型（E07）；type 为 `"reward"` 时是父亲奖励三选一。

```gdscript
GameState.new_game(seed:int) -> void     # 读 initial.json，生成 7 名初始员工，调用 market.init_heat()
GameState.to_dict() -> Dictionary        # 含 rng 的 seed/state
GameState.from_dict(d:Dictionary) -> void   # 缺失字段用默认值
GameState.new_id() -> int                # 自增 ID，所有实体只存 id 引用
GameState.year() -> int                  # ceil(week_index/52)
GameState.week_of_year() -> int          # (week_index-1)%52+1
GameState.reset_week_actions() -> void
```
信号：`state_changed()`、`game_over(reason)`、`game_won(result)`、`tutorial_trigger(key)`；`week_settled(summary)` 在 TimeController 上。

初始员工说明：生成时 `familiar_weeks` 直接置为熟悉期周数（开局即可产出）、`hire_week = 0`。

## 5. TimeController

```gdscript
TimeController.end_week() -> Dictionary  # {ok, reason, summary}
```
顺序严格按 M01 §3（步骤 0 前置校验 + 1–13）。第 10 步：`week_of_year == 52` 时先 `award.run()`，若 `week_index ∈ father.audit_weeks` 再 `father.audit()`。每步开头写一条 `settle` 日志。

## 6. Commands

全部返回 `{ok:bool, reason:String}`（可附加其他键）。`phase != "playing"` 时统一拒绝。

| Commands | 转发到 |
|---|---|
| `hire(cand_id, raise=false)` | employee.cmd_hire |
| `fire(emp_id)` | employee.cmd_fire |
| `set_outsource(emp_id, on)` | employee.cmd_set_outsource |
| `hire_expert(role, tier, project_id)` | employee.cmd_hire_expert |
| `refresh_site()` | employee.cmd_refresh_site |
| `create_project(name, genre, size, director_id)` | project.cmd_create |
| `assign(emp_id, project_id, kind)` | project.cmd_assign |
| `set_overtime(project_id, on)` | project.cmd_set_overtime |
| `launch(project_id, price_tier, marketing, channel)` | project.cmd_launch |
| `choose_reward(id)` | father.cmd_choose_reward |
| `resolve_choice(option)` | event.cmd_resolve_choice |
| `end_week()` | TimeController.end_week |

## 7. Systems 注册表

通过 `Systems.economy / employee / project / reputation / father / award / event / market / trait_resolver / effect_resolver` 调用；测试时可直接替换成 mock：`Systems.economy = MockEconomy.new()`；`Systems.reset()` 恢复真实实现。各 System 为 `RefCounted`，System 之间不互相持有引用。

签名见协作说明 §4，此处只列 M0 状态（M1–M3 已实现，M4 签名如下）：

### M4 新增接口签名

```gdscript
# market.gd（T4.1）
market.init_heat() -> void                       # 每类 rand(heat_init_min, heat_init_max)，初始化 market.mods=[]
market.tick() -> void                            # 步骤 9：先恢复到期临时修改；heat_period 的倍数周漂移+回归+clamp
market.drift_formula(h, r, k, lo, hi) -> float   # static：h+=r；h+=(1-h)*k；clamp(lo,hi)
market.mod_sum(g) -> float                       # 类型 g 的生效临时修改总和
market.add_temp(genre, delta, duration, reason) -> void   # 临时修改热度，duration 周后恢复
market.heat_of(g) -> float                       # 类型 g 当前热度
market.label(h) -> float -> String                # heat_labels 表：≥1.15 火热 / ≥0.95 正常 / ≥0.85 冷门 / 其余 低迷

# effect_resolver.gd（T4.2）
effect_resolver.apply(effect, ctx) -> void       # {target, op, value, duration}；可选 base、cond/else_value
effect_resolver.value_of(effect, ctx) -> float   # cond 不满足取 else_value；base 时 value×stat(base)
effect_resolver.stat(key, ctx) -> float          # fixed_cost / week_sales / cash_weeks / last_quality
effect_resolver.cap_loss(loss, cash, ratio) -> float   # static：min(loss, cash×ratio)
effect_resolver.favor_delta(cur, v, floor_v) -> float   # static：好感最低保留 floor
effect_resolver.expire() -> void                 # 步骤 8 开头：events.timed 到期恢复（租金）

# event.gd（T4.3–T4.4）
event.defs() -> Array
event.find_def(id) -> Dictionary
event.roll() -> void                             # 步骤 8：chance 触发，weighted_pick 后 fire
event.candidates() -> Array                      # 全池 - 冷却 - 本周互斥组 - 新手期 severe - 条件不满足；
                                                 # 审核周且已失败 max_fails-1 次只保留正面；审核周不出选择型
event.weight_of(ev, streak) -> float             # 连续 ≥streak_n 次负面后，正面/中性权重 ×streak_mult
event.cond_ok(cond) -> bool                      # phase/has_launched/min_fame/min_emps/min_week/rarity
event.fire(ev) -> void                            # 记冷却/互斥组/neg_streak；选择型写 pending_choice(type="event")
event.cmd_resolve_choice(option) -> Dictionary   # 校验 pending_choice，apply 选项效果，清空 pending_choice
```

M4 事件规则（`events.rules.*`，来自 events.json）：`chance=0.35`、`cooldown=26`、`newbie_weeks=4`、`streak_n=2`、`streak_mult=2.0`、`cash_loss_ratio`、`favor_floor`。

| 文件 | M4 状态 | 负责任务 |
|---|---|---|
| economy.gd | 已实现 | T1.1 完成 |
| employee.gd | 已实现（含 `event_flags`） | T1.2–T1.5 完成 |
| trait_resolver.gd | 已实现 | T1.6 完成 |
| project.gd | 已实现 | T2.1–T2.5 完成 |
| reputation.gd | 已实现 | T2.6 完成 |
| father.gd | 已实现 | T3.1–T3.3 完成 |
| award.gd | 已实现 | T3.4 完成 |
| market.gd | 已实现 T4.1：`init_heat / tick / drift_formula / mod_sum / add_temp / heat_of / label` | T4.1 完成 |
| effect_resolver.gd | 已实现 T4.2：`apply / value_of / stat / cap_loss / favor_delta / expire` | T4.2 完成 |
| event.gd | 已实现 T4.3–T4.4：`roll / candidates / weight_of / cond_ok / fire / find_def / cmd_resolve_choice` | T4.3–T4.4 完成 |

## 8. WeekLog / SaveSystem

```gdscript
WeekLog.add(category:String, text:String, value=null, formula:="") -> void   # 写入 GameState.log
SaveSystem.autosave() -> bool      # user://save_auto.json，旧档复制为 save_auto.bak.json；写后读回文本哈希校验
SaveSystem.load_auto() -> bool     # 解析 → migrate(v) → GameState.from_dict
SaveSystem.migrate(d:Dictionary) -> Dictionary   # version < CURRENT_VERSION 时迁移（链尾追加新版本）
SaveSystem.state_hash(d:Dictionary) -> int       # 规范化（数值统一 float）后的哈希
```
- 注：Godot 的 `JSON.parse_string` 对浮点有精度损失，哈希校验按「文件文本哈希」实现（防磁盘损坏）；`state_hash` 为规范化内存哈希，供调试比对。
- 调试面板：`ui/debug/debug_panel.gd`（F12，仅 debug 构建）：加资金、设置属性、跳周、生成指定品质项目并直接上线、真实能力/Bug、rng 日志、导出状态 JSON。
- 无头模拟：`tests/sim/run_sim.gd -- --seed=N --strategy=quality|greedy|idle`，输出 `user://sim_<strategy>_<seed>.csv`（每周 cash/fame/rep/审核分）。

## 9. 测试

- `tests/headless_520.gd`：M0 验收，520 周空跑、NaN 检查、存档往返；成功输出 `OK: 520 周通过`，退出码 0。
- `tests/sim/smoke.gd`：同上（协作说明 §2 要求的 smoke 入口）。
- 每个 agent 提交前必须让 smoke 通过。

## 10. M0 遗留疑问（待 lead 补文档）

1. 初始员工姓名、总监擅长类型的生成规则沿用候选人规则（姓名池待 T1.2 的 candidates.json）。
2. 存档 `version` 迁移策略待 T6.1 定义。
M5 事件规则（`events.rules.*`，来自 events.json）：`chance=0.35`、`cooldown=26`、`newbie_weeks=4`、`streak_n=2`、`streak_mult=2.0`、`cash_loss_ratio`、`favor_floor`。

### M5 UI 契约（09_界面与教程.md）

```text
ui/main.tscn（Main Control）
├─ top_bar（ui/top_bar.gd）：年/周、资金（cash_warning 时红字）、预计净流量、知名度、声誉、风评、父亲好感、下次审核+预估分、[结束本周]
├─ TabContainer：项目 | 员工 | 招聘 | 财务 | 公司 | 帮助
└─ 弹窗（ui/popups/*.gd，PanelContainer，默认隐藏）
    week_summary / launch_panel / reward_choice / event_choice / award_popup / game_over / tutorial
```

- 页签脚本（`ui/tabs/tab_*.gd`，extends Control）：程序化构建；`refresh()` 在 `GameState.state_changed` 时由 main.gd 调用。
- 弹窗方法：`week_summary.show_summary()`、`launch_panel.show_for(project_id)`、`reward_choice.show_reward()`、`event_choice.show_event()`、`award_popup.show_awards(new)`、`game_over.show_over(reason)/show_victory(result)`、`tutorial.show_card(key)`。
- UI 只读 GameState、只调 Commands；预估值调 Systems 接口（`economy.avg_net_flow/cash_warning`、`father.preview_score`、`project.preview_launch`、`market.heat_of/label`）。
- 教程触发：GameState 发 `tutorial_trigger`（start），main.gd 在命令后检查 hire/familiar/project/test/launch/settle/cashflow/audit 并写 `tutorial_seen`。

M5 实现文件清单：`ui/main.gd`、`ui/top_bar.gd`、`ui/tabs/tab_project.gd`、`tab_employee.gd`、`tab_recruit.gd`、`tab_finance.gd`、`tab_company.gd`、`tab_help.gd`、`ui/popups/week_summary.gd`、`launch_panel.gd`、`reward_choice.gd`、`event_choice.gd`、`award_popup.gd`、`game_over.gd`、`tutorial.gd`、`data/tutorial.json`、`tests/unit/test_m5.gd`。

### M8 文本资源

```gdscript
TextDB.pick(cat, key, vars={}, fallback="") -> String   # Rng 带 tag 抽取，替换 {var}
TextDB.pick_n(cat, key, n, vars={}) -> Array
TextDB.pick_stable(cat, key, key_id, vars={}) -> String  # 不消耗 Rng，UI 展示用
TextDB.has_pool(cat, key) -> bool / pool(cat, key) -> Array / errors: Array
```
- Autoload 第 9 位 `TextDB`（core/text_db.gd），加载 `data/text/<类型>/*.json`，格式 `{"pools": {key: [文本]}}`。
- events.json 扩充至 E01–E30（E19–E30 仅用现有 target/op）。
- 接入：事件弹窗标题/描述/按钮文案；项目页已上线项目显示社区评论（纯展示）。

### M6/M7 补充

- 调试面板：`ui/debug/debug_panel.gd`（F12，仅 debug 构建）：加资金、设置属性、跳周、生成指定品质项目并直接上线、真实能力/Bug、rng 日志、导出状态 JSON。
- 无头模拟：`tests/sim/run_sim.gd -- --seed=N --strategy=quality|greedy|idle` → `user://sim_<strategy>_<seed>.csv`（每周 cash/fame/rep/审核分）+ stdout 报告（审核通过数、每次上线品质/首周、第 1 作与第 3 年后首周对比）。
- 像素占位图：`assets/pixel/*.png`（8×8 图案放大 4 倍，统一调色板）；生成器 `tools/gen_pixel_art.gd`（`godot --headless -s res://tools/gen_pixel_art.gd`）。
- 平衡调参只改 `data/*.json`，过程与结果见 [平衡日志.md](平衡日志.md)。
