# HarmonyOS 敏感文件识别测试

## PhoneRules 1.3 手机端

[工程与构建说明](PhoneRules/README.md) · [离线评测报告与交互演示](PhoneRules/validation/SensitiveText-Report.html) · [策略清单](PhoneRules/validation/policies.json) · [Node.js 测试结果](PhoneRules/validation/node-results.txt)

单条检测分为数据集原文、自编示例、手动输入。输入编号后点「查看」，导出 CSV 中的 `sample_index` 可直接用于查询。

- [wan9yu/pii-bench-zh](https://huggingface.co/datasets/wan9yu/pii-bench-zh) 共 8,000 条。1–5000 为正式文本，5001–8000 为聊天文本。
- 英文公开集 Privacy Gate Gold 共 206 条。
- 项目自编的 12 条情景用于单条演示。批量自检另有中文 52 条、英文 38 条。

严格过滤会复核号码校验位、金额单位和上下文，详见[过滤条件](PhoneRules/README.md#严格过滤)。

**版本提示**　`device/PhoneRules-unsigned.hap` 是历史产物。1.3 提供源码，尚未用 HarmonyOS SDK 编译或在真机验证。请在 DevEco Studio 打开 `PhoneRules` 目录，配置签名并构建。PC 端 SystemScan 保持原样。

使用 Node.js 24 在仓库根目录执行以下检查。新版 CSV 使用独立的列定义，请勿套用旧版 `tools/report.py`。

```sh
node PhoneRules/validation/check.mjs --full
node PhoneRules/validation/ui-state.mjs
node PhoneRules/validation/report-state.mjs
```

## 原有构建产物

两份工程各自可独立打开。device 目录中的两个调试 HAP 均未签名，在 HarmonyOS 6.0.1 SDK（API 21，6.0.1.112）上完成编译与打包检查。构建环境没有连接设备。尚未实测安装、系统接口、界面、文件访问和时延。离线结果来自 Node.js 24。构建使用 csukuangfj 托管的 Linux Command Line Tools 6.0.1.251 副本，下载包已核对镜像 SHA-256，未独立验证华为发布签名。正式使用时建议在本机官方 DevEco Studio 重编译。

## 先选工程

| 工程 | 目标设备和权限 | 验证目标 |
| --- | --- | --- |
| PhoneRules | 手机、平板、二合一设备，兼容 API 12，普通调试签名，无网络和企业权限 | ArkTS 应用规则对照。不会调用系统 scanFile |
| SystemScan | 鸿蒙 PC，设备类型 2in1，最低 API 21，需获批企业设备管理权限 | 真正调用 identifySensitiveContent.scanFile。报错后停止，不切换本地引擎 |

在 Windows 解压后，将 PhoneRules 或 SystemScan 作为根目录打开，勿选整个压缩包的顶层目录。已编译文件在 device 子目录。设备安装需要针对目标设备的有效签名。工程未附带证书、私钥或企业授权。

1. 安装支持 HarmonyOS 6.0.1 API 21 的 DevEco Studio，等待同步完成。若只有更新 SDK，请在工程配置中选对应已安装的 SDK，系统版兼容版本不得低于 API 21。
2. 手机对照版在 File → Project Structure → Signing Configs 配置调试签名，连接测试手机后 Run。正式包名是 com.example.scanrulesbench。
3. 系统版需要企业应用身份和有效的签名授权。默认包名 com.example.scansystembench。可将 AppScope/app.json5 中的 bundleName 修改为已获授权的测试包名并配置对应的签名和 Profile，或将测试页、Engine.ets、Bench.ts 和 rawfile 移入已有获批的设备管理应用。确认模块声明了 ohos.permission.ENTERPRISE_DATA_IDENTIFY_FILE。仅写权限名、普通自动签名或用户运行时授权均不能替代企业授权。本工程是测试入口，未实现设备注册和纳管。
4. 若仅需复现无签名构建，先在未配置签名的工程根目录打开已配置 DevEco 命令行工具的 PowerShell，执行以下命令。

```powershell
ohpm install
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

## SystemScan 操作示例

1. 启动后打开“仅银行卡”，选“卡号”，点“数据集规则”。查看命中片段和次数。切到“订单”再点一次。两项使用同样的虚拟 16 位数字，纯格式规则可能对两句都报警。
2. 选“身份证内的数字”再次检测。观察原始候选和应用追加的数字边界判断。“查看规则”可展开实际策略。
3. 选“门锁”点“补充规则”。对比“门锁 · 超出窗口”。系统文档规定组合策略只在关键词前后各 50 字节内搜索正则。选“医疗”点“补充规则”，否定句也会匹配病名。两组手动规则不参与原数据集评分。
4. 在批量区先运行快速 40 条（两组各前 20 条），再运行全部 8000 条。保留前台并避免熄屏。分别跑正式、聊天或全量均可，结果不会跨任务累加。为避免每条接口失败都被当作漏报，遇到异常即停。停止或失败后只评价已完成的条目，进度显示分母。
5. 点“导出逐条 CSV”选择保存位置。默认不导出明文、账号、文件路径或手动输入。新一轮会覆盖上轮内存结果。每条记录包含样本 ID、分组、引擎、各类别 TP/FP/FN 和单条耗时。单条耗时包含引擎调用，系统版还包含写入、关闭、路径拼接和删除临时文件，不包含评分、界面刷新和首次初始化。P95 取升序第 ceil(0.95 × n) 项。
6. 在压缩包解压后的顶层目录运行下列命令。Python 脚本仅使用标准库，按组统计并列出与离线结果不同的银行卡判断。Node.js 22.18 或更高版本可复现本地正则结果。系统版和原离线基准的规则分别位于 SystemScan/entry/src/main/ets/pages/Bench.ts 和 reference/Bench.ts。PhoneRules 1.3 的规则位于 PhoneRules/entry/src/main/ets/pages/Rules.ts。

```powershell
python .\tools\report.py "D:\reports\device.csv"
node .\tools\evaluate.mjs
python .\tools\report.py
```

## 系统版遇到错误如何判断

| 现象 | 排查方向 |
| --- | --- |
| 载入失败或无法安装 | 检查目标设备类型、系统版本、签名及受限权限配置。应用启动前失败时不会显示接口错误码 |
| 201 | 权限校验不通过。检查企业授权与实际 AccessToken。不能据此推断识别能力 |
| 801 | 该设备或系统构建不支持该能力 |
| 19110001 | 策略格式或参数范围异常。先只开银行卡，排除复杂字符范围等正则兼容问题 |
| 19110002 | 服务扫描超时。用短文本重试 |
| 19110003 | 不支持此路径、文件类型或访问权限。界面底部的可选文件框允许输入已有测试 TXT 的物理路径单独排查，不接受 URI |
| 19110004 | 系统服务异常，保留设备版本和日志 |

系统版将每条样本的 text 单独写为 UTF-8 TXT，将标准 EL2 应用缓存目录映射到当前用户和应用的物理路径，扫描完成后在 finally 中删除。系统服务能否读该目录取决于目标镜像，仍需真机确认。若单独扫描有权访问的外部测试 TXT 能成功而缓存文件报 19110003，则需将批量临时文件改到该设备明确允许的目录。外部文件测试只读，不参与评分。请只用合成内容，异常退出可能留下临时文件。不会读取邮件、短信、通讯录。

## SystemScan 与参考脚本的评分

使用 [wan9yu/pii-bench-zh](https://huggingface.co/datasets/wan9yu/pii-bench-zh) 的两个完整 JSONL，版本 c350b94897af668517ff5de237d89f2ce2eaa6f0。作者标注为 100% 合成、仅限研究评估，Apache-2.0。原说明和许可证在 reference/data 下。Hugging Face 将两份文件合为 train，本次未训练，作为全量评测语料使用。姓名、手机、身份证、地址、邮箱、银行卡、护照、车牌共 23206 个实体。无专门的密码、验证码、诊断标签，所有文本均含标注，不能估算无敏感信息时的总体误报率。

- 扫描器只收到正文与开发者提供的策略，不接触标注。系统接口返回标签、片段与次数，不提供位置。按每条文本的类别和精确原文一一配对，重复片段按 matchNumber 累计。同样内容在不同位置无法区分。未对手机号去空格或纠正边界。与严格起止位置评测有区别。
- TP 是配对成功数，FP 是多报数，FN 是漏报数。精确率为 TP/(TP+FP)，召回率为 TP/(TP+FN)，F1 为 2TP/(2TP+FP+FN)。未定义显示横线。仅银行卡模式不评价其他类别。
- 文本级银行卡提醒只看该条是否含卡号、是否产生至少一次卡号命中。误报率的分母为没有银行卡标注的 6634 条。应用后处理仅保留正文中至少有一次两侧都没有紧邻数字的候选，原始实体指标不受影响。
- 规则为测试工程编写。离线对照只尝试验证规则，系统正则方言、文本编码、匹配数量含义需用单条样本核对。系统端与参考脚本独立运行。
- Node 离线全量微平均 F1 为 78.46%。简单卡号规则导致 1348 条误提醒，均来自身份证的数字子串。在这批数据上追加边界检查后，误提醒为零。独立的同长度订单号仍会被误判。约束是在观察该语料后加入的，不能据此推断真实效果。聊天地址 F1 为 0，姓名和地址均不宜直接依赖当前正则。
- results/node_report.txt 有三组统计，node_rows.csv 有全量逐条评分，node_controls.json 有单条对照。上述结果均来自开发机，无设备指标。用“门锁”和“医疗”只能验证手写规则的效果，无法验证语义模型。

## 依据

- [华为 scanFile 与 Policy](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-identifysensitivecontent/)
- [设备管理应用权限](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/permissions-for-mdm-apps/)
- [应用沙箱与物理路径对应关系](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/app-sandbox-directory/)
- [OpenHarmony 的 N-API 绑定源码](https://github.com/openharmony/security_dlp_permission_service/blob/beec1a2309286cd96fcf50d75b46dd23fcb2aadb/interfaces/kits/identify_sensitive_content/napi/src/napi_identify_sensitive_content.cpp)
- [Stripe 测试卡号](https://docs.stripe.com/testing)
