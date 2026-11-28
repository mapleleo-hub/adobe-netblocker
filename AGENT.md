# AGENT.md — 给 AI Agent 的执行指令

你（AI agent）被要求帮用户切断本机所有 Adobe 系应用的网络访问。本文件是你的操作手册，
**严格按以下步骤执行，不要自行发明替代方案**。目标平台：Windows（PowerShell）。

## 前置检查

1. 确认操作系统是 Windows（$env:OS -eq 'Windows_NT'）。若不是 Windows，告知用户本工具仅支持 Windows 并停止。
2. 确认具备管理员权限。若当前会话非管理员，需以管理员身份运行命令（Start-Process powershell -Verb RunAs），或提示用户提权。

## 执行步骤

### 1. 获取代码

若用户已指明本地路径，直接进入下一步。否则 git clone 本仓库，或下载 ZIP 解压。
当前目录应能看到 scripts/AdobeBlocker.ps1。

### 2. 先扫描（只读，务必先做）

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\AdobeBlocker.ps1 -Action Scan
```

把识别到的 Adobe 程序列表摘要给用户确认（数量 + 关键产品名）。若识别数量为 0，告知用户本机可能没装 Adobe 或路径特殊，询问是否需要 -ExtraExe 手动指定，然后停止。

### 3. 应用断网

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\AdobeBlocker.ps1 -Action Block
```

看到「完成：已为 N 个 Adobe 程序创建阻断规则」即成功。

### 4. 校验

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\AdobeBlocker.ps1 -Action Status
```

确认规则条数 > 0，方向=Outbound、动作=Block、启用=True。向用户报告：识别 N 个、创建 N 条、已生效。

## 回滚

用户要求恢复联网时：
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\AdobeBlocker.ps1 -Action Unblock
```

## 硬性约束

- **不要** 修改 hosts 文件、删除文件、禁用服务或改动注册表——只用本脚本的防火墙规则。
- **不要** 给非 Adobe 程序建规则；脚本已自动排除，不要绕过。
- 只操作 AdobeBlocker- 前缀的规则，**不要** 动其他防火墙规则。
- 执行任何写操作前，把将要做什么告诉用户。
- 若用户只是问「能不能做」而非要求执行，只做第 2 步的 Scan（只读），不要 Block。
