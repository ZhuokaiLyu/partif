# 可复现检查 / Reproducible checks

## Bilingual portable check

`python3 Tests/i18n.py` checks the bilingual source contract, system-language fallback, manual language actions, CLI/MCP compatibility fields, build inputs, bundle localizations, fictional English fixtures, and absence of a network entitlement. It runs without macOS but is a static check: it does **not** prove that Swift compiled, AppKit rendered, Vision recognized text, an installer opened, or any legacy workflow passed.

The manual `Bilingual macOS candidate` Actions workflow builds all three programs on GitHub's standard macOS runner, runs the packaged self-test and existing test script, and checks bilingual CLI help. Its result must be read from GitHub before citing it. Full release approval still requires the real-Mac checklist in [Release.md](Release.md).

RC19 的 Tests/window.sh 会短暂打开本地窗口，用虚构消息核对跨窗口选取、另存、确认失效和任务保留。Tests/evidence.sh 独立检查 PNG 结构、选区、剪贴板和失败路径。

从源码根目录运行。需要登录的 macOS 图形会话、Swift 工具链及用于生成测试文档和独立解析成品的 Python 环境。应用本身不依赖 Python。测试只应在独立的、空的 QA 目录运行，脚本会重建固定名称的测试样本。下列命令使用同一套临时样本。除手动配置开发依赖外，不需连接外部服务。

```sh
export QA_DIR="$(mktemp -d)"
# Use a Python 3 environment with Pillow, numpy, reportlab and pypdf.
export PYTHON=python3
bash Tests/run.sh
driver=Tests/LanguageTests.swift bash Tests/window.sh
"$PYTHON" Tests/english.py ../build/partif-cli
"$PYTHON" Tests/english_pixels.py ../build/partif-cli
bash Tests/screens.sh --clipboard-test --vision-test
bash Tests/vision.sh
bash Tests/scenes.sh
bash Tests/repair.sh
bash Tests/handoff.sh
bash Tests/evidence.sh
bash Tests/window.sh
"$PYTHON" Tests/disclosure.py "$QA_DIR/disclosure"
"$PYTHON" Tests/adjacent.py "$QA_DIR/adjacent" "$QA_DIR/disclosure/disclosure"
"$PYTHON" Tests/cents.py "$QA_DIR/cents" "$QA_DIR/disclosure/disclosure"
bash build-agent.sh
"$PYTHON" Tests/background.py ../build/partif-agent Tests/booking.png "$QA_DIR/rpc"
"$PYTHON" Tests/styles.py ../build/partif-agent "$QA_DIR/policy"
"$PYTHON" Tests/workflow.py ../build/partif-agent "$QA_DIR/workflow"
"$PYTHON" Tests/receipts.py ../build/partif-agent "$QA_DIR/receipts"
"$PYTHON" Tests/fields.py ../build/partif-agent "$QA_DIR/fields"
bash build.sh
bash build-cli.sh
"$PYTHON" Tests/delivery.py ../build/partif-cli "$QA_DIR/delivery"
"$PYTHON" Tests/support.py ../build/partif-cli ../build/partif-agent "$QA_DIR"
"$PYTHON" Tests/boundary.py ../build/partif-cli "$QA_DIR/boundary"
"$PYTHON" Tests/agent.py ../build/partif-cli
../build/partif.app/Contents/MacOS/partif --self-test
```

- 图像样例只包含虚构资料。人脸正例可选，若有本地 scikit-image 数据，用 `bash Tests/vision.sh /path/to/skimage/data/astronaut.png`。运行时不自动下载。剪贴板测试使用单独的临时粘贴板。
- 本机复核使用 Swift 6.4 的 Swift 5 语言模式、Python 3.12、Pillow 13.0.0、NumPy 2.3.5、reportlab 4.4.9 和 pypdf 6.21.4。模型及字体可能随系统版本而异。沙箱再套沙箱可能阻止芯片推理和 HEIC 编码，HEIC 样本生成若跳过，日志会标明 SKIP。

