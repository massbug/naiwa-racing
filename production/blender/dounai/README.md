# 豆奶与水球车

[整车斜前方](driver.png) · [正面](front.png) · [后视](rear.png) · [选车头像](../../../ui/roster/driver3.png)

角色编号为 3，选车界面对应数字键 1。前三张图由 Blender Cycles 以静态坐姿渲染，光照和眼睛高光与游戏实时渲染有差异。

## 造型与动作

- 使用 `riders-v2/Naiwa-Dounai.blend` 的 DN 身体、头脸、头发和顶点色。手臂沿弯曲路径对准握把，腿部向前屈曲，落地时启用下肢网格。九根骨骼、握把基准、技能逻辑和回弹参数沿用工坊与游戏现有实现。
- 眼白沿用新版几何，眼球转动、棕色虹膜及角膜高光由游戏材质驱动。上眼线随眼睑移动，四个闭眼阶段和三个嘴型按 `puppet.gd` 的顺序导出。第一人称使用独立手掌和前臂，调成新版指尖到手臂的渐变色。
- 整车 65 颗、驾驶舱 17 颗水球绕各自球心旋转，吹气口向车内、向下。10 个脱落件复用对应水球的顶点位移。保留每颗球的压力、相位与原有动画节点。
- 车手正常驾驶最高细节为 43,112 个三角面，按 Driver、Locks、Iris、Cornea、Lids、Mouth 统计。整车含隐藏腿脚共 151,872 个三角面，38 个网格。原整车同口径为 228,928 个三角面，40 个网格。没有以面数推算手机帧率。

## 重新导出

在工程根目录执行 `production/blender/dounai/rebuild`。脚本使用 Blender 5.1、Godot 4.7.2 和工坊已有的 uv 依赖。第一行打印工作目录，生成工坊副本 `Dounai.blend` 和经过校验的 `build/vehicles`。源工坊与 V2 原件保留。

仅直接导出历史工坊会得到旧豆奶。更新编号 3 时使用本目录脚本的产物，核对后只同步以下三个场景和对应头像，不需要复制其他角色及共享贴图。

- `vehicles/Chassis3.scn`
- `vehicles/Dash3.scn`
- `vehicles/salvage/Salvage3.scn`
- `ui/roster/driver3.png`

生成头像时，将 WORK 设为上面的工作目录。头像脚本使用相邻的 `riders-v3/studio.py` 柔光棚，输出路径须是新文件。

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --disable-autoexec \
  "$WORK/Dounai.blend" --python-exit-code 1 -P production/blender/dounai/portrait.py -- "$WORK/driver3.png"
```

## 验证

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --audio-driver Dummy --path "$PWD" \
  --script "$PWD/production/blender/dounai/check.gd"
```

检查已安装模型的骨架、眼睑、转向、抬手、第一人称、退赛和复位。另跑 `race/check.gd`、`production/tools/sight_test.gd` 和 `production/tools/descent_scene_test.gd`。最后一项的初始车手为奶蛙。若单独测试豆奶，同样的起跳输入在 2.4 秒时可检查第一次完美落地和回弹，在 3 秒时可检查二次落地。幽灵回放只在相距 2.4 至 80 米之间显示，测试 10 秒回放样本时，豆奶的对照位置可取赛道里程 255 米。
