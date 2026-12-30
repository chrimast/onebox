# Changelog

本文件记录 OneBox 的正式版本变更。

## [1.0.22] - 2026-12-30

- KNS 受管 Hysteria2 节点支持 UDP 端口跳跃，校验范围、间隔和端口冲突，防止独立命令修改受管配置。新装继续使用 MiChongs sing-box 单核。
- 隔离环境控制面 6 步通过；真实客户端和服务端通过用户态 UDP 转发跨 4 个端口下载 6 MiB 成功。真实 nftables 规则和重启恢复未实测。

## [1.0.21] - 2026-12-22

- 新增网页命令生成器、容器入口和 SBX 迁移说明；支持 XHTTP H3、H23、SOCKS5 和 AnyTLS Reality。KNS 自动优选失败时回退至 www.viewsonic.com。

## [1.0.20] - 2026-12-22

- 使用 MiChongs sing-box 安装和升级内核；新建 XHTTP Reality 节点支持 ENC、Vision 和 Padding，保留旧 Xray 管理。KNS 留空 SNI 时按节点出口地区优选，手动指定优先。

## [1.0.19] - 2026-12-08

- KNS adapter: AnyTLS accepts `security: "reality"`. No domain or certificate is needed: OneBox generates the Reality key pair and short ID (kept across reconfigure), picks a Reality SNI automatically when none is given, and writes a sing-box `anytls` inbound with `tls.reality`. `handshakeServer` and `handshakePort` work as for VLESS. Switching one instance between TLS and Reality removes the old self-signed certificate. Other protocols reject `security: "reality"`; discovery does not offer a Reality AnyTLS inbound for import.

## [1.0.18] - 2026-12-08

- Reality SNI auto-selection: a candidate whose `/` answers with any 3xx redirect now fails the probe (the HTTP status is read from the HEAD response). At most 16 candidates are probed; when a region plus the global sites exceed 16, regional sites come first, then global ones. Custom `--sni-hosts` lists are limited to 16 entries (was 256).
- The built-in catalog no longer lists sites that redirect `/` (`www.nic.cz`, `www.osaka-u.ac.jp`, `www.kyushu-u.ac.jp`, `www.hkust.edu.hk`, `www.ncku.edu.tw`, `www.ethz.ch`); the last preset is now `www.kernel.org`.

## [1.0.17] - 2026-12-08

- KNS adapter: AnyTLS accepts `paddingScheme` (validated, written as `padding_scheme` into the sing-box inbound) and the idle-session options (`idleSessionCheckInterval`, `idleSessionTimeout`, `minIdleSession`, accepted for the subscription side). Other protocols reject them.

## [1.0.16] - 2026-12-07

- KNS script update no longer requires a pinned SHA-256: without `upgrade.scriptSha256` the script just downloaded from `main` is the target. A digest, when given, is still enforced.

## [1.0.15] - 2026-12-07

- Add an interactive Xray menu (`x` in the main menu): add a VLESS + XHTTP + Reality node with prompted mode, path, padding and VLESS Encryption, list and show links, delete, start/stop/restart, update the Xray core, and run the Xray health check with recent logs.
- KNS adapter: Xray VLESS + XHTTP + Reality nodes can now be imported (read-only) and claimed. Claiming renames the inbound to `kns-<id>`, keeps the UUID, Reality keys, path and encryption, and rolls back the configuration and the instance record when the reload or the callback fails. Multi-user nodes, other transports and nodes without saved keys are reported as not importable, and a node already owned by a KNS instance cannot be claimed again.
- Discovery reports why an Xray node is not importable.

## [1.0.14] - 2026-12-07

- `onebox doctor` now checks the optional Xray runtime: binary, `xray.json`, `xray run -test`, service state and listening ports. A host with only Xray no longer reports the missing sing-box as a fault.
- `onebox logs --core xray` shows the `onebox-xray` service log; `--core xray` cannot be combined with `--tag` or `--source install`.
- `onebox status` keeps reporting Xray only when it is installed, and does not fail an Xray-only host.

## [1.0.13] - 2026-12-07

- Add an optional Xray-core runtime (`onebox-xray`, own binary, `xray.json` and service) next to sing-box: `onebox update --core xray` and `onebox add --protocol xhttp-reality` create VLESS + XHTTP + Reality + vision nodes with VLESS Encryption (default `native`) and XHTTP padding. `list`, `links`, `delete`, `status` and `uninstall` cover both runtimes.
- KNS adapter 1.9.0: new `xray` runtime and `vless-xhttp` protocol with `xhttpPath`, `xhttpMode`, `paddingBytes`, `encryption` and `encryptionAuth` options. Install, reconfigure, enable, disable, status, uninstall and update-kernel dispatch per runtime; Xray nodes are not importable or claimable yet.
- Self-update and bootstrap now fetch from `chrimast/onebox`.

## [1.0.12] - 2026-11-20