## 5.1 RC15 交付与复用

所有样本均为虚构。Tests/delivery.py 检查 28 张图与一份分页文本。生成副本时，对照原图的必留文字区域和应遮邮箱。同页多行相同的独立错误码要逐行复读。冲突的错误码、重复账单字段与发票三项跨页时不得写出待复核副本。

Tests/adjacent.py 复用上一条命令编译的测试程序。140 张图逐张按像素去重，覆盖四种字体、贴近金额和编号的数字、浅色尾注、日期和小标记。要求四种字体的两类普通样本均能选框。任何出件都要检查邻字是否夹带，指定保留区域的主体笔画是否完整。测试不会检查用户对字段含义的判断。

Tests/cents.py 沿用同一测试程序。96 张中英文图覆盖正常金额，以及旁边独立数字看起来像金额小数位的情况。刻意按绘制来源区分相邻字符，像素有时无法判断含义。宁可人工框选。该检查限制错误建议，不能衡量普通账单的可用率。

修正测试还检查了清空选框后切换打码方式仍保留公开边界、复制取消时独立剪贴板不变、按成品截取三处画面、拒绝初选后手框的另存确认、批准后的实际 PNG 与预览编码一致。批次清单测试调用原生菜单动作，核对编号与分组，确认切换项目不会加载原图。系统保存面板及真人操作效率需另验。

固定模板另测五张图。以一页虚构工单为参考，仅相符的一份应生成文件。插入新行、整体错位、缩放、文字延长的四份须跳过。对可读的完整行，增加行首不同和定位证据不足的对照。只测有限版式。

Tests/disclosure.py 编译独立测试入口，直接调用桌面初选和成品编码逻辑。50 张图片含中英文标签、相邻账号、邻近等高数字、小字号、窄标记、压缩、深色、重复与不完整字段。输出须保留指定字迹、指定隐私像素全黑、字框外 12 像素以外没有可见内容。压缩样例的保留检查排除低对比压缩噪点。部分难例允许不生成选区。脚本要求两类普通、深色、压缩、宽间隔样本以及中英文扩展标注的三张指定样本均成功。

Tests/repair.sh 使用离屏 AppKit 和回调执行。十张同版图片检查三框复用、暂存撤下、撤销、逐份核对及保存。三张同版图片另用人工注入的误遮框验证相同项与一像素差异。三份混合结果验证排除自动项和保留原编号。另有十张不同排版的图片，用第一张作参考，其余比较固定坐标、识别框对齐和带局部检查的复用建议。比较生成的是测试草稿，未模拟用户接受。不同系统上 Vision 的建议数可能不同。

这些回归样本已参与调试。脚本通过不代表陌生材料的准确率、用户操作速度或系统分享流程已经验证。

## 5.1 RC 3 单据回归

2026-12-20 在本机用 receipts.py 生成 14 张虚构取货单，要求遮电话并保留日期与金额。RC2 在同一批图片上产出 3 张。RC3 产出 9 张，测试要求号码矩形全黑、日期与金额矩形逐像素不变。04 无电话，09 间距不足，10 和 11 分别缺金额和日期，12 含分机且金额同行，均须拦截。未明确允许部分另存时整个混合批次不能写出。前六张与原对照逐字节相同。08 曾用于调整查找边缘的范围，所有样本都属于开发回归，不是盲测。

## 5.1 RC 2 材质回归

2026-12-18 在 macOS 26.6.2 上运行上述测试。六种材质和七种预设颜色共 42 组均检查了重叠选区、反向公开、改变框内像素前后的 PNG/PDF、故意篡改和回读。另测 1×1、2×61、103×4、21×92、93×93 五种尺寸。independent.py 用独立解析器核对框外像素、纯色值、像素单元和 PDF 结构。原 22 份截图和 62 份文本回归均通过，详见下方。未测任意 RGB 全集，也未据此估计漏检率。

