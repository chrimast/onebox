# 从 sbx 分批迁移到 OneBox

**保留旧服务和旧客户端配置，另建节点，按客户端分批切换。** 这里的无损指旧数据和回退通道完整保留，不是原链接免改，也不保证现有连接不断。要求旧链接继续可用的用户先留在 sbx。优先用另一台主机；同机要给新节点分配独立端口。

## 1. 在旧主机只读盘点

按 sbx `62776af` 的 `sbx.sh` 和 `container/nodejs/start.sh` 核对。以下命令从 OneBox 源码目录执行；`$HOME` 应指向当初安装 sbx 的用户目录。容器版用容器内实际目录或只读挂载目录，另记宿主机发布端口。

```bash
bash tools/sbx-ports.sh "$HOME/agsbx"
ss -H -lntu
```

助手只读已知端口标记文件，输出旧变量名、OneBox 协议名、**旧**端口；不读 `sb.json`、用户信息或链接，不联网、不执行迁移。没有记录或格式异常会返回非零。标记可能残留或缺失，重复记录不能累加。以实际运行的 `$HOME/agsbx/sb.json` 入站及监听为准，在本机核对下表的固定 tag 和端口；`sbox.json` 是客户端导出。不要打印配置、`sh.txt`、`jhsub.txt`、旧安装命令或运行 `sbx list` 来做报表。

| 旧变量 | `sbx.sh` 端口文件 | 旧入站 tag | `onebox add --protocol` | 新端口需求 |
| --- | --- | --- | --- | --- |
| `vlpt` | `port_vl_re` | `reality-vision` | `reality` | TCP |
| `xhpt` | `port_xh` | `xhttp-reality` | `xhttp-reality` | TCP，Reality + ENC |
| `xupt` | `port_xu` | `xhttp-h3` | `xhttp-h3` | UDP，TLS/H3 |
| `xcpt` | `port_xc` | `xhttp-h23` 和 `xc-quic` | `xhttp-h23` | 同号 TCP + UDP，只建一次 |
| `anpt` | `port_an` | `anytls-sb` | `anytls` | TCP，TLS |
| `arpt` | `port_ar` | `anyreality-sb` | `anytls-reality` | TCP，Reality |
| `hypt` | `port_hy2` | `hy2-sb` | `hysteria2` | UDP |
| `sopt` | `port_so` | `socks5-sb` | `socks5` | TCP，另测实际需要的 UDP 转发 |

容器入口以变量名本身作为端口文件名，该版本没有 `xupt`、`xcpt` 两组写入逻辑。自定义入站、多用户、额外路由或旧版其他协议逐项另审，不能只凭表格认定全迁完。

- 确认已有受保护的整机或卷快照可恢复，覆盖旧数据、服务定义、自动启动、证书续期和防火墙；容器保留原镜像、卷和部署定义。保留旧客户端配置，不上传快照或提取凭据。仅登记主机代号、协议、内外端口、批次、验证结果和回退负责人。
- 查清旧入口的 DNS、CDN、NAT、云安全组、IPv4/IPv6 和 HY2 跳跃范围。`ss` 看不到所有转发端口。避开所有这些端口及范围，尤其不能只看 TCP 就分配 `xcpt`。在另一台主机也需独立公网映射；同一公网地址和传输层端口不能同时指向两套服务。
- 不执行 `sbx rep`、`sbx del` 或重跑旧安装器。旧版重置会改写数据，部分路径还会清空 NAT `PREROUTING` 链。不要按进程名批量停止 `sing-box`。

## 2. 先在目标机建一个节点

用有运行中 systemd 或 OpenRC 的 Linux 主机，以 root 在干净的 Bash 会话中操作。不要沿用旧环境变量或开启命令跟踪、录屏和任务日志。没有 init 的旧容器不适合原地安装。首次安装用已核验的 OneBox 脚本；已有 OneBox 时跳过安装，先核对版本、现有节点和维护窗口。添加节点可能重启共享服务。

```bash
sh install.sh install --non-interactive
onebox --help
```

确认本机帮助支持所需协议再继续；若缺少新协议，先按 [OneBox 更新说明](../README.md) 更新并核对内核，不要拿相似协议代替。OneBox 使用 `/etc/onebox/config.json`、`/usr/local/lib/onebox/` 和独立的 `onebox` 服务。不要覆盖或软链接旧 `sb.json`，也不要把旧证书目录 `/root/sbxca` 作为长期依赖。

下面每行是一个备选例子，**一次只选对应的一行**，先换成已核实空闲的新端口和唯一 tag。`--firewall skip` 不代开防火墙，先确保主机和云端只允许试用来源，特别是 SOCKS5 不能暴露给公网。`add` 默认会显示凭据和链接，示例丢弃两个输出流并检查退出状态；失败就停，不要盲目重试。

