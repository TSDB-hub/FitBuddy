# FitBuddy · 本地健身记录 App

一个纯本地的个人健身记录 iOS App：训练、饮食、饮水、体重/三围、训练计划全部按日期记录和查看。

- 无账号、无服务器、无网络请求，数据只存在手机本地（SwiftData / SQLite）
- 仅请求通知权限，用于每日记录提醒
- 体重单位支持「斤」和「kg」切换

设计文档见 [docs/requirements.md](docs/requirements.md)。

## 功能

**今日**
- 今日总览：碳水、蛋白质、脂肪、饮水
- 训练、饮食、饮水、体重卡片，附 7 天迷你趋势
- 身体数据（胸围、腰围、臂围等，可自定义字段）

**训练**
- 记录每个动作的每一组：次数 + 重量，一组可包含多个重量档位（递减组），支持自重
- 动作列表按 `N×M 重量` 合并显示（如 `4×12 60kg + 2×10 50kg`）
- 训练计划：由多个板块组成，按计划顺序循环推荐训练日；「设为休息日」在当天已有记录时会二次确认，避免误删
- 动作库：按大类（臀腿、胸、背、肩、手臂、腹、体态、其他动作）分组，支持自定义动作并归类

**饮食 / 饮水 / 体重**
- 饮食：手填碳水、蛋白质、脂肪三个宏量数字，按餐次记录
- 饮水：快捷添加、每日目标与进度
- 体重：斤 / kg 切换，记录历史与较上次变化

**日历与统计**
- 日历视图：标记每天的训练板块 / 休息日，查看某天的体重、饮食、饮水、训练摘要
- 趋势页：体重、饮水、饮食宏量等的折线统计，支持日 / 周 / 月 / 年；周视图为以当天为最后一天的近 7 天，月/年只统计到当天

**其他**
- 每日本地通知提醒（当天全部记录完即不发）
- 数据导出 CSV
- 备份导入：支持通过应用内「导入备份」从 JSON 备份恢复本地数据
- 支持文件共享（可在「文件」App 中访问 Documents 目录）

## 技术栈

- Swift 5 / SwiftUI
- SwiftData（iOS 17+）
- Swift Charts
- UserNotifications（本地通知）
- Xcode 工程：`FitnessAssistant.xcodeproj`

## 目录结构

```
FitnessAssistant/
  FitnessAssistantApp.swift   应用入口、启动备份导入
  Info.plist                  开启文件共享
  Models/                     数据模型、Repository、计划引擎、动作库、统计计算、种子数据、通知调度
  Theme/                      配色、字体、间距
  Views/                      今日、日历/趋势、记录与计划、个人设置等页面和通用组件
FitnessAssistant.xcodeproj    Xcode 工程
Assets.xcassets               App 图标与强调色
docs/requirements.md          需求与设计说明
```

## 构建与运行

1. 用 Xcode 打开 `FitnessAssistant.xcodeproj`（需要支持 iOS 17 的 Xcode 15 及以上版本）。
2. 在 target 的 **Signing & Capabilities** 里选择自己的开发团队，并把 **Bundle Identifier** 改成自己独有的（仓库里默认是 `com.severance.mobile.yuhsGW`）。
3. 选择模拟器或已连接的真机，运行即可。
4. 真机安装需要自行签名。

> 说明：仓库仅包含应用代码与文档，不包含任何用户数据、签名证书或描述文件。

## 数据与隐私

- 所有记录保存在 App 本地的 SwiftData 数据库中，不上传任何服务器。
- 应用内「导入备份」读取的备份文件为 JSON，存放在 `Documents/FitBuddy_backup.json`，导入成功后会删除该文件。