## 5.1 RC 与 agent 1.2

boundary.py 对合成截图的指定区域逐像素检查，同时验证两个拒绝输出的对照。需要系统字体 STHeiti Medium。workflow.py 批量提交虚构文本，检查输出 PDF 页内图像的文字带、必留行、拦截类型和已有文件。safe 允许明确拦截，copy 必须出件。已公开给研发的样本属于回归，不能用通过率估算真实识别率。DetectionTests.swift 单独把残留内容交给复扫，另测金额改变及重复值位置不符。第二种文字识别设置仍使用同一个 Vision 框架。

2026-12-18 在 macOS 26.6.2 上实测，22 个截图场景有 20 个按目标遮挡并生成副本，2 个按预期拦截。62 份文本有 50 份 PDF 符合预设图面检查，12 份被拦截，含 7 份断行或缺值、2 份必留冲突，另有缺标签、缺目标、页面无匹配各一份。BlindM 和 BlindN 最初在中间版上独立留出，现已纳入回归。未验证真实资料的漏检率、其他系统或外部助手端到端操作。

## 5.0 与 agent 1.1

Scenes.swift 在合成材料上用手动矩形调用 Review，生成六种用途的校样，不计算 OCR 准确率。styles.py 用合成预订单向真实标准输入输出服务发请求，覆盖固定、建议、自动、只读配置、五类场景、未知场景、超范围指令、追问和回退。要求固定与建议两份输出逐字节相同。ScreenTests.swift 检查偏好表单的选择回读与任务状态，无需保存个人偏好。仅使用新建的测试目录。

## partif 4.0.0 · 2026-12-18 本机结果

本次检查使用一台 Apple 芯片 Mac。图形版和命令行均以 arm64 macOS 14 为部署目标。四套脚本退出码为 0。引擎、识别、界面、命令行日志分别有 60、32、115、4 行 PASS。行数包括控件点击和多条断言，不能作为用例数或准确率。

- **任务页**　AppKit 离屏窗口中模拟文本输入与回车、直接触发按钮并检查无障碍标签。内置预订单遮住姓名、电话各一处。任务状态中未展示输入路径，原图未装入画布。测试代码直接绑定预选目录，再触发另存并回读字节。重复保存、改动时旧结果失效、停止、清空、更换输入取消目标和追问上下文、混合批次首先定位拦截项等检查通过。
- **保留范围**　追加邮箱后没有匹配，再换松绿。修复前，测试在保留被拦截类别的断言处失败。修复后，即使任务被拦截或取消，换色仍沿用最近提交的有效要求。新测试验证了再次执行仍拒绝生成缺少邮箱的副本。
- **颜色与遮挡**　对七色与六种材质的 42 个组合及 6 条自定义指令做了解析往返。原版与海蓝两组共 12 种材质另做了实际成对输入、PNG、PDF、公开像素、独立解析和篡改拒绝检查。未将全部 RGB 值或所有组合逐一实测。保留 HEIC、真实 Vision 人脸正例（已安装的 scikit-image 宇航员样本）、OCR、二维码、批处理和独立临时粘贴板回归。损坏 PDF 的负例会触发 Core Graphics 诊断。
- **命令行**　使用交付压缩包解压的可执行文件，输入虚构 TXT，核对 JSON 及退出码。无输出目录时没有生成副本。缺少类别、含否定条件、透明度、冲突颜色、未知字段或超长报文均被拦截。三项混合批次只生成一份副本，独立解析器在图片型 PDF 中找到指定的 RGB (228, 147, 71)，未提取到文字。同名输出目录再次调用被拒绝，原文件与已有成品的字节未变。命令行文档的临时样例执行通过。
- **交付物**　应用与命令行解压后均通过严格本地签名验证，与打包前的成品一致。解压的图形版通过内置任务、Vision、手动画框、保存及回读自检。抽看浅色、深色、紧凑布局、任务结果、拦截、彩色编辑及实际样例成品。预览图为离屏渲染，不含系统标题栏。

