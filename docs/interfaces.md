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
| events.json | 18 个事件 | event（待建） |
| tutorial.json | 教程卡 | ui（待建） |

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

签名见协作说明 §4，此处只列 M0 状态：

| 文件 | M0 状态 | 负责任务 |
|---|---|---|
| economy.gd | `add / fixed_cost / avg_net_flow / income_sum / close_week / available_financing` 已有最小实现；`pay_costs / forecast_next_week` 为 stub | T1.1 |
| employee.gd | `create_employee`（含 `salary_formula`、总监擅长类型）、`hr_total / market_total` 已实现；其余 stub | T1.2–T1.5 |
| trait_resolver.gd | `resolve(emp, stat, base) -> float` stub | T1.6 |
| project.gd | 全部 stub | T2.1–T2.5 |
| reputation.gd | `change` 已实现（clamp + 日志）；其余 stub | T2.6 |
| father.gd | 全部 stub | T3.1–T3.3 |
| award.gd | stub，`rival_score` 返回 0 | T3.4 |
| market.gd | `init_heat` 已实现；`tick` stub | T4.1 |
| effect_resolver.gd | stub | T4.2 |
| event.gd | stub | T4.3–T4.4 |

## 8. WeekLog / SaveSystem

```gdscript
WeekLog.add(category:String, text:String, value=null, formula:="") -> void   # 写入 GameState.log
SaveSystem.autosave() -> bool      # user://save_auto.json，旧档复制为 save_auto.bak.json
SaveSystem.load_auto() -> bool
```
迁移 `migrate(v)` 与哈希校验由 qa 在 T6.1 实现。

## 9. 测试

- `tests/headless_520.gd`：M0 验收，520 周空跑、NaN 检查、存档往返；成功输出 `OK: 520 周通过`，退出码 0。
- `tests/sim/smoke.gd`：同上（协作说明 §2 要求的 smoke 入口）。
- 每个 agent 提交前必须让 smoke 通过。

## 10. M0 遗留疑问（待 lead 补文档）

1. 初始员工姓名、总监擅长类型的生成规则沿用候选人规则（姓名池待 T1.2 的 candidates.json）。
2. 存档 `version` 迁移策略待 T6.1 定义。
