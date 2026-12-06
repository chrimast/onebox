# OneBox 支持 VLESS + XHTTP + Reality + enc + padding（Xray 第二内核）任务文档

目标仓库：fork 自 `liuarui/onebox`（MIT，脚本 1.0.12，适配器 1.8.0）；KNS 插件 `liuarui/komari-plugin-kns`（AGPL-3.0-only，改动须开源）。
行号为 2026-12-06 读取 main 分支 `install.sh`（7100 行）时的位置，动手前以实际代码为准。

## 已决定

1. 采用第二个 runtime：`engine: xray`，`id: onebox-xray`；现有 `sing-box` / `onebox-main` 不动。
2. enc 默认 `native`（`mlkem768x25519plus.native.*`）。
3. 路线：Reality（不做 ECH；二者互斥）。
4. `xtls-rprx-vision` 与 xhttp 同用（已实测，见下）。
5. 第一期不做 xray 节点的接管（claim/import），返回明确的 unsupported；不做交互菜单，只做 CLI + KNS 路径。

## 第 1 步：手工验证（已完成）

环境：本机回环，Xray 26.11.9（linux-64，zip SHA256 `b651f7e1…ed95f82`，与官方 .dgst 一致）。Reality 目标 `www.microsoft.com:443`，经隧道访问 `https://www.apple.com/`。

| 用例 | 结果 |
|---|---|
| xhttp mode `stream-one` / `packet-up` / `stream-up` / `auto` + Reality + enc(native) + vision + `xPaddingBytes 100-1000` | 4 种均 HTTP 200，`run -test` 均通过 |
| 客户端 `encryption: none`（服务端开 enc） | 连接被重置，符合预期（enc 生效） |
| 去掉 `flow` | 仍 200（flow 对该组合可选，默认保留 vision） |

模板见 `templates/vless-xhttp-reality-enc.json`（仅占位符，无测试密钥）。

已确认的 Xray 26.11.9 命令输出格式（解析以此为准）：
- `xray x25519` → `PrivateKey: …` / `Password (PublicKey): …` / `Hash32: …`（**公钥行名是 `Password (PublicKey)`，不能沿用 sing-box 的 `PublicKey` 解析**）
- `xray vlessenc` → 输出两组认证（X25519、ML-KEM-768），每组含 `"decryption"` 与 `"encryption"`；服务端存 decryption，客户端用 encryption。默认取第一组（X25519）；ML-KEM-768 组串很长（约 2KB），作为可选项。
- `xray uuid`、`xray run -test -c <file>`（输出 `Configuration OK.`）

未解决的观察项：每次经隧道请求耗时约 5 秒（直连同站点远低于此）。回环测试未定位原因，可能来自 Reality 握手目标、xhttp 建连或测试机出站网络。第 3 步前要分别做直连、`stream-one`、不带 enc 的对照测速。

## 第 2 步：内核安装与服务

- [ ] `xray_ok` / `require_xray_binary` / `check_xray_config`（`xray run -test -c`）；参照 `kernel_ok` 1212、`check_kernel_config` 1232。
- [ ] `get_latest_xray_version`（`XTLS/Xray-core` releases）；`install_xray`：资产 `Xray-linux-64.zip` / `Xray-linux-arm64-v8a.zip`，用 `.dgst` 的 SHA2-256 校验；安装到 `/usr/local/lib/onebox/xray`，geo 数据文件按需处理。
- [ ] 依赖加 `unzip`（`ensure_deps`）；Alpine/BusyBox 的 unzip 要实测。
- [ ] 内核事务（`kernel_tx_finish` 1335，待读）覆盖 xray 的替换与回滚；最低版本常量 26.9.x。
- [ ] 服务：`onebox-xray`（systemd 单元 + OpenRC 脚本），`ExecStart=/usr/local/lib/onebox/xray run -c /etc/onebox/xray.json`；入站为 0 时只停 xray；`wait_xray_ready`；`service_is_active` 4978 / `snapshot_service_state` 4986 / `restore_service_state` 4998 参数化服务名。
- [ ] `menu_service_control` 4208、`cli_status` 5733、`cli_doctor` 5751、`cli_logs` 5810 增加 xray。
- [ ] `menu_update_kernel` 4255、`kns_update_kernel` 6079 按 runtime 分派。

## 第 3 步：节点生成与分享链接