**尚未验证**　未启用真实 Skydive 会话或语音。未通过前台系统文件选择框、跨机兼容性、断网抓包、全面辅助功能或第三方安全审计验收。采用本地 ad hoc 签名，未获 Apple 公证。屏幕协作可能传出窗口内容。识别与复扫可能同时漏检，导出前后都需人工核验。

## partif 3.1.0 · 2026-12-18 本机结果

本轮重做了字标、图标、首页相纸与玻璃、编辑画布、六种样式选择和复核页。首页的玻璃只对内置样片做模糊。真实文件的材质仍由独立的遮挡合成器生成。与 3.0 的源码比对，导出、像素核验、识别和批处理引擎未变。

- 在一台 Apple 芯片 Mac 上运行上述三组脚本，退出码均为 0。引擎及独立解析、识别及批处理、界面三组日志分别记录 54、32、69 行 PASS，包含按钮可用性等步骤，不能当作独立场景数或识别准确率。
- 新增了点击首页照片、预览返回保留编辑、缩放反馈、单选区防空操作和截图控件边界检查。各次截图核对按钮与翻页菜单是否超出窗口或两两相交，确认画布滚动区不与缩放条重叠。没有覆盖所有系统弹窗、手势或辅助功能。
- 同一选区按纯黑、胶带、纯黑依次切换。旧绘制方式在纯黑模式下仍显示胶带纹理，新增断言首次复现失败。修正后两次纯黑状态及实际 PNG 的中央 17 × 17 取样区域 RGB 均为 0。胶带纹理的同区域有非零值。三个状态使用相同选区。
- 通过本机 Vision 检查内置预订单，复扫能找到刻意露出的手机号并阻断未确认的导出。使用雾墨遮挡后，本次复扫未发现匹配。识别可能漏检。复制、粘贴测试使用独立临时粘贴板。
- AppKit 离屏渲染的窗口内容包括 880 × 608、1060 × 708、1120 × 732、1260 × 608 和 1440 × 900。人工抽看了浅色、深色、紧凑窗口、编辑、复核、复扫提示等静帧。截图不含系统标题栏。未在前台实测整套鼠标或触控板交互。
- 交付应用经本地 ad hoc 签名。解压后通过严格签名验证和包内自检，包括内置示例、画框、PNG 保存回读及本地 Vision 电话识别。未获 Apple 公证，未跨机验证，未进行第三方安全审计。

## partif 3.0.0 · 2026-12-18 本机结果

正式编译目标 arm64 macOS 14，实际测试在一台 Apple 芯片 Mac 上进行。最终三组测试脚本退出码均为 0，以下是实测范围。屏幕图由 AppKit 离屏渲染，包括 1060 × 708 和 880 × 608。没有通过系统级鼠标自动化操作日常桌面。

- 六种样式分别比较了只改变隐藏信息的两份输入。两种 PNG 模式和多页 PDF 成对逐字节相同。重叠黑框、反向选区、重新解码像素、故意篡改一处颜色通道的拒绝路径通过。Pillow、NumPy 及 pypdf 独立检查了各款不透明 PNG 的框外像素、材质差异和 PDF 结构。
- 必留区与遮挡冲突一个像素、被跳页和公开选区留缝均拦截。相邻公开框完整拼合时允许必留。多个公开框拼满整页仍需额外确认，已用单独反例复现并回归。
- 实测移动、边角缩放、键盘微调、叠加、删除、撤销、Esc 取消草稿、缩放锚点、复扫疑点暂停导出。样例重复公开电话时复扫命中，应用雾墨遮住姓名和电话后复扫未命中。固定模板不参与复扫。另测了雾墨批量 PDF 的复扫和回读。
- HEIC、Vision 和独立临时粘贴板在具备系统服务的会话中复验。签名应用自检输出两处匹配，其中包括电话。

