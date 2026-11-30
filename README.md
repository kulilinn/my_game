# 营地与地城联机原型

这是一个 Godot 4.7.2、纯 GDScript 的 2D 像素风 Host-Client 联机骨架。项目保留程序化绘制回退，并在 `art/vendor/meadowkeep/` 接入一套 16×16 免费像素资源。

> 当前进度与剩余任务见 [STATUS.md](STATUS.md)（交付状态以此为准）。

## 环境与启动

- 引擎：Godot 4.7.2 stable，终端命令为 `godot`
- 项目目录：本仓库根目录（当前为 `C:\Users\erin\Desktop\project\my_game`）
- 默认 ENet 端口：`7777`
- 默认场景：`scenes/main/MainLobby.tscn`

首次从源码运行时，先下载 Meadowkeep 免费素材包并生成玩家贴图，步骤见[美术资源安装说明](art/README.md)。Windows 试玩包已经包含运行所需的贴图。

在编辑器中打开 `project.godot` 后按 F6 可运行当前场景，按 F5 可运行主场景。Godot 4.7.2 的多实例设置位于 **调试（Debug） -> 自定义运行实例（Customize Run Instances）**，勾选“启用多实例”并将实例数量设为 2。第一个实例填写昵称并选择种族，点击“创建房间”。第二个实例填写昵称、种族和房主 IP（本机填写 `127.0.0.1`），点击“加入房间”。跨机器联机时填写房主所在局域网 IPv4 地址，并确认 UDP `7777` 可达。

## 游戏闭环

1. 营地中使用 WASD 或方向键移动。装备木锄后站在任意空地按 E，即可开垦一块独立农田，再按 E 播种和浇水，成熟后收获。共享背包显示在 HUD。
2. 所有玩家进入“地城入口”并按 E 准备。全员准备后由 Host 同步进入地城。
3. 地城包含“D20 事件”“哥布林巡逻”“撤离传送阵”三个区域。D20 事件会由 Host 掷骰并向全员同步弹窗，哥布林巡逻会切入战斗，撤离传送阵会将战利品带回营地。
4. 战斗界面显示我方前后排四席位和敌方前后排。可以攻击、丢捕捉契约，或执行“撤退 / 测试团灭”。战斗伤害、捕捉 DC、耐久消耗、战利品和场景切换由 Host 计算。

## 已验证内容

已使用 Godot 4.7.2 进行无头导入和真实运行验证。验证记录见 [VERIFICATION.md](D:/my/godot-camp-dungeon-docs/VERIFICATION.md)。已覆盖 ENet 双进程连接与农田状态 RPC、真实 10 秒农田倒计时、D20 事件同步、地城战斗切换、战斗伤害和耐久统计、捕捉 DC、撤退惩罚、战斗日志同步及返回营地。

截图用于确认中文字体渲染。三张 PNG 均为 1152×648，未增加外部字体资源，项目 SystemFont 已正确显示汉字，没有方框或缺字。营地截图显示“营地·备战”“共享背包”“地城入口”和九块“空地”，战斗截图显示“回合制战斗”“我方”“敌方”“攻击”等，主界面截图显示“昵称”“种族”“创建房间”“加入房间”等。


- [D:/my/godot-camp-dungeon-docs/screenshot_lobby.png](D:/my/godot-camp-dungeon-docs/screenshot_lobby.png)
- [D:/my/godot-camp-dungeon-docs/screenshot_camp.png](D:/my/godot-camp-dungeon-docs/screenshot_camp.png)
- [D:/my/godot-camp-dungeon-docs/screenshot_battle.png](D:/my/godot-camp-dungeon-docs/screenshot_battle.png)

## 架构

- `autoload/NetworkManager.gd` 负责 ENet 建房、加入、玩家列表、位置同步、准备状态和全员场景切换。
- `autoload/GameState.gd` 负责共享农田倒计时、背包、战利品、四席位队伍及演示数据。
- `autoload/DiceRoller.gd` 负责 D20 检定、伤害、捕捉 DC 和耐久相关公式。
- `scenes/entities/Player.gd` 负责俯视角角色移动和位置广播。
- `ui/DicePopup.gd` 负责全员同步的骰子结果弹窗。