- [ ] `kns_generate_node` 6259 新增 `vless-xhttp` 分支：uuid / x25519 / short id / vlessenc / 路径 / mode / padding；复用 `kns_previous_value` 以便 reconfigure 保持凭据。
- [ ] 复用 `resolve_reality_sni` 2490、`run_reality_sni_selection` 2300。
- [ ] `commit_xray_config`：校验失败自动回滚，语义对齐 `commit_config` 4865。
- [ ] `build_share_url` 3158 新增分支：`vless://uuid@host:port?encryption=<enc>&flow=xtls-rprx-vision&security=reality&sni=…&fp=chrome&pbk=…&sid=…&type=xhttp&path=…&mode=…&extra=<URL编码JSON，含 xPaddingBytes>#tag`。
- [ ] `load_secrets` 552 / `save_secret` 增加 xray 的客户端 enc 串存储；`read_node_fields` 3076、`read_all_tags` 3087、`resolve_conn` 3096 读取 xray 节点。
- [ ] 端口冲突检测：`check_port_in_config` 440、`check_port` 469、`kns_apply` 6550 同时覆盖 `config.json` 与 `xray.json`。

## 第 4 步：KNS 适配器与插件

OneBox：
- [ ] `KNS_ADAPTER_VERSION` 1.8.0 → 1.9.0，`ONEBOX_SCRIPT_VERSION` 同步提升。
- [ ] `kns_schema` 5855：`runtime` 增加 xray；`protocols` 增加 `vless-xhttp`（transport `tcp`，security `reality`）；补充 options 文档。
- [ ] `kns_request_validate` 6102：`runtime.engine` 允许 `sing-box|xray`；`options` 键白名单增加 `xhttpPath`、`xhttpMode`、`xhttpHost`、`paddingBytes`、`encryption`（含模式/0rtt 子选项）。白名单是 `keys - [...]` 严格检查，漏加会被拒。
- [ ] `kns_discover` 5875、`kns_status` 5990、`kns_runtime_status` 6017、`kns_toggle` 6672、`kns_uninstall` 6633 按 runtime 分派；`kns_open_instance_firewall` 6511 / `open_fw_port` 972 确认通用（待读）。
- [ ] 实例清单（`kns_instance_file` 5853）能容纳 xray 入站片段（待读）。

KNS 插件（`kns/index.js`、`subscription.js`，AGPL）：
- [ ] 协议白名单与校验、安装向导协议卡片和高级项（xhttp mode/path/padding、enc 开关）。
- [ ] 识别 `onebox-xray` runtime；固定 OneBox 版本锁定与兼容矩阵更新。
- [ ] 订阅输出：URI（V2RayN/NG）带 `type=xhttp&mode&extra&encryption`；Mihomo/Stash/Shadowrocket 等逐个核对支持后再输出；sing-box JSON、Surge 等不支持的格式自动跳过并提示。

## 第 5 步：清理、事务、回归

- [ ] `uninstall_all` 4742、`cleanup_node_secrets` 712、`remove_all_fw_rules` 1129、`remove_fw_record` 4966 覆盖 xray；`backup_config` 5216 / `restore_config_and_service` 5244 覆盖 `xray.json`；`cleanup_on_exit` 143 临时文件白名单。
- [ ] 回归：现有 sing-box 节点安装/接管/升级/卸载；双内核共存与跨配置端口冲突；Debian(systemd) 与 Alpine(OpenRC)；失败回滚；reconfigure 凭据保持；幂等键。
- [ ] 客户端实测：V2RayN/NG、Mihomo 等对 `type=xhttp` + `encryption` + `extra` 的实际支持。

## 远程安装行为（KNS，据 user-guide 与 `index.js` 阅读）

- 安装只在两种情况下发生：
  1. 管理员在“安装新节点”向导里“选择机器 → 选择协议 → 确认安装”，点确认后才下发；一次最多 10 台。
  2. 开启“自动部署新探针”后，对**设置完成之后新出现**的探针自动排队安装。该开关默认关闭，开启需单独勾选 root 安装授权；初始化时已存在的探针会被记录为基线，不会被安装。
- “连接设置/初始化”本身不会安装已发现的服务器，只同步探针并记录基线。
- “扫描已有节点”和“核查”是只读的，不安装、不改配置。
- 每台机器有“远程安装权限”勾选，默认开启。它只是允许被部署，不会自己触发安装；想更严可逐台取消。
- 想要“只在指定服务器并主动提交时安装”：保持“自动部署新探针”关闭即可，现有默认就满足。
- 说明：以上来自文档和源码检索，我没有在运行中的 KNS 上实测，也没有逐行核对 `autoProvisionNewProbes` 的初始值，默认关闭这一点依据 user-guide。