```bash
onebox add --protocol reality --tag batch1-vl --port 18441 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
```

```bash
onebox add --protocol xhttp-reality --tag batch1-xh --port 18442 --enc native --enc-auth mlkem768 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol xhttp-h3 --tag batch1-xu --port 18443 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol xhttp-h23 --tag batch1-xc --port 18444 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol anytls --tag batch1-an --port 18445 --cert self --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol anytls-reality --tag batch1-ar --port 18446 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol hysteria2 --tag batch1-hy --port 18447 --cert self --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
onebox add --protocol socks5 --tag batch1-so --port 18448 --firewall skip --non-interactive >/dev/null 2>&1 || echo '添加失败，请暂停'
```

**不能只改客户端端口：**

- 即便部分 CLI 允许指定 UUID 或密码，也不能据此还原整条链接。这里由 OneBox 新生成凭据。旧 SOCKS5 的用户名和密码都取旧 UUID；新用户名就是 tag，另配新密码。不要把旧 UUID 填进 tag，或把密码写进命令行。
- Reality 重新核对 SNI、公钥、short ID；XHTTP 还要更新路径、模式、ALPN。旧 `xhpt` 用 Vision 和 VLESS Encryption，新客户端须按实际导出匹配 flow 和 encryption，不能混用旧密钥或改成普通 TCP Reality。
- 自签仅用于受控试验，须重新验证信任或指纹。原来使用受信证书的节点，正式切换前按 [证书说明](../README.md#-证书) 配好独立证书和续期，核对域名、SNI、CDN 回源与 H3 支持，不要关闭校验来过关。旧证书续期仍可能占用 80 端口。
- HY2 先用单端口测试。需要跳跃再为新节点单独规划不重叠的 `--hop-ports` 连续范围和放行规则，旧 `hyjpt` 或 DNAT 规则不会自动迁移。

## 3. 验证后按批切换

```bash
onebox check >/dev/null 2>&1 && onebox status >/dev/null 2>&1 && ss -H -lntu
```

1. 检查命令成功、预期监听齐全，旧节点仍可用。通过现有受控交付渠道把新节点交给一台试用客户端，另建配置、保留旧配置。需要导出时使用 `onebox links --tag` 加对应 tag，**只将输出直接送入已配置的安全接收端**，不要裸跑、贴进工单或写入盘点表。核对公网地址、外部端口及客户端支持的导入格式。
2. 从实际使用网络强制选中新节点，关闭自动回退，验证握手、DNS、真实请求和断线重连。H23 分别测 TCP/H2 和 UDP/H3，不能把降级到 H2 当作 H3 成功；HY2 另测 UDP 和实际跳跃。再切回旧配置做一次回退演练。
3. 一小组用户切换并观察一个业务高峰；通过后再扩下一批。每次新增后复测已迁节点。保持旧地址、映射、凭据和服务不变；不要提前全局改 DNS 或替换旧订阅。

**KNS 可选，独立于 sbx。** `onebox kns schema` 和 `onebox kns discover` 用于核对本机能力及 OneBox 已有入站，不扫描 `$HOME/agsbx`。`import` 涉及凭据交付，`claim` 会改写受支持的 OneBox 入站并重载服务，都不是本次盘点步骤。需要托管时按 [KNS 接口说明](../README.md#-komari-kns-适配器) 单独审批，以实际可导入性为准；不支持的节点继续由 OneBox CLI 管理。不要让 KNS 和 CLI 重复建同一个端口。

## 4. 回退与旧仓库退役

- **任一检查失败**：立即暂停扩批，让本批客户端切回保留的旧配置，验证旧入口实际流量。只撤回本批新增的访问放行；不要停止共享 OneBox 或恢复整机快照覆盖其他批次。记录失败环节，修复后从试用客户端重测。
- **全部通过后**：等所有客户端确认、旧入口在约定回退期内无业务、OneBox 重启及证书续期验证通过，再安排人工停旧服务。先确认目标程序路径确为 `/root/agsbx/sing-box`：旧 systemd 单元通常是 `sb.service`，OpenRC 是 `sing-box`。只在维护窗口停该实例，保留原启动方式；需要回退时启动同一旧实例、核对监听，再切回旧配置。容器或 nohup 由原部署方式管理，注意 `@reboot` 和 `.bashrc` 恢复逻辑。
- **归档前**：核对旧脚本下载、Pages 生成器、镜像构建、开机任务、监控、证书续期和运维手册不再依赖 sbx 仓库。确认旧服务不会意外自启后再归档仓库。旧数据、快照和回退说明按保留策略封存；端口回收、清理旧规则和销毁数据属于另一次变更。
