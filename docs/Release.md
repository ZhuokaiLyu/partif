# Partif 5.1.0-rc.18 source candidate · build 33

This bilingual candidate is **not a published release**. Keep RC17 intact. Do not create a tag, GitHub release, DMG, or public trial download until the English and Simplified Chinese UI, CLI/MCP instructions, installer behavior, and all RC17 workflows pass on a real Apple-silicon Mac.

## Bilingual release gate

1. Run `python3 Tests/i18n.py` and the manually triggered `Bilingual macOS candidate` GitHub Actions workflow. Record the actual commit and runner result; a workflow file is not proof that it ran.
2. On a clean Apple-silicon Mac, test first launch under Simplified Chinese, English, and one other system language. Chinese must select Chinese; English and the other language must select English. Switch languages in-app and reopen the main, fragments, manual, batch, PDF, long-image, export-confirmation, help, and privacy-risk surfaces.
3. Run positive and negative English instructions, including `Hide email addresses and file paths, keep error codes.` Confirm unknown qualifiers are rejected rather than ignored. Re-run the original Chinese instruction suite.
4. Build the app, CLI, and MCP server with the three checked-in scripts. Run the packaged app self-test and the complete test plan. Verify the app has no network entitlement and observe no outbound connection.
5. Create archives with `scripts/release.py` from the exact committed tree. Verify signatures, architecture, manifests, relative links, archive bytes, and SHA-256 values. Build a DMG only after those checks pass.
6. Install from the DMG with quarantine preserved. Test launch, language selection, file import, PNG/PDF/long-image/batch/manual/fragments, save/copy, CLI, and MCP. Confirm originals are unchanged and RC17 assets/releases remain available.
7. Only then create a new prerelease without overwriting RC17. Attach only artifacts produced and verified from the tested commit. Never claim notarization, screenshots, workflow runs, or pass results that were not observed.

[English installation](Install.en.md) · [中文安装](Install.md) · [测试](Tests.md) · [已知限制](../SECURITY.md)

[图文安装](Install.md) · [测试](Tests.md) · [已知限制](../SECURITY.md)

主窗口保留批处理、自动识别、PDF、长截图和手动工具。⇧⌘E 在单独窗口打开片段模式。命令行和本机 MCP 为可选工具，不会自行加载或接入客户端。本次提供未公证的 Apple 芯片试用版。目标系统 14+，仅在 macOS 26.6.2 上做本机测试。

生成下列四个归档后，运行 `bash scripts/dmg.sh ../partif-preview` 制作磁盘映像并另写 SHA256SUMS.txt 的发布副本到磁盘映像目录。使用新的输出目录。磁盘映像自带离线说明。磁盘映像容器的时间等字段可能改变，重新打包后要重新计算校验值。

## 历史改动

本页说明如何准备源码预览和开发测试包。三个程序均使用本机临时签名，未用 Developer ID 签名或经 Apple 公证。从网络下载后，macOS 可能阻止打开。请保留系统安全设置。可以审阅并自行构建源码，普通用户可等已公证的安装版。

## RC16 整组核对试验

桌面构建 29。普通单张图片遇到疑似断行或空标签时，桌面修正草稿可保留之后找到的位置，蓝框只提示。依然拦截，必须人工检查。此项不改变长图、PDF、必留任务和无人值守处理的原规则。

未修正、未保存的图片批次若仅因各图缺少不同的类别而停下，可在支持范围内明确改用常规隐私重新执行。指定必留、样式配置或原类别未被常规检查覆盖时不提供快捷入口。通用与三图检查会提示部分含可疑会话、邀请或签名参数的网址。断行、未识别的参数和已经整行遮挡的网址仍需人检查。两至六张可在逐张核对前调整本次导出顺序，原任务和普通草稿的顺序不变。识别阶段一轮汇总多张疑点，点“下一张疑点”跳转。每张优先提示一项，修改后须重新检查。缺失、完全重复等在识别前先处理。新增多张图片的顺序预览、通用检查和可选三图报障格式。每次只使用内存中的已处理 PNG，人工重新确认后分图或合成长图另存。指令中的“必留”仍逐个文件生效。没有改动助手的权限和接口。自动检查只提供线索，不能取代人工判断。有效字段上下分行会被三图模式拦截。

## RC15 批量补遮、限定公开与交付检查

