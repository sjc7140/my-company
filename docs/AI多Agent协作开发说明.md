# AI 多 Agent 并行协作开发说明

> 这份文档写给参与开发的 AI agent。每个 agent 开工前都必须完整阅读本文、[00_全局设计文档.md](00_全局设计文档.md)、自己负责的模块子文档，以及 [开发流程.md](开发流程.md)。

## 1. 角色
| Agent | 负责 | 可写目录 | 只读 |
|---|---|---|---|
| **lead（协调者）** | M0 骨架、接口签名、任务分配、集成、合并、冲突仲裁 | 全部 | — |
| core | M01 GameState/TimeController/Rng/Commands | core/ | data/ docs/ |
| economy | M02 | systems/economy.gd、tests/unit/test_economy.gd | 其余 |
| employee | M03 + TraitResolver | systems/employee.gd、systems/trait_resolver.gd、data/traits.json、data/candidates.json、data/rarity.json | 其余 |
| project | M04 + M05 | systems/project.gd、systems/reputation.gd、data/project_sizes.json、data/channels.json、data/pricing.json | 其余 |
| father | M06 + M08 | systems/father.gd、systems/award.gd、data/father.json | 其余 |
| event | M07 + EffectResolver | systems/event.gd、systems/market.gd、systems/effect_resolver.gd、data/events.json、data/genres.json | 其余 |
| ui | M09 | ui/、data/tutorial.json | 其余 |
| qa | M10 测试与模拟、存档 | save/、tests/ | 其余 |

**写入边界是硬规则**：只能修改自己可写的文件。如需改别人的文件或共享文件（GameState 字段、Config 键名、`balance.json`、接口签名），必须提交「变更请求」给 lead。

## 2. 工作流
1. lead 完成 M0：骨架、全部 stub、`docs/interfaces.md`，然后打 tag `m0`。
2. lead 按开发流程中的里程碑分派任务，每个任务说明：编号、模块文档章节、验收条目。
3. 各 agent 在自己的分支 `agent/<name>/<任务号>` 上开发（或在独立工作目录中开发）。
4. 完成后先自测：单元测试 + `tests/sim/smoke.gd`（520 周空跑）。
5. 向 lead 提交完成报告（格式见 §6）。
6. lead 合并到 `main` 并运行全部测试；失败时退回原 agent。
7. 同一时间，一个文件只能有一个 agent 在改。

## 3. 共享契约（不得私自修改）
- GameState 字段：见 M01 §2。新增字段需要提交变更请求，由 lead 统一添加并给出默认值和存档迁移。
- 结算顺序：见 M01 §3。
- 金钱单位“万”、属性 clamp、统一 Rng、通过 Commands 修改状态、日志格式。
- 配置键名：`<文件>.<键路径>`，例如 `balance.output.dev_rate`。

## 4. 接口签名（M0 由 lead 生成 stub，各 agent 实现）
```gdscript
# economy.gd
func add(type:String, category:String, amount:float, ref_id:int=0, note:String="") -> void
func fixed_cost() -> float
func avg_net_flow(n:int=12) -> float
func income_sum(n:int=52) -> float
func forecast_next_week() -> float
func pay_costs() -> void
func close_week() -> void
func available_financing() -> Array   # P0 返回 []

# employee.gd
func create_employee(role:String, rarity:String, ability:int=-1) -> Dictionary
func weekly_output(emp:Dictionary, kind:String) -> float   # kind: dev/art/qa
func update_status() -> void
func outsource_income() -> void
func refresh_candidates() -> void
func hr_total() -> int
func market_total() -> int
func cmd_hire(cand_id:int, raise:bool) -> Dictionary
func cmd_fire(emp_id:int) -> Dictionary
func cmd_set_outsource(emp_id:int, on:bool) -> Dictionary
func cmd_hire_expert(role:String, tier:String, project_id:int) -> Dictionary
func cmd_refresh_site() -> Dictionary

# project.gd
func cmd_create(name:String, genre:String, size:String, director_id:int) -> Dictionary
func cmd_assign(emp_id:int, project_id:int, kind:String) -> Dictionary
func cmd_set_overtime(project_id:int, on:bool) -> Dictionary
func preview_launch(project_id:int, price_tier:String, marketing:float, channel:String) -> Dictionary
func cmd_launch(project_id:int, price_tier:String, marketing:float, channel:String) -> Dictionary
func produce() -> void
func update_phases() -> void
func process_launches() -> void
func settle_sales() -> void
func quality(p:Dictionary) -> float

# reputation.gd
func change(stat:String, delta:float, reason:String) -> void
func on_launch(projects:Array) -> void
func weekly_tick() -> void

# father.gd
func preview_score() -> Dictionary   # {total, parts:{...}, weak:[...]}
func audit() -> void
func cmd_choose_reward(id:String) -> Dictionary
func check_lose() -> void
func final_result() -> Dictionary

# award.gd
func run() -> void
func rival_score(year:int) -> float  # P0 返回 0

# event.gd / market.gd / effect_resolver.gd
func roll() -> void
func cmd_resolve_choice(option:String) -> Dictionary
func tick() -> void
func init_heat() -> void
func apply(effect:Dictionary, ctx:Dictionary) -> void
```
规则：
- System 之间不直接互相持有引用，通过 `Systems.economy` 等 autoload 注册表调用，以便测试时替换为 mock。
- 所有 `cmd_*` 都不推进时间，只做校验 + 修改状态 + 写日志。

