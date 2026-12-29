# OVH Console 一键安装

适用于 Linux x86_64 与 ARM64，无需 GitHub 账号。使用 Bash 执行下面的命令。

```bash
bash <(curl -fsSL -H "Accept: application/vnd.github.raw+json" https://api.github.com/repositories/1516949782/contents/install.sh)
```

安装器从本仓库的 GitHub Releases 下载对应架构的 Docker 镜像，校验 SHA-256 和镜像 ID 后运行。Debian 和 Ubuntu 未安装 Docker 时，会通过系统软件源安装 docker.io 并启动服务。其他系统请先安装 Docker。需要本地 Docker 权限，必要时会调用 sudo。

### 首次使用

在安装主机上打开 [控制台](http://127.0.0.1:20000/)，为 `admin` 设置并确认密码。面板仅监听回环地址，远程访问需要自行配置受保护的 HTTPS 反向代理。首次初始化请从本机或受信任的内网直连。

在可信内网直连时，可在安装命令末尾追加 `--bind 192.168.1.10 --port 20000`，将示例地址换成本机的内网地址。请限制首次访问来源，防止其他人抢先创建管理员。

- `--help` 显示安装参数。
- `--source` 仅下载本版本的对应源码和 AGPL 许可证。
- 容器名为 `ovh-console`，持久化数据卷为 `ovh-console-data`。备份须保留数据卷内全部文件，含隐藏的加密密钥。
- 本脚本仅支持新装，遇到同名容器、数据卷或端口被占用时会退出。已有服务不会被重启。

### 源码与许可

基于 [gokele/ovh](https://github.com/gokele/ovh) v0.4.46 修改，包含独服交付通知、救援测速和历史记录。修改版按 [AGPL-3.0](LICENSE) 分发。请在本仓库的 Releases 下载 `source.tar.gz` 获取对应源码及构建说明，GitHub 自动添加的 Source code 仅包含本安装仓库文件。
