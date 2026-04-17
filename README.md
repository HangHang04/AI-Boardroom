# AI Boardroom

首版是一个可运行的 `12 人镜隐迷踪` Web 对局原型，包含：

- `apps/web`：React + Vite 房间/对局前端
- `apps/server`：Fastify + Socket.IO 实时服务端
- `packages/game-core`：纯 TypeScript 规则引擎
- `packages/shared`：共享类型与 schema
- `packages/ai-runtime`：AI provider 接口与脚本占位实现

## 本地启动

```bash
npm install
npm run dev:server
npm run dev:web
```

- Web 默认地址：`http://localhost:3000`
- Server 默认地址：`http://localhost:3001`

## 已实现能力

- 游客创建/加入房间，房间码联机
- 固定 12 座位大厅
- 房主切空位为 `AI 预留`
- 房主修改局内参数：
  - 白天讨论秒数
  - 投票秒数
  - 夜晚秒数
  - 死亡后是否可发言
  - 女巫首夜是否可自救
- 警长竞选
- 夜间行动：
  - 狼人刀人
  - 觉醒隐狼模仿
  - 魔镜少女查具体身份
  - 守卫守护
  - 女巫救/毒
- 白天讨论与放逐投票
- 猎人死亡结算开枪
- 服务端私密视图裁切
- 断线重连后恢复个人视角

## 当前规则口径

- 角色固定：`4 平民 + 3 狼人 + 1 觉醒隐狼 + 魔镜少女 + 女巫 + 守卫 + 猎人`
- 觉醒隐狼：
  - 初始不参与狼队夜刀
  - 可在夜间模仿一名玩家
  - 模仿后当夜开始对魔镜显示为被模仿身份
  - 继承技能从下一夜开始生效
  - 阵营始终算狼人阵营
- 守卫不能连续两夜守同一目标
- 当前警长只保留身份标记，不做额外票权和移徽流程

## 验证命令

```bash
npm test
npx tsc -p apps/server/tsconfig.json --noEmit
npx tsc -p apps/web/tsconfig.json --noEmit
npx tsc -p packages/game-core/tsconfig.json --noEmit
npm run build
```

## 后续接 AI API 时需要你提供

- 模型服务类型
- 调用方式：HTTP 或 SDK
- 鉴权方式
- 期望的输入/输出格式

然后把 provider 实现接到 `packages/ai-runtime` 即可，不需要重写规则引擎和房间流程。