多份结果可从「批次清单」按状态和原编号跳转。单图选「只公开框内」并保留一至三处时，手框和自动初选均可在复制或另存前集中查看成品裁片，默认返回检查。新增公开区域另行核对。同页多行完全相同的独立错误码允许逐行复读。自动公开选框仍要求标签唯一。

桌面版构建号 22。首页增加「账单示例」和「批量示例」。初选字段需在处理图中复读，自动标记必留区，扩大公开范围会提示。预览可逐框放大，建议仍检查整幅图。固定模板对完整落框的识别结果检查部分错位、裁断及行首变化。未识别内容和局部框仍可能仅按坐标套用。

同批同尺寸图片可复用人工补遮，先暂存、再逐份核对。相同像素的误遮仅提示，需在本份勾选并核对。混合另存可以排除未人工核对的自动副本。旧文件不变。命令行和后台支持发票号，收紧部分必留值和重复标签检查。未增加自动同意公开或覆盖文件的接口。

## RC14 修正与报错截图

「试用示例」载入虚构报错图，程序在本机识别邮箱、路径，复读错误码。也可单独选「预订示例」。命令行帮助已同步。引用昵称任务会检查部分损坏的扩展名和传输状态，候选仍需人逐屏核对。复扫单处疑点时自动定位长图，允许逐处保留或撤销。可切换「严格复核」禁用通知分组。分组只在当前页全部剩余疑点符合条件时出现，仍须人工查看所有裁片并确认。没有为 CLI 或 MCP 增加放行途径。

RC14 记录仅供历史对照。

## RC13 群聊与附件

选「引用昵称」时，长图里没有底色的引用也会参考同页其他发言、行距和字间空隙。遇到缺少右引号、账号与正文连成一串的短行，可能只标出蓝框。按 J、K 定位，再手动画框。蓝框本身不会遮挡或导出。通用附件标题要有对齐的大小或状态等线索才会保留。陌生文件名可能含姓名，可能整行被盖住。请逐个核对文件名，特别是没有下载状态、标题紧接人名、同名昵称或被截断的地方。复扫会参考本页实际遮挡位置。红框减少或没有红框都不能保证遮全。

RC13 处理带有文件大小的常用文档标题，补查扩展名前标点读错的带标签文件名。手动遮住姓名后，只有本页有相应遮挡、只剩可识别的通用后缀且状态行对齐时，才会省掉这类后缀提示。仍需核对被识别为通用词的人名。

RC11 的试验版本曾把部分金额、进度和时间标签拆成昵称与正文。RC12 收窄了补猜的条件，遇到像字段和值的短行就停止猜测。只在明确的引用昵称任务里应用本轮版式判断。独立行、小字间隙、重复通知和文件类型都是有限规则。没有大小等信息的附件和恰好叫状态词的昵称仍须查看。用户指定的匹配词及其他字段保持独立检查。助手没有新的自动放行能力。

在全新的测试目录运行下列命令。需要 Apple 芯片 Mac、Swift、Python 3 与 Pillow。测试程序在虚构图片上把自动建议绘成草稿，还会生成按标注遮好及刻意漏掉目标的两份对照，不能用于真实文件。按矩形测量，姓名必须全黑，正文和标题只要有一个像素变化就记一次。红框是否盖住漏项中心单独计数。

```sh
bash Tests/chat_bench.sh ../review-trial --review
```

## RC10 追加核对

多页姓名任务会在同一份文件内用前面已读到的姓名抬头，提示后续长页的小字疑点。只用于提醒，不据此自动盖住同名文字。后页才出现的抬头不会回查前页，换文件即重新开始。

## RC9 追加核对

处理带「姓名」抬头的长图时，程序会在小字中查找同名提及。若只读到右边的编号，还会尝试放大左边的文字。可疑处交给人核对。未标注的人名、别名和整行没读出来的内容仍可能漏掉。

只在长图姓名任务中追加疑点。单页至多复读八处，按原有方式暂停。只请求引用或同时请求引用时沿用 RC8 的人工检查，不会因本修订生成自动副本。

## RC8 复核范围

本版改动集中在长截图的引用昵称建议、工作清单的小字提醒，以及修改和复扫时的 J、K 定位。所有涉及「引用昵称」的任务仍需人工处理。图形界面、后台和命令行共享识别逻辑。示例只用于本机测试，不用于真实资料。

在 Apple 芯片 Mac 上先构建命令行工具，使用 Python 3 与 Pillow，在新建测试目录运行。普通文件会按真实命令行流程检查副本。群聊工具强制接受草稿以量化漏遮和误遮，不代表产品允许自动交付。请使用新的日志文件名。