## 5. 编码规范
- GDScript 静态类型；函数 ≤ 50 行；公式函数必须是纯函数（输入参数 → 返回值），以便单元测试。
- 每个公式函数的注释里写明来源，例如 `# M04 §8 知名度系数`。
- 没有魔法数字，全部 `Config.get()`。
- 随机只用 `Rng`，并带 tag：`Rng.randf_range(0.9,1.1,"launch_rand")`。
- 日志：`WeekLog.add(category, text, value, formula)`。
- 文档中没有写到的规则：**不要自己发明**，先提交「疑问」给 lead；lead 补进对应子文档后再实现。

## 6. 消息格式（agent ↔ lead）
```text
[完成] 任务=T2.5 分支=agent/project/T2.5
改动文件：systems/project.gd, tests/unit/test_sales.gd
验收：M04 §11 第1-4条 通过；smoke 520周 通过
备注：无

[变更请求] 发起=project 对象=GameState.projects[].launch 新增字段 tail_mult:float=1.0
原因：M08 大奖需要调长尾倍率
影响：father(award)、qa(存档迁移)

[疑问] 发起=employee 文档=M03 §6
问题：外包且分配项目同时成立吗？
建议：互斥，cmd_assign 自动取消外包

[阻塞] 发起=ui 依赖=T2.4 preview_launch 未实现
临时方案：使用 mock 返回值继续
```

## 7. 并行调度建议（给 lead）
```text
第1批：lead 独做 M0
第2批（并行）：economy(T1.1) | employee(T1.2-T1.6) | event(T4.1-T4.4) | ui(T5.1-T5.2 用mock) | qa(T6.1 存档)
第3批（并行）：project(T2.*) | father(T3.*) | ui(T5.3-T5.6) | qa(T6.2-T6.3)
第4批：lead 集成 → qa 跑三策略模拟 → 各 agent 只改 data/ 调平衡（经 lead 批准）
```
每批结束时 lead 必须做一次：合并 → 全量单元测试 → 520 周 smoke → 固定种子回放哈希对比。

## 8. 给子 agent 的派工提示词模板
```text
你是本项目的 <角色> agent，使用 Godot 4.x + GDScript。
先阅读：docs/AI多Agent协作开发说明.md、docs/00_全局设计文档.md、docs/modules/<模块>.md、docs/interfaces.md。
任务：<任务号与描述>。
只允许修改：<文件列表>。
要求：实现接口签名中的函数，公式严格按文档，数值来自 Config，随机只用 Rng；编写单元测试；跑 smoke 测试。
文档没写清楚的地方不要自行假设，先用 [疑问] 格式回报。
完成后用 [完成] 格式回报，附上验收结果。
```

## 9. 禁止事项
- 实现 P1/P2 功能。
- 在 System 中推进时间，或绕过 Commands 修改状态。
- 为通过测试临时修改公式；数值问题只能通过修改配置解决，并写入平衡日志。
- 修改不属于自己的文件。