| 检查 | 本轮观察 |
| --- | --- |
| 成对输入 | 普通遮挡 PNG、只公开框内 PNG、带附件及跳页的 PDF，三组各自逐字节相同。独立解析器检查了 PNG 数据块、PDF 对象、文本、附件与遮挡像素。 |
| JPEG 边缘 | 这对人工样本中，外扩 8 像素时有 1107 个输出像素不同。外扩 24 像素后为 0。不能外推为通用安全距离。 |
| 算法 | 160 组重叠和边界框逐像素对照。上一版与本版四种策略的 16 组交集通过。将未遮原图冒充预览时，对照检查拒绝。 |
| 模型 | 虚构中文标签、手机、邮箱、自定义关键词、合成二维码、公开的 skimage 宇航员样图均命中。没有进行大样本准确率或各语言覆盖率测量。 |
| 混合批次 | 两份待核副本；无命中页、含批注各跳过一份；损坏输入单独失败，未阻断后续文件。另测同尺寸复用、模板不匹配、取消和缺失输出路径。 |
| 保留内容 | 纯文本最初行距过密，遮挡侵入下一行。加大行距后，复扫未再命中被遮四行，公开行 hello world 仍可识别。人工查看了该 PDF 的渲染结果。 |
| 交互 | 离屏查看编辑、预览、版本对比与小窗口，验证撤销、恢复保护、剪贴板往返、跳页及未遮挡确认。最终签名程序用内置样本通过离屏启动、Vision 手机号匹配、PNG 保存和回读。 |

无法据此保证所有系统组合的行为。故意损坏的 PDF 会触发 Core Graphics 诊断。没有手动在前台点选系统文件或目录面板，没有第三方安全审计、断网抓包或跨设备验收。

The tests check selected examples, not population-level recall. Check the actual visual content before sharing, including the visible areas next to redactions.

## 5.1 RC 4 技术反馈和保留字段

在项目根目录运行 python3 Tests/fields.py ../build/partif-agent ../fields-qa 。需要本机 Vision、Pillow、NumPy 及系统字体。目标目录须不存在。

24 张针对性虚构图交替使用内联与数组要求。每份产出检查公开区像素相同、敏感区连标签全黑。13、14、15、16、19、20、22 应拦截。24 是双邮箱复读边界，允许保留失败而拦截，不记作产出。2026-12-20 本机生成 16 张，8 张拦截，其中 24 为 keep_unverified。可将 cases/21.png 复制到离屏测试 QA_DIR 下命名为 support.png，再运行 bash Tests/screens.sh --vision-test --clipboard-test，覆盖必留菜单和处理图检查。只用私有剪贴板，未自动操作系统剪贴板。

## 5.1 RC 5 桌面修正

在上面的空白 QA 目录下执行一次 `bash Tests/repair.sh`。需要同样的图形会话、Hiragino Sans GB、Pillow 和 NumPy。脚本只使用生成的虚构图文及独立测试剪贴板，不切换前台。运行完检查 QA 目录下 repair 文件夹的截图和新旧副本。

- 两张反馈截图验证已有框、单框替换、撤销、恢复、缩放定位、暂存、选区恢复、复扫单处与整页补遮、公开增量、旧件与相邻项字节。关闭复扫成功条件测试放回被拒绝。
- 双页文本验证定位第二页、第一页保留、全页公开拦截、第二页补框及两页 PDF 回读。断字段测试已有框留存且仍然拦截。另测同尺寸换图、空结果、跳到下一份和部分另存。
- 宽度仅 6 像素的间隙测试左右分界、冲突、取消和撤销。长图为 720 × 5400 的虚构对话。Python 独立比对文字区域、遮挡和长图未编辑区域。该用例只验证手动补遮，不测真实聊天应用的识别率。
- 离屏测试直接调用进入修正和最终确认回调，未操作系统确认框、通用剪贴板或外部客户端。发布前需另验显示原件提示、放弃修改、系统保存面板、跨应用粘贴、低对比及压缩文件的边界。