- Add Hysteria2 UDP port hopping for new and existing standalone nodes through the menu and `onebox hopping` command (Issue #2).
- Own a dedicated nftables redirect table, reserve configured UDP ranges, and restore or clear rules with systemd/OpenRC service lifecycle. Preserve hopping settings through configuration rollback, port changes, renames, deletion, and uninstall.
- Export official multi-port share URIs and Mihomo/sing-box client configuration fragments with hopping intervals; retain existing single-port behavior when hopping is disabled.
- Explicitly reject KNS import/takeover of hopping nodes until its client and subscription schema can represent their ranges.

## [1.0.11] - 2026-11-20

- Open the interactive menu without taking the operation lock, so an idle menu cannot block KNS or ACME renewal.
- Lock each selected mutation until it completes or its configuration transaction rolls back. Report contention in the menu and leave inspection available.
- Recheck the selected node under the lock before editing or deleting it. Preserve the shared lock file during uninstall.

## [1.0.10] - 2026-11-18

- Replace the Microsoft `bing.com` default for self-signed TLS certificates with `www.python.org`, a non-Microsoft open-source endpoint that supports TLS 1.3, HTTP/2, and QUIC.
- Apply the shared self-signed SNI consistently to Hysteria2, TUIC, AnyTLS, share links, and KNS legacy discovery/import.
- Read the certificate CN when `SELF_DOMAIN` is missing instead of falling back to a guessed domain.
- Keep the Reality SNI catalog and KNS adapter schema unchanged.

## [1.0.9] - 2026-11-14

- Add Netnod and NLnet Labs as European infrastructure candidates, expanding the default SNI catalog from 27 to 29 hosts.
- Restrict this addition to independent civilian organizations; leave government, state research, public-university, and registry candidates out of the new batch.
- Reuse the existing European region filter and ranking; keep adapter schema 1 and version `1.8.0`.
- Review organization identity and DNS/IPv4 ASN snapshots only; leave TLS, HTTP/2, and Reality suitability to each VPS.

## [1.0.8] - 2026-11-14

- Rank selected-region candidates ahead of global fallback endpoints within the same certificate-chain tier.
- Keep global endpoints as lower-priority fallback candidates instead of competing with regional institutions by latency.
- Keep the 27-domain SNI catalog unchanged; no domains were added or restored.

## [1.0.7] - 2026-11-14

- Correct the affiliation-region labels for Waikato, NCKU, and NCU.
- Prioritize a selected region's institutional candidates within the same certificate-chain tier; keep global endpoints as lower-priority fallback.
- Add an explicit Taiwan region for NCKU and NCU instead of grouping Taiwan under Southeast Asia/Singapore.
- Keep the 27-domain catalog unchanged; no domains were added or restored.

## [1.0.6] - 2026-11-14

- Replace high-profile corporate SNI defaults with open-source, research-network, RIR/NIR, and regional university endpoints.
- Remove built-in candidates hosted by Cloudflare and prune finance, commerce, gaming, media, airline, automotive, and other high-association categories.
- Diversify fallback presets across Fastly, Bunny, and research or numbering-authority networks; every VPS still verifies TLS 1.3, X25519, certificate trust, and HTTP/2 at runtime.
- Document that DNS, CDN, and ASN observations are snapshots and are not permanent domain metadata.
- Clarify that less-associated domains reduce visible network overlap but cannot guarantee resistance to blocking or active probing; VPS IP reputation and traffic behavior still matter.
- Refresh the README with compact badges, navigation, a feature overview, and a deployment diagram.

## [1.0.5] - 2026-11-11

- Remove fixed RAM/swap preflight thresholds from maintenance, node, and dependency operations; report failures from the actual command.
- Keep PID headroom checks and RAM-based SNI concurrency adjustment.

## [1.0.4] - 2026-11-11

- Include available swap in maintenance preflight, constrained by visible cgroup v2 swap or cgroup v1 memory+swap limits.
- Lower ordinary OneBox node commands to a 32 MiB RAM+swap gate; keep 64 MiB for kernel upgrades and first-time dependency setup.
- Keep SNI worker sizing RAM-only so swap does not increase scan concurrency.

## [1.0.3] - 2026-11-11

- Lower KNS memory preflight thresholds for read-only discovery and routine node changes so small-memory LXC probes are less likely to be blocked.
- Keep a separate 64 MiB reserve for sing-box kernel upgrades and first-time dependency initialization.
- Include measured available memory and the operation threshold in KNS resource errors.

## [1.0.2] - 2026-11-11

- 默认根据 OneBox 当前公网出口 IP 所在地区优选 Reality SNI 候选。
- 同证书链等级内优先地区匹配项，再按连接耗时排序；全球通用候选作为备选。
- 交互菜单默认使用地区自动识别；可通过 `--sni-region` 或 `--sni` 手动指定。
- 地区查询不可用时回退扫描全部地区候选，不阻断安装。
- 在 README 中说明地区识别方式、回退行为及公网出口 IP 查询。
