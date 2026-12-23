---
name: effort-slider
description: 管理 Antigravity 思考强度快捷滑块插件（查看状态、修复快捷方式 CDP 参数、修改回环调试端口或卸载还原）。当用户提到“思考强度滑块”、“修复滑块快捷方式”、“滑块状态”或“卸载滑块插件”时使用。
---

# Antigravity 思考强度快捷滑块管理

本插件通过本机回环 CDP（默认 `127.0.0.1:9229`）与内置 Sidecar 向 Antigravity 主窗口 Model 一级下拉菜单注入「思考强度」快捷滑块，不修改 Antigravity 安装目录。

## 常用管理命令

- 查看插件、快捷方式参数与注入状态：
  `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\antigravity-effort-slider\scripts\manage.ps1" -Action status`
- 静默代理插件重建快捷方式后，一键重新追加 CDP 参数：
  `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\antigravity-effort-slider\scripts\manage.ps1" -Action repair-shortcuts`
- 修改回环调试端口：
  `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\antigravity-effort-slider\scripts\manage.ps1" -Action set-port -Port <端口号>`
- 卸载插件并精确还原桌面与开始菜单快捷方式：
  `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\antigravity-effort-slider\scripts\manage.ps1" -Action uninstall`