## 5.1 RC 6 长截图

使用上文的 Python 环境（含 reportlab），在仓库根目录执行。每个输出目录须尚未创建。

```sh
python3 Tests/longshot.py ../build/partif-cli ../qa/main-long --check
python3 Tests/longshot.py ../build/partif-cli ../qa/hold-long holdout --check
python3 Tests/longshot.py ../build/partif-cli ../qa/edge-long seams --check
```

首组 18 张含 1 张普通高度对照。第二组是开发时留出的 6 张同一生成器变体。第三组 6 张检查三条精确分界、跨行、二维码、JPEG 质量 50 解码后存 PNG、下邻行和相似订单号。逐个检查导出 PNG 原尺寸、指定私密矩形全黑、公开文字矩形 RGB 完全一致、暂停项无副本。省略 --check 可用旧版本生成对照，不改变像素检查。metrics.json 记录的是合成样本标注与本机观察，不包含 OCR 文本。

Tests/vision.sh 还验证分段覆盖、坐标和中止。Tests/repair.sh 增加长图按屏查看、红橙定位、邻行修正、补遮确认与取消、必留冲突、纯色拒绝、单步撤销、不同列与单像素差异。对话框采用回调测试，不代表真人试用。新系统或模型需要重跑。不可从合成图推算真实漏遮率。

附加诊断用 `python3 Tests/chat_context.py ../build/partif-cli ../qa/chat-context`。38 条固定间距消息中混排四种情况。独立同名行和同排邮箱旁的进度文字都需停下。小字与普通对话两张检查标注像素。这组是发现问题后用于修正的开发样本。

## 5.1 RC 7 · 聊天截图

以下脚本只生成虚构截图。图像基准使用与产品相同的识别与像素替换代码。为独立测量候选，测试专用程序会无条件采用所有建议并编码 PNG，不执行任务放行逻辑。它不随各可执行产品分发。用正式 CLI 验证拦截状态，用桌面测试检查修正、撤销和实际保存的像素，用后台测试检查助手回执。

在仓库根目录准备新目录，按需运行。全组合会持续较长时间，不属于启动应用的必要步骤。

```sh
export PYTHON=python3
work="$(mktemp -d)"
bash Tests/chat_bench.sh "$work/chat"
b="$work/chat/bench"
python3 Tests/chat_matrix.py "$b" 遮住姓名 2500 720 "$work/new.jsonl" --export
python3 Tests/chat_variants.py "$b" "$work/groups.jsonl" --held --tight
python3 Tests/avatar_matrix.py "$b" /path/to/skimage/data "$work/icons.jsonl"
for mode in name quote mixed
do
  python3 Tests/chat_delivery.py ../build/partif-cli "$work/$mode.jsonl" "$mode"
done
```

- `chat_matrix` 测量同列重复图案、不同图案、另一列和带姓名标签的六类引用。合成源为 JPEG 往返后的 PNG。以完整标注矩形是否变黑、公开矩形是否有任一像素改变为准。含标点和空白，标准比仅观察字形更严。
- `chat_variants` 是无姓名标签的三人群聊，换用黑体、四组新昵称，含数字、英文、中英混排和汉字。窄边参数模拟明确勾选 8 像素留边，默认仍留 24 像素。
- `avatar_matrix` 另需本机 scikit-image 的四张示例图，测试 JPEG 文件、首尾残图、尺寸差、角标、镜像、低对比和纯色。这里记录候选，未认定人物身份。相似图案可能属于不同的人。
- `chat_delivery` 直接运行正式命令行，独立核对回执、落盘状态和已输出的遮挡区域。原始 JPEG 跨解码器不能逐字节对比，故公开区域仅检查是否整块为黑。没有生成副本时不计为遮挡成功。
- `Tests/repair.sh` 另查 85 个同列图案、缩略图勾选、窄边撤销、必留区冲突、反选例外、12 个引用昵称和 24 段公开文字。文件与剪贴板用隔离测试位置。离屏界面检查不等价于真人交互验收。

