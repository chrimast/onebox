# OneBox 容器入口

在仓库根目录构建。Dockerfile 只复制本仓库脚本和入口，构建时 source `install.sh`，用 `get_latest_version` 和 `install_kernel … preserve` 安装 MiChongs sing-box。需要能访问 Debian 软件源和 GitHub。可用构建参数 `SB_VERSION` 指定不带 v 的版本。启动时再次 source，复用 CLI 的 `socks_inbounds`、`kns_mi_xhttp` 和已有的 `kns_generate_node`，合并入站并用 `check_kernel_config` 检查。无需 systemd、特权模式或宿主网络。

## 本机试用

```bash
# 在同一个终端执行；已有 uuid 时不要重新生成
export uuid=$(python3 -c 'import uuid; print(uuid.uuid4())')
docker compose -f container/compose.yaml config -q
docker compose -f container/compose.yaml up -d --build
curl -fsS http://127.0.0.1:3000/
docker compose -f container/compose.yaml down
```

`/` 返回 OK，`/<uuid>` 返回明文分享链接，每行一个。路径和内容都含凭据，不要公开日志、完整 Compose 配置、环境或数据卷。请将随机 uuid 保存在密码管理器中，重建时重新注入。订阅只建议本地访问；远程使用需自行配置 HTTPS、访问控制并关闭路径日志。

示例只绑定宿主回环地址。对外使用时设置 `DOMAIN`，按需调整节点绑定地址、防火墙和端口映射，内外端口保持一致。修改 Compose 的 `environment` 添加或删除协议，并同步 `ports`。未设置表示关闭，显式空字符串表示沿用卷中端口，首次随机；Docker 不会自动映射随机端口，建议固定。同一传输层不能重复占用端口。`xhpt` 和 `xupt` 可以同时填 `18446`，分别映射 `/tcp` 和 `/udp`。

|变量|用途|
|---|---|
|`uuid`|必填，随机标准 UUID，同时用作订阅路径、VLESS ID 和其他节点密码|
|`DOMAIN` / `cdnym`|客户端地址，前者优先，填写域名或裸 IP；示例默认 127.0.0.1，不自动查询公网地址|
|`NAME` / `name`|节点名前缀，小写优先|
|`PORT`|HTTP 端口，默认 3000；修改时同步映射和健康检查|
|`reym`|Reality 目标及证书 SNI，默认取主脚本 DEFAULT_SELF_SNI|
|`ippz`|节点监听地址族，4 默认、6 使用 ::；不控制出口，IPv6 依赖 Docker 网络|
|`anpt` / `hypt`|AnyTLS TCP / Hysteria2 UDP；默认自签，客户端会跳过证书校验，仅适合测试|
|`vlpt` / `xhpt`|VLESS Vision Reality TCP / VLESS XHTTP Reality TCP（auto）|
|`arpt`|AnyTLS Reality TCP，依赖主脚本及客户端支持|
|`sopt`|SOCKS5 TCP，用户名 `sopt`，密码为 `uuid`，仅在可信网络使用|
|`xupt`|XHTTP H3，映射 UDP|
|`xhpt_enc` / `xupt_enc`|`none`（默认）、`native`、`xorpub` 或 `random`|
|`xhpt_enc_auth` / `xupt_enc_auth`|启用 ENC 后用 `x25519`（默认）或 `mlkem768`|
|`xhpt_padding` / `xupt_padding`|`off`（默认）、`N` 或 `MIN-MAX`，如 `100-1000`|
|`xhpt_flow` / `xupt_flow`|`none`（默认）、`xtls-rprx-vision` 或 `xtls-rprx-vision-udp443`|
|`WS`|设为 `1` 开启 SBX 兼容 VLESS WebSocket，可单独启用；默认关闭|

在 `compose.yaml` 中取消对应环境变量和端口映射的注释即可。容器保留旧默认值，两个协议分别生成分享链接。`-udp443` 只在客户端链接中保留，服务端使用普通 Vision。H3 使用 TLS，默认自签，仅适合测试。

旧 `xcpt` 即使留空也会阻止启动。请删除该变量，按需分别选择 `xhpt` 和 `xupt`，再导入新链接。`xhpt` 使用 Reality，不能沿用旧 TLS/H2 客户端配置。

WS 复用 `PORT` 的 `/`，普通 GET 仍返回 OK，升级请求交给容器内回环监听的 sing-box 验证 UUID。订阅首行使用 `DOMAIN:443` 和 TLS，需在上游终止 TLS 并转发 WebSocket Upgrade。

## 范围

只跑 sing-box 和 Python 标准库 HTTP 服务，任一退出容器即退出。没有接入 Xray、自动签证、端口跳跃或宿主服务管理。升级需重新构建镜像（刷新已缓存内核用 `build --no-cache`）。

运行用户为 65532，`/etc/onebox` 使用独占命名卷，保留 Reality 密钥、路径和节点状态。勿挂载宿主 OneBox 目录；多个实例不能共享卷。删除协议会停止监听，卷中仍保留其历史状态。替换主脚本后请重新构建并检查协议兼容性。