```sh
bash build-cli.sh ../trial
python3 Tests/ordinary.py ../trial/partif-cli ../trial/docs.jsonl
python3 Tests/ordinary.py ../trial/partif-cli ../trial/challenge.jsonl --challenge
python3 Tests/record_layouts.py ../trial/partif-cli ../trial/records.jsonl
PYTHON=python3 bash Tests/chat_bench.sh ../chat-trial
python3 Tests/chat_variants.py ../chat-trial/bench ../chat-trial/groups.jsonl --held --tight
python3 Tests/chat_mixed.py ../chat-trial/bench ../chat-trial/mixed.jsonl
python3 Tests/chat_cards.py ../chat-trial/bench ../chat-trial/cards.jsonl
```

## 准备与复核

在 Apple 芯片 Mac 上使用含 macOS 26 或更新 SDK 的 Swift 工具链、系统签名工具及 Python 3.9 以上，无需安装 Python 第三方库。进入仓库根目录，使用已存在的父目录和全新的输出目录。

```sh
python3 scripts/release.py ../partif-preview
(cd ../partif-preview && shasum -a 256 -c SHA256SUMS.txt)
python3 scripts/release.py ../partif-preview --verify
```

第一行从允许的源码、文档及测试文件生成临时快照，用仓库里的三个构建脚本编译。归档仅保留列出的文件、相对路径和统一权限，未包含 Git 历史、桌面壁纸、扩展属性或构建缓存。先检查应用版本和资源、arm64、临时签名、加固运行时、图形版权限、常见本地路径和包内 Markdown 相对链接，再逐项重读 ZIP。命令不启动程序、不上传、不创建 Git 标签。

最后一行从当前源码重新编译并逐文件比对归档，再核对清单。建议使用相同工具链。不同编译器的产物可能不同。若已在同一源码版本上构建，可在打包与验包命令末尾都追加 `--bin ../build`，该目录应直接包含 `partif.app`、`partif-cli`、`partif-agent`。复用模式只证明归档与指定程序相符，无法独立证明程序源于这份源码。

**用本地 Git 提交验收。** 在已提交的版本上运行 `python3 scripts/release.py ../partif-preview --verify --git-ref HEAD`。也可以把 HEAD 换成本地标签或提交哈希。脚本读取 Git 树，将文件清单和每个文件的内容与打包快照比对，再从快照重建。遇到差异、缺件、多余条目或符号链接即退出。它不会修改 Git，也不检查远端标签或提交作者。未纳入白名单的本地杂项不会打包。增减发布文件时请同步维护 `scripts/release.py` 内的清单。

## 四个压缩包

| 文件名后缀 | 使用范围 |
| --- | --- |
| source.zip | 完整源码、构建与测试脚本、虚构样例和文档 |
| macOS-arm64.zip | 图形版，建议先使用内置示例，另存后逐页人工复核 |
| cli-macOS-arm64.zip | 可选命令行工具，继承调用者权限 |
| agent-macOS-arm64.zip | 可选本机 MCP 服务与三份样式配置，继承调用者权限 |

每个包保留 MIT 许可、[安全边界](../SECURITY.md)和[样图来源](Art.md)。仅把虚构材料用于公开反馈。未确认有私密漏洞受理渠道时，只公开询问联系方法，不贴原件、日志、密钥或漏洞细节。

## 发布检查

1. 检查待发布提交和文件清单，逐一审阅新增测试、文档、截图及素材授权。路径筛查无法发现所有隐私内容。按[测试说明](Tests.md)复核功能，记录实际运行系统、跳过项和已知限制。
2. 确认 Git 标签对应通过验证的提交，在 [GitHub 发布草稿](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) 中选择预发布。只提供已批准的附件；若只发源码，校验清单仅保留源码项。GitHub 自动生成的源码压缩包与本脚本产物可能有不同的哈希。核实[私密漏洞报告](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository)是否真的可用，再写入安全说明。
3. 普通用户渠道另做正式签名、公证及离线首启测试。详见 [Apple 公证流程](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow/)。图形应用应先装订公证票据再压缩，独立工具可选能装订票据的安装包。更改签名或包装后重新生成校验值。在干净 Mac 上保留下载隔离标记验证首次打开、导入、另存和复核，覆盖最低目标与当前系统。