## 边境前哨 P2/P3

主界面的“开始新游戏”进入 `scenes/world/World.tscn`。营地附近有可采集的资源、自由开垦的农田、营地核心和矮人铁匠格林，靠近目标按 E 交互。采集消耗体力，资源进入共享背包。农田需要开垦、播种和浇水，作物成熟后即可收获。每块农田独立占据玩家选择的位置，不再限制在固定九宫格。

营地南边的河里有三处鱼群，南北两岸都能钓。按 **5** 装备初始鱼竿，在岸边对着有鱼影和涟漪的位置按 **E 或空格** 抛竿。浮漂下沉、出现感叹号时，在 **2 秒内**再按一次收杆。成功获得 1 条生鱼、消耗 5 点体力，错过消耗 1 点。按 Esc、换下鱼竿或离开钓点都会免费收线。带鱼回营火按 E 烤食，可恢复 15 生命和 40 体力。

按 **C** 打开分类制作菜单，菜单按 **建筑、装备、消耗品** 展示名称、用途和材料。建筑按 32×32 网格吸附，校验材料、地图边界、重叠和玩家脚下位置。放置结果保存在 `ProductionSystem`，木墙和木门进入建筑碰撞组，靠近建筑按 E 可修理，木门按 E 可切换开关。B 仍保留旧制作列表入口。

界面顶部使用背包式两层栏显示木材、石材、矿石、草药、兽皮、精华、鱼和种子。上层显示图标，鼠标悬停会显示材料名称，下层显示对应数量。采集或获得材料时，数量同步更新，并在角色头顶短暂显示 `+数量 材料`。

左下角九宫格第一格打开建造菜单，第二格打开背包，第三格装备木锄。在背包里单击木棒、石斧或石镐即可换装。单击草药、止血药水或熟食会用掉一份，并显示实际恢复的生命和体力。背包可用鼠标滚轮翻看。

## 像素美术资源

