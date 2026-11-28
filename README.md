# adobe-netblocker

> 一句话切断本机所有 Adobe 系应用的网络访问（授权校验 / 遥测回传 / 自动更新）。
> 纯 Windows 防火墙出站阻断，完全可逆。**支持任意电脑、任意安装路径，可被 AI agent 一键调用。**

## 这是什么

自动识别本机所有 Adobe 程序（Photoshop / Illustrator / After Effects / Audition / Premiere /
InDesign / Acrobat / Creative Cloud / CoreSync 等），为其创建 **程序级出站阻断** 防火墙规则，
阻断其全部网络访问。不修改 hosts、不删文件、不禁用服务——只是防火墙规则，随时可完全回滚。

已实测：阻断后 Adobe 进程向云端 IP（443）的连接全部被 DROP。

## 最快用法（人）

1. 下载或 git clone 本仓库到任意位置。
2. **双击 run-oneclick.bat** —— 自动申请管理员权限，扫描并断网，回显结果。
3. 想恢复联网：**双击 run-unblock.bat**。

## 另一台电脑：真正的一句话用法

把这句话原样发给那台电脑上的 AI agent 即可：

> 帮我用 adobe-netblocker 这个项目把 Adobe 断网：git clone https://github.com/mapleleo-hub/adobe-netblocker.git 然后以管理员运行 oneclick.ps1 -NonInteractive

或者人自己执行（管理员 PowerShell，免 git）：

```powershell
$env:AB_REPO_RAW='https://raw.githubusercontent.com/mapleleo-hub/adobe-netblocker/main'
iwr $env:AB_REPO_RAW/install.ps1 -UseBasicParsing | iex
```

## 让 AI agent 跑（另一台电脑）

把仓库地址丢给 agent，说一句「**帮我用 adobe-netblocker 这个项目把 Adobe 断网**」即可。
agent 会按 AGENT.md 里的步骤：git clone -> 运行 scripts/AdobeBlocker.ps1 -Action Block -> 校验。

## 手动命令

以管理员身份打开 PowerShell：

```powershell
.\scripts\AdobeBlocker.ps1 -Action Scan
.\scripts\AdobeBlocker.ps1 -Action Block
.\scripts\AdobeBlocker.ps1 -Action Status
.\scripts\AdobeBlocker.ps1 -Action Unblock
```

### 常用参数

| 参数 | 说明 |
|------|------|
| -ExtraExe <路径> | 额外强制拦截某文件/目录（可多个） |
| -ExtraExe -<通配符> | 额外排除某个路径（前缀 -） |
| -IncludeInbound | 同时阻断入站（默认只断出站） |
| -DryRun | 与 Block 联用，只预览不落盘 |

## 原理与边界

- **识别策略**：综合文件版本信息（公司/产品/描述）+ 注册表安装位置 + 各磁盘下 Adobe* 目录；
  自动排除安装器/破解器（Set-Up、GenP、NSudo 等）与非 Adobe 厂商（AutoCAD/Rhino 等）。
- **规则命名**：统一 AdobeBlocker- 前缀，可精确撤销，绝不误删系统或其他软件规则。
- **需管理员权限**；脚本会自我检测，缺权限直接提示。
- **断网影响**：Adobe 账号登录、云文档同步、在线素材/字体库、自动更新不可用；**本地编辑不受影响**。
- **旧连接**：已建立的旧连接可能残留，重启对应 Adobe 进程（或重启电脑）最彻底。
- **幂等**：重装/升级 Adobe 后重跑 -Action Block 即可（先清旧规则再建）。

## 已验证环境

- Windows 11 专业版 / PowerShell 5.1；识别 81 个 Adobe 可执行文件；防火墙日志实测连接全部 DROP。

## License

MIT