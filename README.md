# SU NetSwitch — SketchUp / LayOut 网络开关

<p align="center"><img src="assets/icon.png" width="128" alt="SU NetSwitch icon"></p>

只控制 **SketchUp.exe / LayOut.exe** 的网络访问，不影响系统里其他软件。

Windows 10 / 11 · PowerShell 5.1 · 免安装

---

## 它解决什么问题

SketchUp 和 LayOut 会持续联网做自动更新、遥测、素材库、订阅校验。很多情况下你只想让它们离线工作。
本工具提供三种模式，随时切换，并可在程序启动时自动断网。

| 模式 | 做法 | 模兔云插件 | 适用 |
|---|---|---|---|
| **允许联网** | 不做拦截 | 正常 | 需要登录订阅、更新时 |
| **断网（默认）** | hosts 把 40 个 Trimble/SketchUp 域名指向 `0.0.0.0` | **正常可用** | 日常：挡官方服务但保留第三方插件 |
| **彻底断网** | 防火墙按进程拦截 8 个 exe 的全部出站 | 云端功能失效 | 彻底隔离 |

> **为什么保留模兔云需要单独一个模式？**
> 模兔云插件跑在 `SketchUp.exe` 进程内部（`yun_lib.so` 用 WinHTTP 发请求），操作系统层面无法只拦官方、放行插件。
> 因此「彻底断网」必然连累插件；想两者兼得请用「断网」模式（按域名拦，不按进程）。

---

## 环境要求

| 项目 | 要求 |
|---|---|
| 系统 | Windows 10 / 11（x64） |
| PowerShell | 5.1（系统自带，无需额外安装） |
| SketchUp | 2024 及以上（自动从注册表定位安装目录） |
| 权限 | 安装与切换需要管理员（UAC） |
| 网络 | 仅运行时需要；本工具自身不联网 |

界面为中文。SketchUp / LayOut 可安装在任意盘符，探测不到时会提示手动输入根目录。

## 安装

1. 下载本仓库，解压到任意目录
2. **右键 `一键安装.bat` → 以管理员身份运行**（或双击，脚本会自己请求提权）
3. 按提示完成

安装内容：

- `C:\ProgramData\SUNetSwitch\` — 程序与配置
- 桌面快捷方式 **SU网络开关**
- 防火墙规则组 `SUNetSwitch-All` / `SUNetSwitch-Official`（默认禁用）
- 计划任务 `SUNetSwitch-Watch`（SYSTEM / 开机自启 / 常驻守护）

安装后默认状态为「断网」（保留模兔云）。

## 使用

双击桌面 **SU网络开关** → UAC → 选模式 → 应用，立即生效。

- 切换后会记住，重启保持
- 界面底部勾选框可开关「启动时自动断网」守护
- 自动守护实测延迟 0.8～1.5 秒

## 卸载

右键 `卸载.bat` → 以管理员身份运行。会移除计划任务、防火墙规则、hosts 拦截段、程序目录和快捷方式。

---

## 它到底改了什么（可自行核对）

| 项目 | 位置 | 说明 |
|---|---|---|
| 程序目录 | `C:\ProgramData\SUNetSwitch\` | 脚本 + 配置 + 日志 + hosts 备份 |
| hosts 拦截 | `C:\Windows\System32\drivers\etc\hosts` | 仅 `# >>> SUNetSwitch BEGIN` 到 `# <<< SUNetSwitch END` 之间，切回放行时整段删除；首次修改前自动备份为 `hosts.original.txt` |
| 防火墙 | 规则组 `SUNetSwitch-All`、`SUNetSwitch-Official` | 出站阻止，按 exe 完整路径匹配，默认禁用 |
| 计划任务 | `SUNetSwitch-Watch` | SYSTEM，开机启动，`Get-CimInstance` 轮询 1 秒 |
| 桌面快捷方式 | `%USERPROFILE%\Desktop\SU网络开关.lnk` | 指向 `powershell.exe` 运行 GUI |

日志：`apply.log`（切换）、`watch.log`（守护）。

---

## 免责声明

- 本工具会**修改系统 hosts 文件、创建防火墙规则、注册 SYSTEM 计划任务**。
- 这些行为与部分恶意软件特征相似，**杀毒软件可能拦截或报警**（实测火绒、Defender 可能提示）。请确认理解后再安装，必要时自行添加信任。
- 未做代码签名，Windows SmartScreen 可能提示"未知发布者"。
- 修改 hosts 会影响本机对所有进程解析这些域名的结果；除 SketchUp 生态外不应有其他影响。
- 使用风险自负。作者不对因使用本工具造成的任何损失负责。

---

## 已知限制

- 仅支持 Windows，界面为中文
- 依赖 PowerShell 5.1（系统自带）
- 「断网」靠域名清单，若 Trimble 启用未登记的 CDN 域名可能漏网；可在 `config.json` 的 `domains` 中补充后重跑安装脚本
- 「断网」会拦截订阅验证域名；若 SketchUp 提示重新登录，切「允许联网」完成后切回
- 自动守护在程序启动后约 1 秒生效，启动瞬间的少量请求可能已发出
- 已建立的 TCP 连接不会立即断开，重启 SketchUp / LayOut 后完全生效

---

## 目录结构

```
.
├─ 一键安装.bat
├─ 卸载.bat
├─ build.ps1                   生成发布 zip（自动排除 .git）
├─ README.md
├─ LICENSE
├─ .gitignore
├─ .gitattributes              锁定换行与二进制属性
├─ assets/
│  ├─ icon.ico                 应用图标（16/24/32/48/64/128/256）
│  └─ icon.png                 图标预览（README 用）
└─ src/
   ├─ SUNetSwitch-Setup.ps1    安装：部署、建规则、建任务、建快捷方式
   ├─ SUNetSwitch-Apply.ps1    切换逻辑（防火墙 + hosts）
   ├─ SUNetSwitch-GUI.ps1      开关界面（WinForms，自提权）
   ├─ SUNetSwitch-Watch.ps1    常驻守护（检测 SU/LO 启动）
   └─ uninstall.ps1            卸载
```

---

## 维护

重新打包发布：

```powershell
./build.ps1        # 生成 ../SU-NetSwitch.zip，自动排除 .git
```

让改动在本机生效（重新部署 + 重建规则与任务，幂等）：

```powershell
powershell -ExecutionPolicy Bypass -File .\src\SUNetSwitch-Setup.ps1
```

**编码约定**（踩过坑，改动时务必遵守）：

| 文件 | 编码 | 换行 |
|---|---|---|
| `*.bat` | UTF-8 **无 BOM** | CRLF |
| `*.ps1` | UTF-8 **带 BOM** | CRLF |
| `*.md` / `LICENSE` / `.gitignore` | UTF-8 无 BOM | LF |

> cmd.exe 遇到开头 BOM 会让第一行执行失败；Windows PowerShell 5.1 读中文脚本则需要 BOM。
> `.gitattributes` 已把 `*.ico` / `*.png` 标为 `binary`，避免被当文本重写损坏。

---


## 排错

| 现象 | 处理 |
|---|---|
| 点应用没反应 | 看 `C:\ProgramData\SUNetSwitch\apply.log` |
| 防火墙规则没生效 | 检查杀软是否拦截规则创建 |
| hosts 没生效 | `ipconfig /flushdns` |
| 启动 SU 未自动断网 | 看 `watch.log`；确认计划任务 `SUNetSwitch-Watch` 为「正在运行」 |
| 界面打不开 | `powershell -File C:\ProgramData\SUNetSwitch\SUNetSwitch-GUI.ps1` 看报错 |

---

## License

MIT