首批资源来自 itch.io 的 [Meadowkeep Starter Pack](https://yetiancai.itch.io/meadowkeep-starter-pack-16x16)：16×16 草地资源、树/岩石/花草、16 个 UI 图标，以及战士、骷髅和史莱姆的 4 方向动画表。篝火、箭塔和额外石块来自 [Tiny Swords](https://pixelfrog-assets.itch.io/tiny-swords) 免费包。两套资源的授权说明分别见 [art/vendor/meadowkeep/LICENSE.txt](art/vendor/meadowkeep/LICENSE.txt) 和 [art/vendor/tiny-swords/LICENSE.txt](art/vendor/tiny-swords/LICENSE.txt)。

`art/ArtLibrary.gd` 统一提供资源路径和最近邻过滤。快捷栏、背包图标、玩家、骷髅敌人、树木、石块、篝火、箭塔和世界装饰已接入真实 PNG；野猪、兽人、矮人、Boss、其他建筑和战斗特效继续使用程序化绘制，便于在后续换包时维持可运行回退。通过项目设置 `art/use_external_assets=false` 可关闭外部资源并恢复全程序化显示。

使用 PowerShell 运行 `.\tests\run_playtests.ps1 -Windowed` 可复现前哨窗口试玩、渲染检查、模块回归和双进程联机验证。操作、通过条件和截图索引见[前哨试玩与回归用例](tests/frontier_playtest.md)。

## 已知限制

这是一个可运行的骨架原型。地图碰撞、完整职业成长、持久化存档、断线重连、生产级房间发现和完整敌人 AI 尚未实现。战斗敌方阵容和部分奖励使用演示数据。窗口截图验证的是项目 SystemFont 和当前占位布局，不代表最终美术资源。
## 中文字体

项目使用 ui/cjk_font.tres 中的 Godot SystemFont，候选字体为 Microsoft YaHei、微软雅黑、SimHei、Noto Sans CJK SC 和 sans-serif。project.godot 的 gui/theme/custom_font 直接加载该资源，无需下载或提交 TTF/OTF。无头探针确认实际字体为 Microsoft YaHei，八个中文字符均通过 has_char()，窗口截图已重新生成并确认汉字为真实字形。真实墙上时间烟测已通过：房主创建成功，种植回血草，等待 11 秒后收获，inventory_healing_herb=1，输出 PASS SMOKE_CAMP_PLANT_WAIT_HARVEST。


## Task 10 验证

已完成三进程房主加两个客户端会话。两个客户端连接状态均为 2，三端 players 数量均为 3，位置同步覆盖两个远端 peer，双方准备后同步进入 Dungeon.tscn。团灭路径确认战利品清空、耐久按 70% 向下取整并由双方返回营地。D20 弹窗在客户端树中实际出现，显示节点路径、可见状态和中文文本，冷却后自动释放。正式脚本警告扫描无 WARNING。

验证截图已移至 D:/my/godot-camp-dungeon-docs/，因此不再作为 Godot 项目纹理导入。重新导入退出码为 0，项目文件数为 21，临时文件数为 0。

## 局域网双机手测

以下步骤用于两台同一局域网内的 Windows 电脑。房主电脑运行 Host，另一台电脑运行 Client。两台电脑应位于同一网段，房主 IPv4 必须是 169.254 以外的局域网地址。

### 1. 查找房主局域网 IPv4

在房主电脑 PowerShell 中执行：

```powershell
Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*"} | Format-Table InterfaceAlias,IPAddress,PrefixLength
```

也可以在命令提示符执行：

```bat
ipconfig
```

记录正在使用的以太网或 Wi-Fi 网卡 IPv4，例如 `192.168.1.42`。不要使用 `127.0.0.1`，也不要使用任何 `169.254.*.*` 地址。

### 2. 放行 UDP 7777

在房主电脑以管理员身份打开 PowerShell 或命令提示符，执行：

```bat
netsh advfirewall firewall add rule name="Godot Camp Dungeon UDP 7777" dir=in action=allow protocol=UDP localport=7777
```

测试结束后删除这条规则：

```bat
netsh advfirewall firewall delete rule name="Godot Camp Dungeon UDP 7777"
```

### 3. 启动房主与客户端

房主电脑执行以下步骤：

1. 启动项目并按 F5。
2. 填写昵称，选择种族，点击“创建房间”。
3. 等待状态栏出现 `Host created on port 7777`。本项目中文界面对应 `房间已创建，端口 7777`。

客户端电脑执行以下步骤：

1. 启动项目并按 F5。
2. 在 IP 输入框填写房主的局域网 IPv4，例如 `192.168.1.42`。
3. 点击“加入房间”。

预期结果是两台电脑都能看到对方的名字标签，共享背包数量一致。两名玩家都进入营地入口并按 E 准备后，双方同步切换到地城。

### 4. 故障排查

| 现象 | 检查方法 |
| --- | --- |
| 端口已被占用 | 执行 `netstat -ano -p udp | findstr 7777`，找到占用 PID 后关闭对应 Godot 进程，再启动房主。 |
| 客户端一直停留在连接中 | 确认房主使用 IPv4 通配监听，检查防火墙规则，确认两台电脑在同一子网，并再次核对房主 IPv4。 |
| 只看到 IPv6 或 IPv6-only | 客户端填写房主 IPv4 地址，不要填写 IPv6。房主应在 `netstat -ano -p udp | findstr 7777` 中看到 `0.0.0.0:7777`，而不是只有 `::`。 |
| 确认房主监听地址 | 房主运行期间执行 `netstat -ano -p udp | findstr 7777`，应看到 `0.0.0.0:7777` 以及对应 PID。 |

如果 `Get-NetIPAddress` 只显示 `169.254.*.*`，先修复网卡 DHCP、网线或 Wi-Fi 连接，再继续测试。

## 设计口径

装备耐久的暴击失败规则按实现执行。一次自然 1 的大失败总共消耗 3 点耐久，也就是基础 1 点加额外 2 点。实现位置为 `scenes/battle/Battle.gd` 的 `_host_attack()`，表达式是：

```gdscript
var durability_cost: int = 3 if int(result.get("outcome", 1)) == 0 else 1
```

设计师要改成大失败总共消耗 2 点时，只需把这里的 `3` 改为 `2`，其他战斗逻辑无需调整。