- 加测强压缩小字时，`Tests/chat_matrix.py` 的 `missed_with_hint` 只统计未完整盖黑且目标中心落在蓝框内的引用。蓝框不能加到遮挡数。另列提示总数与未命中昵称中心的提示数。桌面用例检查定位、点击不修改遮挡、拖框、撤销和暂存。测试图使用 macOS Vision，换系统后识别结果可能变化。
- `old_steps` 和 `new_steps` 分别按原顺序和修正页顺序，计算第一次定位到每个可提示漏项时最远需要走到第几步。没有可提示漏项时记 0。逐图检查所有蓝框坐标与重复数均不变，`first_group` 记录前组大小。实际仍须检查全部提示及整张原图。
- 用 2884 的真值坐标模拟按下 ⌥ 并拖动补遮。测试普通拖动压到右侧 13 像素外的正文、R 重画、撤销、下一次恢复默认、反向拖框、取消及必留区。经修正核对和正常保存后，对 12 个提及、表头、所有正文和图标逐像素检查。给定精确位置的控件测试无法代替真人寻找漏项。
- 低细节头像补查沿用原有匹配范围，触发时须有四边反差，再用中间两条线区分粗采样同分的位置。新增无压缩的纯色测试，检查 5 处同列重复、空白选区、宽条、矮按钮和另一列。界面测试也检查周边原文默认关闭、查看时不改变勾选、关闭后仍保留当前比较位置。切换留边时在同一局部图上检查蓝框，包括先反选、宽窄往返、关闭预览、与最终提交坐标一致。另查原框与候选互切、关闭周边原文会收起原框、恢复后焦点回到上一个候选。

- 在引用长图里移除两个昵称框，真实复扫必须拦截。依次检查「定位红框」的放大、可见边界、序号、循环、恢复适宽与撤销。单纯定位不会改框、允许公开或改变副本。

## RC16 整组核对

在单独的空目录执行下列两步，使用与上文相同的 Python 环境和本机 Vision。第二步读取第一步生成的测试程序，但另造 48 组输入。所有名称和内容均为虚构。

```sh
export QA_DIR="$(mktemp -d)"
bash Tests/handoff.sh
"$PYTHON" Tests/handoff_holdout.py "$QA_DIR"
```

第一步检查人工确认流程、撤销、取消、源任务变化、部分保存、合图回读、重复副本和写入中断，输出 measure.json。脚本替人点击确认，只验证行为。第二步对 6 种版面和 8 种情形打分，在 challenge.json 中保留全部组合。按组看 count、leaks、damage 和 usable，不将被拦截的组排除。比较普通遮挡与额外检查时，两者共享同一份处理图。排除词分支假设事先知道固定代号，在同语言的所有组中填同一项。未知代号不能照此推断。首次运行后这些素材即属于回归样本。
构建 25 同时检查多张疑点、旧确认失效、改变顺序和原编号对应关系。6 组错序另用已知正确的顺序重排。验证每张输出字节与原副本一致、长图逐块像素相同。操作者必须知道正确顺序，这组对照不能证明用户会发现错序。

## RC19 language regression

Run the LanguageTests driver above without language overrides. It checks both directions of switching, the translation tables, status messages, accessible labels, menu titles, feedback dialogs, detection controls, style serialization, booking and support OCR, invoice readback, and the PNG approval step. It saves screenshots in the test folder. Inspect the rendered samples for clipped text. The separate window test uses Simplified Chinese for the byte comparison with the existing Chinese reference image. The samples are fictional. Never use customer files as fixtures.
