# fnOS 操作手册

安装与升级步骤见 [项目 README](../README.md)。仪表盘、代理组、规则和配置编辑的完整操作见 [Clash-Manager 操作手册](https://github.com/chenpingonline/Clash-Manager/blob/master/docs/user-guide.md)。

## 导入订阅或 NAS 上的 YAML

- **远程订阅**　在「订阅配置 → 添加订阅」填写订阅地址。服务商要求特定 User-Agent 时，在同一窗口选择预设或输入自定义值。已有订阅可在「更多 → 订阅信息」修改；实际 User-Agent 变化后，下次更新会重新下载完整配置。
- **NAS 文件夹**　在 fnOS「系统设置 → 应用 → Clash for fnos → 访问权限」添加存放 YAML 的文件夹，回到「订阅配置 → 本机 Mihomo 配置」点击「重新扫描」。选择「导入」可先保存配置，选择「导入并应用」会立即切换。也可以直接上传 YAML 文件。

![添加远程订阅时展开 User-Agent 选项](images/add-subscription.jpg)

## 从局域网连接托管内核

其他设备要使用 NAS 转发流量时，在「设置 → 网络与端口」开启「允许局域网连接」，在客户端填写 NAS 的局域网 IP 和对应的代理端口。要给某个客户端固定节点或策略组，可在同页的「独立代理入口」为该配置添加 HTTP、SOCKS5 或 Mixed 入口。

其他设备要使用管理面板查看或控制内核时，打开同页 **Controller API → 监听设置**。默认的「仅本机」使用 `127.0.0.1`。要开放一个网卡，选择「指定地址」并填写 NAS 的网卡 IP；要监听全部 IPv4 网卡，选择「所有 IPv4 网卡」。在远端面板中填写可达的 NAS IP、Controller 端口和现有 Secret。保存会重启运行中的托管内核并验证连接，失败时恢复原配置；内核已停止时，下次启动生效。

![Controller 监听设置中的三种监听地址](images/controller-listen.jpg)

要查看设备流量进入 Mihomo 后匹配的规则与出口，在「设置 → 旁路由」开启「显示旁路由菜单」，再从侧栏进入。[旁路由检查与监控](bypass-router.md)

## 更换桌面图标与界面语言

在「设置 → 其他设置 → 软件图标」点击要使用的图标。默认是「星环猫」，也可选择「蓝紫猫咪」「蓝色地球」或「橙色火箭」。保存后刷新 fnOS 桌面，再重新打开应用窗口。

设置页右上角可以切换简体中文、English 或跟随系统。语言选择保存在当前浏览器中。

![其他设置中的软件图标选择](images/app-icons.jpg)

节点、规则和配置编辑器的界面见[操作截图索引](images/README.md)。
