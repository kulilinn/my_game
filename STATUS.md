# 项目状态记录（STATUS）

> 最后更新：2026-11-28 17:10（本地时间 Asia/Shanghai）
> 记录人：开发管理（Codex 执行，管理方验收）
> 本文件是交付状态的唯一事实来源；详细逐条日志见 `D:\my\godot-camp-dungeon-docs\VERIFICATION.md`

## 1. 基本情况

| 项 | 值 |
|---|---|
| 引擎 | Godot 4.7.2 stable（`D:\tools\godot\Godot_v4.7.2-stable_win64.exe`） |
| 项目目录 | `D:\my\godot-camp-dungeon` |
| 文档目录 | `D:\my\godot-camp-dungeon-docs`（截图 + 验收记录，故意放在工程外，避免被当纹理导入） |
| 语言 | 纯 GDScript（强类型），无 C#、无第三方插件；像素资源见 `art/vendor/meadowkeep/` 与 `art/vendor/tiny-swords/`，音频仍由代码生成 |
| 网络 | ENet，默认端口 7777，Host 权威 |
| 工程文件数 | 22（20 个源文件 + `ui/cjk_font.tres` + 本状态文件） |
| 临时文件 | 0 |

## 2. 完成度总表

| # | 任务 | 状态 | 关键证据 |
|---|---|---|---|
| 1 | 项目骨架（20 文件、Autoload×3、Nearest、输入映射） | ✅ | 目录结构与 `project.godot` 核对通过 |
| 2 | Godot 安装 + 工程真实加载 | ✅ | `--headless --import` 退出码 0；`--quit-after 3` 退出码 0 |
| 3 | 联机：双进程连接 + 农田 RPC 往返 | ✅ | `UDP 0.0.0.0:7777`；`HOST_PEER_CONNECTED id=792546205`；`CLIENT_FARM_RPC_ROUNDTRIP=true` |
| 4 | DiceRoller 数值单测 | ✅ | 22/22 断言通过（裸20必暴击、裸1必失败、暴击无视 DEF、破损×0.5、保底 1、捕捉 DC 六组边界） |
| 5 | 营地闭环（真实时钟） | ✅ | 9/9；真等 11 秒成熟；HUD 文本 `Herb 2 → Herb 3`；背包堆叠到 2 |
| 6 | 地城闭环（双进程） | ✅ | 8/8；三区域存在；D20 payload 两端完全一致；触怪两端切 `Battle.tscn`；撤离两端回 `Camp.tscn` 且战利品保留 |
| 7 | 战斗闭环 | ✅ | 9/9；300 次攻击统计（耐久 delta 为 1 或 3，delta=3 占 3%）；抓宠 DC=14；撤退耐久 ×0.7；日志双端同步 |
| 8 | 中文 UI 文案 | ✅ | 中文字符数：Battle 161 / MainLobby 69 / Camp 63 / Dungeon 46 / DicePopup 21 |
| 9 | 中文字体 | ✅ | `ui/cjk_font.tres`（SystemFont，微软雅黑回退链）；实测 `LABEL_FONT=Microsoft YaHei`，8 个汉字 `has_char` 全 true；截图重拍无豆腐块 |
| 10 | 补验空白 | ✅ | 三进程 `players=3`、三端位置同步、全员 ready 三端同进地城、团灭端到端（loot=0、耐久 -30%）、客户端骰子弹窗真实出现并自动释放、GDScript 无警告 |
| 11 | 局域网双机手测文档 | ✅ | README 新增「局域网双机手测」「设计口径」两节，含防火墙 netsh 命令与排障表 |

## 3. 过程中修复的真实缺陷

| # | 位置 | 问题 | 修复 |
|---|---|---|---|
| 1 | `autoload/NetworkManager.gd::create_host` | 曾显式 `set_bind_ip("127.0.0.1")`，服务器只监听回环，局域网无法加入 | 删除该调用，由 ENet 默认绑定 IPv4 通配（实测 `0.0.0.0:7777`） |
| 2 | `autoload/GameState.gd::_broadcast_loot` | `rpc("rpc_apply_loot", loot)` 传引用，`call_local` 接收端清空会连带清掉 Host 战利品 | 改为 `loot.duplicate(true)` |
| 3 | `autoload/GameState.gd::_broadcast_party` | 同类引用别名问题 | 改为 `party_slots.duplicate(true)` |
| 4 | `scenes/battle/Battle.gd::_resolve_attack` | 大失败耐久原为「共扣 2」，与需求「多扣 2 点」不符 | 改为 `3`（基础 1 + 额外 2）——**该项待设计确认，见第 4 节** |

## 4. 剩余任务

### 4.1 需要决策方拍板（阻塞项，非技术问题）

| 事项 | 现状 | 需要谁定 |
|---|---|---|
| 大失败耐久 | 当前实现为「共扣 3 点」（基础 1 + 额外 2），实现位置 `scenes/battle/Battle.gd` 的 `durability_cost` 表达式 | 设计/需求方：确认要 3 还是改回 2 |
| 界面观感 | 三张截图已产出（1152×648），字形已验证为真汉字；布局是否可接受未获确认 | 设计/需求方：看图确认或提出具体调整 |

### 4.2 尚未执行的真实环境验证

| 事项 | 状态 | 说明 |
|---|---|---|
| 局域网双机（两台实体电脑） | ❌ 未执行 | 目前只在本机做了三进程验证（`players=3`）。步骤已写入 README「局域网双机手测」，需在真实两台机器上跑一次 |
| 真实窗口下的双人交互（鼠标键盘） | ❌ 未执行 | 无头与窗口截图已覆盖渲染与逻辑，但未做人工双人操作验收 |

### 4.3 超出原需求的候选功能（未开工，需明确指令）

- 地图碰撞与可行走区域
- 职业成长 / 属性加点
- 本地存档与断线重连
- 生产级房间发现（替代手填 IP）
- 完整敌人 AI 与多段战斗回合

## 5. 验收命令速查

```powershell
# 导入（必须退出码 0）
D:\tools\godot\Godot_v4.7.2-stable_win64.exe --headless --path D:\my\godot-camp-dungeon --import

# 主场景启动（必须退出码 0）
D:\tools\godot\Godot_v4.7.2-stable_win64.exe --headless --path D:\my\godot-camp-dungeon --quit-after 3

# 编辑器内双实例：调试(Debug) -> 自定义运行实例(Customize Run Instances) -> 启用多实例 -> 2
```

## 6. 交付文件清单

```
project.godot                README.md                  STATUS.md
autoload/NetworkManager.gd   autoload/GameState.gd      autoload/DiceRoller.gd
data/CropData.gd             data/EquipData.gd          data/MonsterData.gd
scenes/main/MainLobby.gd     scenes/main/MainLobby.tscn
scenes/camp/Camp.gd          scenes/camp/Camp.tscn
scenes/dungeon/Dungeon.gd    scenes/dungeon/Dungeon.tscn
scenes/battle/Battle.gd      scenes/battle/Battle.tscn
scenes/entities/Player.gd    scenes/entities/Player.tscn
ui/DicePopup.gd              ui/DicePopup.tscn          ui/cjk_font.tres
```

工程外文档：`D:\my\godot-camp-dungeon-docs\` 内 3 张截图 + `VERIFICATION.md`
